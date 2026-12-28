// The camera, as in the React Native SDK's CameraScreen.tsx: a 3:4 stage
// with the guide drawn over the preview, live hints under it and the
// shutter. Preview frames under the guide are scored a few times a second;
// the shutter lights up once the view is clean and steady, and unlocks after
// 8 s whatever the checks say, so a phone the checks do not get along with
// never blocks anyone. After the selfie, the head-turn challenge.
//
// The official `camera` plugin streams the preview frames (read upright by
// frame.dart, never written to disk) and takes the photo; the native crop
// cuts it to the guide.
import 'dart:async';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../api/types.dart';
import '../camera/adapter.dart';
import '../camera/frame.dart';
import '../camera/process.dart';
import '../core/face.dart';
import '../core/flow.dart';
import '../core/guides.dart';
import '../core/liveness.dart';
import '../core/quality.dart';
import '../l10n/copy.dart';
import 'icons.dart';
import 'kit.dart';

/// Before this the shutter waits for the checks; after it, it works
/// regardless.
const Duration unlockAfter = Duration(seconds: 8);

/// Pause between two probes.
const Duration _probeGap = Duration(milliseconds: 150);

/// Probes in a row that could not be read before the gate gives up and
/// unlocks.
const int _probeFailures = 3;

/// The guide for what is photographed.
Guide guideFor(Kind kind, DocumentType doc) => kind == Kind.selfie
    ? Guides.selfie
    : switch (doc) {
        DocumentType.cni => Guides.cni,
        DocumentType.cniOld => Guides.cniOld,
        DocumentType.passport => Guides.passport,
      };

({Copy title, Copy instruction}) _texts(Kind kind, DocumentType doc) {
  if (kind == Kind.selfie) {
    return (title: Copy.camSelfie, instruction: Copy.placeFace);
  }
  if (kind == Kind.back) {
    return (title: Copy.camBack, instruction: Copy.placeBack);
  }
  return switch (doc) {
    DocumentType.passport => (
        title: Copy.camPassport,
        instruction: Copy.placePassport
      ),
    DocumentType.cniOld => (title: Copy.camOld, instruction: Copy.placeOld),
    DocumentType.cni => (title: Copy.camFront, instruction: Copy.placeCard),
  };
}

Copy _problemCopy(Object problem) => switch (problem) {
      FrameProblem.dark => Copy.dark,
      FrameProblem.glare => Copy.glare,
      FrameProblem.blur => Copy.blur,
      FaceProblem.noFace => Copy.noFace,
      FaceProblem.manyFaces => Copy.manyFaces,
      FaceProblem.faceFar => Copy.faceFar,
      FaceProblem.faceClose => Copy.faceClose,
      FaceProblem.faceOffCenter => Copy.faceOffCenter,
      _ => Copy.hold,
    };

/// Why the camera could not be used.
String cameraErrorCode(Object e) {
  final code = e is CameraException ? e.code.toLowerCase() : '';
  return code.contains('denied') ||
          code.contains('restricted') ||
          code.contains('permission')
      ? 'camera_denied'
      : 'camera_unavailable';
}

enum _Tone { plain, warn, ok }

/// The camera screen.
class CameraScreen extends StatefulWidget {
  /// The camera screen.
  const CameraScreen({
    super.key,
    required this.kind,
    required this.doc,
    required this.autoCapture,
    required this.liveness,
    required this.faceModel,
    required this.onBack,
    required this.onCaptured,
    required this.onError,
    this.onGallery,
  });

  /// What is photographed.
  final Kind kind;

  /// The document, for its guide.
  final DocumentType doc;

  /// Take the document once the view is steady.
  final bool autoCapture;

  /// The head-turn challenge after the selfie.
  final bool liveness;

  /// The face detector's cascade, or null for none.
  final String? faceModel;

  /// Offer the gallery (documents only).
  final VoidCallback? onGallery;

  /// Leave the camera.
  final VoidCallback onBack;

  /// The photo, cropped and compressed, and the liveness burst after a
  /// selfie with the challenge.
  final void Function(ImageFile image, LivenessBurst? burst) onCaptured;

  /// `camera_unavailable`, `camera_denied` or `capture_failed`.
  final ValueChanged<String> onError;

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen>
    with WidgetsBindingObserver {
  CameraController? _ctl;
  CameraDescription? _camera;
  CameraImage? _latest;
  Size? _stage;
  bool _ready = false;
  ({Copy text, _Tone tone}) _status = (text: Copy.starting, tone: _Tone.plain);
  bool? _good;
  bool _lit = false;
  bool _unlocked = false;
  bool _busy = false;
  bool _firing = false;
  bool _done = false;
  int _session = 0;
  Timer? _unlock;
  FaceFinder? _faces;

  /// The head-turn challenge on screen: the direction asked and its
  /// progress.
  ({Direction? direction, double progress})? _live;

  Guide get _guide => guideFor(widget.kind, widget.doc);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final model = widget.faceModel;
    if (widget.kind == Kind.selfie && model != null) {
      unawaited(loadFaceFinder(model: model).then((f) {
        if (mounted) _faces = f;
      }));
    }
    unawaited(_open());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _unlock?.cancel();
    _done = true;
    unawaited(_close());
    super.dispose();
  }

  // The camera is released while the app is in the background, and opened
  // again when it comes back.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_done || _firing) return;
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      unawaited(_close());
    } else if (state == AppLifecycleState.resumed && _ctl == null) {
      unawaited(_open());
    }
  }

  Future<void> _open() async {
    final session = ++_session;
    try {
      final cameras = await availableCameras();
      final want = widget.kind == Kind.selfie
          ? CameraLensDirection.front
          : CameraLensDirection.back;
      final camera =
          cameras.where((c) => c.lensDirection == want).firstOrNull ??
              cameras.firstOrNull;
      if (camera == null) throw CameraException('none', 'No camera');
      final ctl = CameraController(
        camera,
        ResolutionPreset.veryHigh,
        enableAudio: false,
        imageFormatGroup: streamFormat,
      );
      await ctl.initialize();
      if (!mounted || session != _session || _done) {
        await ctl.dispose();
        return;
      }
      _ctl = ctl;
      _camera = camera;
      // The flow holds the phone upright: frames are read that way.
      await ctl
          .lockCaptureOrientation(DeviceOrientation.portraitUp)
          .catchError((Object _) {});
      await ctl.setFlashMode(FlashMode.off).catchError((Object _) {});
      await ctl
          .startImageStream((img) => _latest = img)
          .catchError((Object _) {});
      if (!mounted || session != _session) return;
      setState(() {
        _ready = true;
        _status = (
          text: _texts(widget.kind, widget.doc).instruction,
          tone: _Tone.plain
        );
      });
      _unlock ??= Timer(unlockAfter, () {
        if (mounted) setState(() => _unlocked = true);
      });
      unawaited(_gate(session));
    } catch (e) {
      if (mounted && !_done) widget.onError(cameraErrorCode(e));
    }
  }

  Future<void> _close() async {
    _session++;
    final ctl = _ctl;
    _ctl = null;
    _latest = null;
    _ready = false;
    if (ctl == null) return;
    try {
      if (ctl.value.isStreamingImages) await ctl.stopImageStream();
    } catch (_) {}
    await ctl.dispose().catchError((Object _) {});
  }

  CameraFrame? _frame() {
    final img = _latest;
    final cam = _camera;
    if (img == null || cam == null) return null;
    try {
      return frameOf(img, cam);
    } catch (_) {
      return null;
    }
  }

  /// The live gate: the latest frame, cropped to the guide, scored; again.
  Future<void> _gate(int session) async {
    final stability = Stability();
    var failures = 0;
    final instruction = _texts(widget.kind, widget.doc).instruction;
    while (mounted && session == _session && !_firing) {
      final st = _stage;
      final frame = _frame();
      if (st != null && frame != null) {
        final finder = _faces;
        final face =
            finder == null ? null : probeFace(frame, st, _guide, finder);
        final q = probeQuality(frame, st, _guide);
        if (q == null || (face?.unreadable ?? false)) {
          if (++failures >= _probeFailures) {
            setState(() {
              _unlocked = true;
              _good = null;
              _status = (text: instruction, tone: _Tone.plain);
            });
            return;
          }
        } else {
          failures = 0;
          // In the dark the detector sees nothing: light comes first.
          final Object? problem = q.problem == FrameProblem.dark
              ? FrameProblem.dark
              : (face?.problem ?? q.problem);
          final steady = stability.pushClean(clean: problem == null);
          final streak = stability.count;
          final ready = problem == null && (steady || streak >= 2);
          var shoot = false;
          setState(() {
            _good = problem == null;
            _lit = ready;
            if (problem != null) {
              _status = (text: _problemCopy(problem), tone: _Tone.warn);
            } else if (widget.kind == Kind.selfie) {
              _status =
                  (text: ready ? Copy.selfieReady : Copy.hold, tone: _Tone.ok);
            } else if (widget.autoCapture) {
              if (steady) {
                _status = (text: Copy.autoShot, tone: _Tone.ok);
                shoot = true;
              } else {
                _status = streak > 1
                    ? (text: Copy.hold, tone: _Tone.ok)
                    : (text: instruction, tone: _Tone.plain);
              }
            } else {
              _status =
                  (text: ready ? Copy.readyShoot : Copy.hold, tone: _Tone.ok);
            }
          });
          if (shoot) {
            unawaited(_snap());
            return;
          }
        }
      }
      await Future<void>.delayed(_probeGap);
    }
  }

  Future<void> _snap() async {
    final ctl = _ctl;
    if (_firing || ctl == null) return;
    _firing = true;
    setState(() => _busy = true);
    final ops = FlowScope.of(context).ops;
    final st = _stage;
    try {
      final shot = await ctl.takePicture();
      final photo = ImageFile(shot.path);
      // Documents are cropped to the guide; the selfie keeps the whole
      // frame.
      Future<ImageFile> prepare() => prepareUpload(
            photo,
            ops,
            crop: widget.kind != Kind.selfie && st != null
                ? (stage: st, guide: _guide)
                : null,
            ownSource: true,
          );
      ImageFile out;
      LivenessBurst? burst;
      if (widget.kind == Kind.selfie && widget.liveness) {
        // The frontal shot is the reference; the burst that follows is
        // measured against it.
        final prepared = prepare();
        unawaited(prepared.then((_) {}, onError: (Object _) {}));
        if (mounted) setState(() => _busy = false);
        burst = await _challenge();
        if (mounted) setState(() => _busy = true);
        await _close();
        out = await prepared;
      } else {
        await _close();
        out = await prepare();
      }
      if (mounted && !_done) {
        widget.onCaptured(out, burst);
      } else {
        await ops.discard(out.path);
      }
    } catch (_) {
      if (mounted && !_done) widget.onError('capture_failed');
    }
  }

  /// The liveness challenge on the open selfie camera: an arrow and a
  /// sentence per direction, a thin progress line, a small frame every few
  /// hundred milliseconds. Nothing is judged here; the API reads the head
  /// pose on each frame against the selfie.
  Future<LivenessBurst> _challenge() async {
    final ops = FlowScope.of(context).ops;
    final directions = pickChallenge();
    final clock = Stopwatch()..start();
    final run = Burst(directions, Duration.zero);
    final frames = <String>[];
    final pending = <Future<void>>[];
    var inFlight = false;
    var mirrored = false;
    setState(() {
      _good = null;
      _lit = false;
      _status = (text: Copy.liveIntro, tone: _Tone.plain);
      _live = (direction: null, progress: 0);
    });
    Direction? shown;
    while (mounted && !_done) {
      final s = run.tick(clock.elapsed);
      if (s.direction != shown) {
        shown = s.direction;
        final d = s.direction;
        if (d != null) {
          _status = (
            text: switch (d) {
              Direction.left => Copy.liveLeft,
              Direction.right => Copy.liveRight,
              Direction.up => Copy.liveUp,
            },
            tone: _Tone.plain
          );
        }
      }
      setState(() => _live = (direction: s.direction, progress: s.progress));
      // Never two frames at once: a slow phone just sends fewer.
      final frame =
          s.capture && !inFlight && frames.length < maxFrames ? _frame() : null;
      if (frame != null) {
        inFlight = true;
        if (frame.mirrored) mirrored = true;
        pending.add(livenessFrame(frame, ops).then((b64) {
          if (b64 != null) frames.add(b64);
        }).whenComplete(() => inFlight = false));
      }
      if (s.done) break;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    await Future.wait(pending);
    if (mounted) {
      setState(() {
        _live = null;
        _status = (text: Copy.liveDone, tone: _Tone.ok);
      });
    }
    return LivenessBurst(
        challenge: asSeen(directions, mirrored: mirrored), frames: frames);
  }

  @override
  Widget build(BuildContext context) {
    final f = FlowScope.of(context);
    final p = f.palette;
    final texts = _texts(widget.kind, widget.doc);
    final enabled = _ready && !_busy && _live == null && (_lit || _unlocked);
    final stroke = _good == true
        ? p.okDot
        : _good == false
            ? const Color(0xfff5a524)
            : const Color(0xa6ffffff);
    final statusColor = switch (_status.tone) {
      _Tone.warn => const Color(0xffffcf7a),
      _Tone.ok => const Color(0xff7ee0a5),
      _Tone.plain => const Color(0xffffffff),
    };
    final ctl = _ctl;
    const white = Color(0xffffffff);
    return ColoredBox(
      color: const Color(0xff070506),
      child: Column(
        children: [
          SizedBox(
            height: 60,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                spacing: 12,
                children: [
                  SizedBox(
                    width: 44,
                    child: IconBtn(
                        xml: VnIcons.back,
                        label: f.t(Copy.back),
                        onTap: widget.onBack,
                        color: white),
                  ),
                  Expanded(
                    child: Txt(f.t(texts.title),
                        size: 17,
                        weight: FontWeight.w700,
                        color: const Color(0xd9ffffff),
                        align: TextAlign.center,
                        header: true),
                  ),
                  const SizedBox(width: 44),
                ],
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: AspectRatio(
                      aspectRatio: 3 / 4,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(22),
                        child: LayoutBuilder(builder: (context, box) {
                          final stage = box.biggest;
                          _stage = stage;
                          final cut = guideRect(stage, _guide);
                          return Stack(
                            fit: StackFit.expand,
                            children: [
                              const ColoredBox(color: Color(0xff000000)),
                              if (ctl != null &&
                                  _ready &&
                                  ctl.value.isInitialized)
                                ExcludeSemantics(child: _Cover(ctl)),
                              CustomPaint(
                                painter: _GuidePainter(
                                  cut: cut,
                                  oval: _guide.oval,
                                  stroke: stroke,
                                ),
                              ),
                              if (_live?.direction != null)
                                // Beside the oval, on the side the person
                                // turns to (the preview is a mirror).
                                Center(
                                  child: Transform.translate(
                                    offset: _live!.direction == Direction.up
                                        ? Offset(0, -0.42 * stage.height)
                                        : Offset(
                                            (_live!.direction == Direction.left
                                                    ? -0.38
                                                    : 0.38) *
                                                stage.width,
                                            0),
                                    child: ExcludeSemantics(
                                      child: Text(
                                        arrowFor(_live!.direction!),
                                        style: const TextStyle(
                                          inherit: false,
                                          fontSize: 64,
                                          height: 72 / 64,
                                          color: white,
                                          shadows: [
                                            Shadow(
                                                color: Color(0x80000000),
                                                offset: Offset(0, 2),
                                                blurRadius: 12),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              if (_live != null)
                                Positioned(
                                  left: stage.width * 0.12,
                                  right: stage.width * 0.12,
                                  bottom: 10,
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(2),
                                    child: Container(
                                      height: 4,
                                      color: const Color(0x40ffffff),
                                      alignment: Alignment.centerLeft,
                                      child: FractionallySizedBox(
                                        widthFactor:
                                            _live!.progress.clamp(0, 1),
                                        heightFactor: 1,
                                        child: ColoredBox(color: p.okDot),
                                      ),
                                    ),
                                  ),
                                ),
                              if (_busy)
                                const ColoredBox(
                                  color: Color(0x59000000),
                                  child: Center(child: Spinner(color: white)),
                                ),
                            ],
                          );
                        }),
                      ),
                    ),
                  ),
                  Container(
                    margin: const EdgeInsets.only(top: 16),
                    constraints:
                        const BoxConstraints(minHeight: 52, maxWidth: 360),
                    alignment: Alignment.topCenter,
                    child: Semantics(
                      liveRegion: true,
                      child: Txt(f.t(_status.text),
                          size: 17,
                          height: 24,
                          weight: FontWeight.w600,
                          color: statusColor,
                          align: TextAlign.center),
                    ),
                  ),
                  if (widget.kind != Kind.selfie)
                    Container(
                      constraints: const BoxConstraints(maxWidth: 320),
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Txt(f.t(Copy.turnHint),
                          size: 13,
                          height: 18,
                          color: const Color(0x9effffff),
                          align: TextAlign.center),
                    ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(8, 14, 8, 26),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          SizedBox(
                            width: 56,
                            child: widget.onGallery != null &&
                                    widget.kind != Kind.selfie
                                ? Tap(
                                    onTap: widget.onGallery,
                                    pressedOpacity: 0.7,
                                    child: Column(
                                      spacing: 4,
                                      children: [
                                        Container(
                                          width: 48,
                                          height: 48,
                                          alignment: Alignment.center,
                                          decoration: const BoxDecoration(
                                              color: Color(0x24ffffff),
                                              shape: BoxShape.circle),
                                          child: Ico(VnIcons.image,
                                              width: 22, color: white),
                                        ),
                                        Txt(f.t(Copy.gallery),
                                            size: 12,
                                            weight: FontWeight.w600,
                                            color: const Color(0xb3ffffff),
                                            maxLines: 1),
                                      ],
                                    ),
                                  )
                                : null,
                          ),
                          Tap(
                            onTap: enabled ? () => unawaited(_snap()) : null,
                            label: f.t(Copy.shutter),
                            pressedScale: 0.94,
                            child: Opacity(
                              opacity: enabled ? 1 : 0.4,
                              child: Container(
                                width: 76,
                                height: 76,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: white,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                      width: 4,
                                      color: _lit
                                          ? p.okDot
                                          : const Color(0x59ffffff)),
                                ),
                                child: Ico(VnIcons.scan,
                                    width: 28, color: const Color(0xff0a0a0a)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 56),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The preview filling the stage in "cover" mode, as the guide's crop
/// assumes.
class _Cover extends StatelessWidget {
  const _Cover(this.ctl);
  final CameraController ctl;

  @override
  Widget build(BuildContext context) {
    final size = ctl.value.previewSize;
    if (size == null) return const SizedBox.shrink();
    // The preview size is the sensor's, landscape; the phone is upright.
    final w = math.min(size.width, size.height);
    final h = math.max(size.width, size.height);
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(width: w, height: h, child: CameraPreview(ctl)),
      ),
    );
  }
}

/// The dimmed area around the cut-out, and the cut-out's outline.
class _GuidePainter extends CustomPainter {
  const _GuidePainter(
      {required this.cut, required this.oval, required this.stroke});
  final Rect cut;
  final bool oval;
  final Color stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.min(16.0, math.min(cut.width / 2, cut.height / 2));
    final hole = Path();
    if (oval) {
      hole.addOval(cut);
    } else {
      hole.addRRect(RRect.fromRectAndRadius(cut, Radius.circular(r)));
    }
    final mask = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addPath(hole, Offset.zero);
    canvas.drawPath(mask, Paint()..color = const Color(0x9e070506));
    canvas.drawPath(
      hole,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = oval ? 5 : 3
        ..color = stroke
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(_GuidePainter old) =>
      old.cut != cut || old.oval != oval || old.stroke != stroke;
}
