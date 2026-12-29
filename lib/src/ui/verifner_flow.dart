// VerifNerFlow: the capture flow an app drops into a screen, the Flutter
// counterpart of the React Native SDK's <VerifNerFlow>. The app never holds
// a secret: its server opened a session with the secret key and passed the
// app `{ id, client_token }`; everything here uploads with that alone.
//
//   VerifNerFlow(
//     sessionId: id, clientToken: token, apiUrl: 'https://api.verifner.com',
//     onComplete: (r) => …, onExit: () => Navigator.pop(context),
//   )
//
// The screens follow @verifner/web: welcome, document, how to prepare it,
// the camera, a check of each photo, the selfie, then sending.
import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;

import '../api/client.dart';
import '../api/errors.dart';
import '../api/types.dart';
import '../camera/process.dart';
import '../core/countries.dart';
import '../core/face.dart';
import '../core/flow.dart';
import '../core/liveness.dart';
import '../core/outcome.dart';
import '../core/retry.dart';
import '../core/scratch.dart';
import '../core/theme.dart';
import '../l10n/copy.dart';
import '../native/image_ops.dart';
import '../native/system.dart';
import '../nfc/chip_data.dart';
import '../nfc/chip_reader.dart';
import 'camera_screen.dart';
import 'chip_step.dart';
import 'country.dart';
import 'icons.dart';
import 'kit.dart';
import 'screens.dart';

/// An error screen was shown: [code] says why (see the error table in the
/// docs), [message] is what the person read.
@immutable
final class VerifNerFlowError {
  /// An error screen was shown.
  const VerifNerFlowError(this.code, this.message);

  /// Why, e.g. `session_expired`, `network`, `camera_denied`.
  final String code;

  /// What the person read, in the flow's language.
  final String message;

  @override
  String toString() => 'VerifNerFlowError($code)';
}

enum _PageKey { welcome, document, country, prepare, flip, chip, selfiePrep }

sealed class _Overlay {
  const _Overlay();
}

final class _Camera extends _Overlay {
  const _Camera(this.kind);
  final Kind kind;
}

final class _Review extends _Overlay {
  const _Review(this.kind, this.image);
  final Kind kind;
  final ImageFile image;
}

final class _Processing extends _Overlay {
  const _Processing();
}

final class _Sending extends _Overlay {
  const _Sending();
}

final class _Result extends _Overlay {
  const _Result(this.result);
  final VerificationResult? result;
}

final class _Error extends _Overlay {
  const _Error(this.failure);
  final Failure failure;
}

/// The guided capture flow.
class VerifNerFlow extends StatefulWidget {
  /// The guided capture flow for the session [sessionId], uploading with
  /// [clientToken] to [apiUrl].
  const VerifNerFlow({
    super.key,
    required this.sessionId,
    required this.clientToken,
    required this.apiUrl,
    this.lang = Lang.fr,
    this.documentType,
    this.selfie = true,
    this.theme = ThemeChoice.auto,
    this.appearance,
    this.showVerdict = false,
    this.autoCapture = false,
    this.precheck = true,
    this.liveness = true,
    this.faceModel = builtinFaceModel,
    this.country,
    this.countries,
    this.flags = defaultFlagsUrl,
    this.nfc = NfcPolicy.off,
    this.pickImage,
    this.onComplete,
    this.onError,
    this.onStep,
    this.onExit,
    @visibleForTesting this.httpClient,
    @visibleForTesting this.imageOps,
    @visibleForTesting this.systemLinks,
    @visibleForTesting this.chipReader,
  });

  /// The session your server opened (`POST /v1/sessions`), `ses_…`. The flow
  /// reads it once: for another session, build a new flow, e.g. with
  /// `key: ValueKey(sessionId)`.
  final String sessionId;

  /// The session's client token (`vn_ct_…`), never your secret key.
  final String clientToken;

  /// Origin of the VerifNer API, e.g. `https://api.verifner.com`.
  final String apiUrl;

  /// The language shown first. The person can switch between French and
  /// English in the flow; a new value from the app switches it too.
  final Lang lang;

  /// Skip the document picker.
  final DocumentType? documentType;

  /// Ask for a selfie, compared with the document's portrait.
  final bool selfie;

  /// [ThemeChoice.auto] follows the phone's setting.
  final ThemeChoice theme;

  /// The flow in the app's colours and fonts. Free on every plan. The logo,
  /// texts and button shape come from the console's branding (Entreprise).
  final Appearance? appearance;

  /// Show the person the verdict at the end, without its reasons. Default
  /// false: they see "verification sent" and your server decides what comes
  /// next.
  final bool showVerdict;

  /// Documents take themselves once the view is sharp and steady. Default
  /// false: the person taps the shutter, which lights up when the view is
  /// right.
  final bool autoCapture;

  /// Check each document photo with VerifNer's vision model and say what to
  /// fix before confirming. Advice only.
  final bool precheck;

  /// After the selfie, ask the person to turn their head left and right in
  /// a random order and send the small frames taken meanwhile, so the API
  /// adds its liveness check. About six seconds; needs the selfie.
  final bool liveness;

  /// The selfie's face detector: [builtinFaceModel] (the cascade in the
  /// package), a URL to load another one, or null to keep only the
  /// sharpness and light checks. A cascade that cannot load just drops the
  /// face checks.
  final String? faceModel;

  /// The issuing country picked at first, alpha-3 (`'SEN'`) or alpha-2.
  /// Default Niger when offered, else the first of [countries].
  final String? country;

  /// The countries the person may choose from, alpha-3 or alpha-2. Default
  /// every country. A passport is offered for each; an identity card only
  /// where VerifNer reads it. With one country the picker is not shown.
  final List<String>? countries;

  /// Base URL of the round flags (`<url>/sn.svg`), or null for the country
  /// code instead.
  final String? flags;

  /// After the document photos, read the document's chip over NFC and send
  /// it with them. Needs the app built with the NFC reader (doc/nfc.md).
  final NfcPolicy nfc;

  /// Offer photos from the gallery for the document (never the selfie),
  /// e.g. with image_picker. Return null when the person cancels. The flow
  /// never deletes the picked file, only the copies it makes.
  final Future<ImageFile?> Function()? pickImage;

  /// The photos are in. The result is null in one case: a try failed on the
  /// network, and the next found the session already completed, so the
  /// first went through but its answer was lost. Your server has the
  /// verdict either way (webhook, `GET /v1/sessions/:id`).
  final ValueChanged<VerificationResult?>? onComplete;

  /// An error screen was shown. The flow stays up and offers what can be
  /// done next.
  final ValueChanged<VerifNerFlowError>? onError;

  /// Each step change, for analytics.
  final ValueChanged<FlowStep>? onStep;

  /// Leave the flow: shows a close button on the first screen, the last
  /// screen and errors, and handles the back gesture on the first screen.
  final VoidCallback? onExit;

  /// Replaces the HTTP client in tests.
  final http.Client? httpClient;

  /// Replaces the native photo work in tests.
  final ImageOps? imageOps;

  /// Replaces the settings and links in tests.
  final SystemLinks? systemLinks;

  /// Replaces the NFC reader in tests.
  final ChipReader? chipReader;

  @override
  State<VerifNerFlow> createState() => _VerifNerFlowState();
}

class _VerifNerFlowState extends State<VerifNerFlow> {
  late final VerifNerClient _client = VerifNerClient(
    apiUrl: widget.apiUrl,
    sessionId: widget.sessionId,
    clientToken: widget.clientToken,
    httpClient: widget.httpClient,
  );
  late final ImageOps _ops = widget.imageOps ?? const ChannelImageOps();
  late final SystemLinks _links =
      widget.systemLinks ?? const ChannelSystemLinks();
  late final ChipReader _reader = widget.chipReader ?? const ChipReader();
  late final Scratch _scratch = Scratch(_ops.discard);

  late Lang _lang = widget.lang;
  Branding? _brand;
  SessionMode? _mode;
  bool _training = false;
  late final List<String> _countries = allowedCountries(widget.countries,
      cardOnly: widget.documentType == DocumentType.cni);
  late String _country = _firstCountry();
  late DocumentType _doc = _firstDoc();
  _PageKey _page = _PageKey.welcome;
  _Overlay? _overlay;
  final List<_PageKey> _history = [];
  final Map<Kind, ImageFile> _shots = {};
  ChipData? _chip;
  LivenessBurst? _burstReview;
  LivenessBurst? _burstKept;
  NfcState? _nfcState;
  bool _alive = true;
  Completer<void>? _upload;
  Kind _lastKind = Kind.front;
  bool _slowLink = false;
  double _progress = 0;
  RetryReason? _retrying;
  FlowStep? _reported;

  NfcPolicy get _policy => widget.nfc;

  bool get _chipReady => wantsChipStep(_policy, _nfcState);

  String _firstCountry() {
    final asked = countryOf(widget.country)?.code;
    if (asked != null && _countries.contains(asked)) return asked;
    return _countries.contains('NER') ? 'NER' : _countries.first;
  }

  DocumentType _firstDoc() {
    final offered = _docsFor(_country);
    final want = widget.documentType ?? DocumentType.cni;
    return offered.contains(want)
        ? want
        : (offered.firstOrNull ?? DocumentType.passport);
  }

  /// What the picker offers for a country, in the order shown.
  List<DocumentType> _docsFor(String code) {
    final card = cardOf(code);
    final only = widget.documentType;
    return [
      if (card != null && only != DocumentType.passport) DocumentType.cni,
      if (card != null && hasPaperCard(code) && only != DocumentType.passport)
        DocumentType.cniOld,
      if (only != DocumentType.cni) DocumentType.passport,
    ];
  }

  PathOptions get _path => PathOptions(
        showWelcome: _brand?.showWelcome != false,
        documentType: widget.documentType,
        doc: _doc,
        selfie: widget.selfie,
        chip: _chipReady,
      );

  int _share(ScreenKey k) => share(_path, k);

  String _t(Copy c) => c.of(_lang);

  @override
  void initState() {
    super.initState();
    unawaited(_preflight());
    if (_policy != NfcPolicy.off) {
      unawaited(_reader.availability().then((a) {
        if (mounted) setState(() => _nfcState = a);
      }));
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _report());
  }

  @override
  void didUpdateWidget(VerifNerFlow old) {
    super.didUpdateWidget(old);
    if (old.lang != widget.lang) _lang = widget.lang;
  }

  @override
  void dispose() {
    _alive = false;
    final up = _upload;
    if (up != null && !up.isCompleted) up.complete();
    _scratch.clear();
    _client.close();
    super.dispose();
  }

  // ── Navigation ──────────────────────────────────────────────────────────

  void _show(_PageKey next, {bool remember = true}) {
    setState(() {
      if (remember) _history.add(_page);
      _page = next;
      _overlay = null;
    });
  }

  bool _goBack() {
    if (_history.isEmpty) return false;
    setState(() {
      _page = _history.removeLast();
      _overlay = null;
    });
    return true;
  }

  void _fail(Failure f) {
    if (!mounted) return;
    setState(() => _overlay = _Error(f));
    widget.onError?.call(VerifNerFlowError(f.code, _t(f.text)));
  }

  // ── The session check ───────────────────────────────────────────────────

  Future<void> _preflight() async {
    try {
      final s = await _client.session();
      if (!_alive) return;
      setState(() {
        _mode = s.mode;
        _training = s.training;
        final b = s.branding;
        if (b != null) {
          _brand = b;
          if (b.showWelcome == false && _page == _PageKey.welcome) {
            _page = _firstPage();
          }
        }
      });
      if (s.status != SessionStatus.pending) {
        _fail(failureFor('session_${s.status.name}'));
      }
    } on VerifNerNetworkException {
      if (_alive) {
        final f = failureFor('network');
        _fail(Failure(f.code, f.title, f.text, RetryAction.session));
      }
    } on VerifNerApiException catch (e) {
      if (_alive) {
        _fail(failureFor(
            e.code.startsWith('session_') || e.code == 'insecure_api_url'
                ? e.code
                : 'session_invalid'));
      }
    } catch (_) {
      if (_alive) _fail(failureFor('session_invalid'));
    }
  }

  _PageKey _firstPage() => firstScreen(widget.documentType) == ScreenKey.prepare
      ? _PageKey.prepare
      : _PageKey.document;

  // ── Steps reported to the app ───────────────────────────────────────────

  FlowStep get _step => switch (_overlay) {
        _Camera(:final kind) => switch (kind) {
            Kind.front => FlowStep.front,
            Kind.back => FlowStep.back,
            Kind.selfie => FlowStep.selfie,
          },
        _Review() || _Processing() => FlowStep.review,
        _Sending() => FlowStep.uploading,
        _Result() => FlowStep.result,
        _Error() => FlowStep.error,
        null => switch (_page) {
            _PageKey.welcome => FlowStep.intro,
            _PageKey.document || _PageKey.country => FlowStep.document,
            _PageKey.chip => FlowStep.chip,
            _ => FlowStep.prepare,
          },
      };

  void _report() {
    if (!mounted) return;
    final s = _step;
    if (s != _reported) {
      _reported = s;
      widget.onStep?.call(s);
    }
  }

  // ── Camera, gallery, review ─────────────────────────────────────────────

  void _openCamera(Kind kind) {
    _lastKind = kind;
    setState(() => _overlay = _Camera(kind));
  }

  Future<void> _fromGallery(Kind kind) async {
    final pick = widget.pickImage;
    if (pick == null || kind == Kind.selfie) return;
    _lastKind = kind;
    ImageFile? picked;
    try {
      picked = await pick();
    } catch (_) {
      picked = null;
    }
    if (picked == null || !_alive) return;
    setState(() => _overlay = const _Processing());
    try {
      final image = await prepareUpload(picked, _ops);
      _scratch.keep(image.path);
      if (_alive) {
        setState(() => _overlay = _Review(kind, image));
      } else {
        _scratch.drop(image.path);
      }
    } catch (_) {
      if (_alive) _fail(failureFor('file_unreadable'));
    }
  }

  // ── The photo check ─────────────────────────────────────────────────────
  // Advice only. It gets a lighter copy, and once one check has timed out
  // the link is known to be slow: the next ones are skipped rather than
  // slow down the upload that matters.

  Future<PrecheckAnswer?> _checkPhoto(ImageFile image, Side side) async {
    if (_slowLink) return null;
    final copy = await precheckCopy(image, _ops);
    try {
      return await _client.precheck(copy ?? image, _doc, side,
          onTimeout: () => _slowLink = true);
    } finally {
      if (copy != null) unawaited(_ops.discard(copy.path));
    }
  }

  // ── Sending ─────────────────────────────────────────────────────────────

  void _dropShots() {
    for (final f in _shots.values) {
      _scratch.drop(f.path);
    }
    _shots.clear();
    _burstReview = null;
    _burstKept = null;
  }

  Future<void> _send() async {
    // A double tap, or Retry while a send is on its way, starts nothing more.
    if (_upload != null) return;
    final stop = Completer<void>();
    _upload = stop;
    _history.clear();
    setState(() {
      _progress = 0;
      _retrying = null;
      _overlay = const _Sending();
    });
    final front = _shots[Kind.front];
    if (front == null) {
      _upload = null;
      return _fail(failureFor('unreadable'));
    }
    final face = _shots[Kind.selfie];
    try {
      final out = await _client.verify(
        UploadFiles(
          front: front,
          back: _shots[Kind.back],
          selfie: face,
          chip: _chip,
          liveness: face != null ? _burstKept : null,
        ),
        options: UploadOptions(
          onProgress: (f) {
            if (!_alive) return;
            setState(() {
              _progress = f;
              if (f >= 1) _retrying = null;
            });
          },
          onRetry: (_, reason) {
            if (_alive) setState(() => _retrying = reason);
          },
          abortTrigger: stop.future,
        ),
      );
      if (!_alive) return;
      switch (out) {
        case VerifySent(:final result):
          _dropShots();
          setState(() => _overlay = _Result(result));
          widget.onComplete?.call(result);
        case VerifyFailed(:final error):
          final f = failureFor(error.code);
          // Photos that can no longer be sent go now; a retake replaces them
          // anyway.
          if (f.retry != RetryAction.send) _dropShots();
          _fail(f);
      }
    } on VerifNerAbortedException {
      // The flow went away.
    } catch (_) {
      if (_alive && !stop.isCompleted) _fail(failureFor('network'));
    } finally {
      if (identical(_upload, stop)) _upload = null;
    }
  }

  void _confirm(Kind kind, ImageFile image) {
    final old = _shots[kind];
    if (old != null && old.path != image.path) _scratch.drop(old.path);
    _shots[kind] = image;
    if (kind == Kind.selfie) _burstKept = _burstReview;
    switch (nextAfter(kind, _doc, selfie: widget.selfie, chip: _chipReady)) {
      case NextAfterPhoto.send:
        unawaited(_send());
      case NextAfterPhoto.flip:
        _show(_PageKey.flip);
      case NextAfterPhoto.chip:
        _show(_PageKey.chip);
      case NextAfterPhoto.selfiePrep:
        _show(_PageKey.selfiePrep);
    }
  }

  /// The chip step is over, with a chip or without.
  void _leaveChip(ChipData? read) {
    _chip = read;
    if (afterChip(selfie: widget.selfie) == NextAfterPhoto.send) {
      unawaited(_send());
    } else {
      _show(_PageKey.selfiePrep);
    }
  }

  void _retry(Failure f) {
    switch (f.retry) {
      case RetryAction.retake:
        _dropShots();
        _chip = null;
        _history.clear();
        _show(_PageKey.prepare, remember: false);
      case RetryAction.camera:
        _openCamera(_lastKind);
      case RetryAction.send:
        unawaited(_send());
      case RetryAction.page:
        setState(() => _overlay = null);
      case RetryAction.session:
        setState(() => _overlay = null);
        unawaited(_preflight());
      case null:
        break;
    }
  }

  // ── Back ────────────────────────────────────────────────────────────────

  /// The page shown is the first and the app can take the person back: it
  /// shows a close button where later pages have back.
  bool get _exitsFromHere =>
      _overlay == null && _history.isEmpty && widget.onExit != null;

  bool get _handlesBack =>
      _overlay != null || _history.isNotEmpty || widget.onExit != null;

  void _back() {
    final o = _overlay;
    if (o != null) {
      if (o is _Camera || o is _Review) {
        if (o is _Review) _scratch.drop(o.image.path);
        setState(() => _overlay = null);
        return;
      }
      if (o is _Sending || o is _Processing) return;
      widget.onExit?.call();
      return;
    }
    if (_goBack()) return;
    widget.onExit?.call();
  }

  // ── Render ──────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _report());
    final systemDark =
        MediaQuery.maybePlatformBrightnessOf(context) == ui.Brightness.dark;
    final pal = palette(widget.theme,
        systemDark: systemDark, brand: _brand, appearance: widget.appearance);
    final back = _history.isNotEmpty ? _goBack : null;
    final close = widget.onExit == null
        ? const <Widget>[]
        : [
            Button(label: _t(Copy.close), onTap: widget.onExit!, primary: false)
          ];

    final Widget body = switch (_overlay) {
      _Camera(:final kind) => CameraScreen(
          key: ValueKey('camera-$kind'),
          kind: kind,
          doc: kind == Kind.back ? DocumentType.cni : _doc,
          autoCapture: widget.autoCapture,
          liveness: widget.liveness && kind == Kind.selfie,
          faceModel: widget.faceModel,
          onGallery: widget.pickImage != null && kind != Kind.selfie
              ? () => unawaited(_fromGallery(kind))
              : null,
          onBack: () => setState(() => _overlay = null),
          onCaptured: (image, burst) {
            _scratch.keep(image.path);
            if (kind == Kind.selfie) _burstReview = burst;
            setState(() => _overlay = _Review(kind, image));
          },
          onError: (code) => _fail(failureFor(code)),
        ),
      _Review(:final kind, :final image) => Review(
          key: ValueKey(image.path),
          share: _share(switch (kind) {
            Kind.front => ScreenKey.front,
            Kind.back => ScreenKey.back,
            Kind.selfie => ScreenKey.selfie,
          }),
          side: switch (kind) {
            Kind.front => Side.front,
            Kind.back => Side.back,
            Kind.selfie => null,
          },
          image: image,
          moved: kind == Kind.selfie && _burstReview != null,
          precheck: widget.precheck && kind != Kind.selfie
              ? () =>
                  _checkPhoto(image, kind == Kind.back ? Side.back : Side.front)
              : null,
          onRetake: () {
            _scratch.drop(image.path);
            if (kind == Kind.selfie) _burstReview = null;
            _openCamera(kind);
          },
          onConfirm: () => _confirm(kind, image),
        ),
      _Processing() => Screen(
          share: _share(ScreenKey.front),
          middle: true,
          children: const [Spinner()],
        ),
      _Sending() => Sending(progress: _progress, retrying: _retrying),
      _Result(:final result) => ResultScreen(
          result: result,
          showVerdict: widget.showVerdict,
          appName: _brand?.appName,
          foot: close,
        ),
      _Error(:final failure) => ErrorScreen(
          failure: failure,
          onRetry: () => _retry(failure),
          onSettings: failure.code == 'camera_denied'
              ? () => unawaited(_links.openAppSettings())
              : null,
          foot: close,
        ),
      null => switch (_page) {
          _PageKey.welcome => Welcome(
              mode: _mode,
              training: _training,
              brand: _brand,
              selfie: widget.selfie,
              onLang: () =>
                  setState(() => _lang = _lang == Lang.fr ? Lang.en : Lang.fr),
              onStart: () => _show(_firstPage()),
            ),
          _PageKey.document => ChooseDocument(
              share: _share(ScreenKey.document),
              onBack: back,
              doc: _doc,
              docs: _docsFor(_country),
              country: _country,
              flags: widget.flags,
              onCountry:
                  _countries.length > 1 ? () => _show(_PageKey.country) : null,
              passportOnly: cardOf(_country) == null &&
                  widget.documentType != DocumentType.passport,
              training: _training,
              onPick: (d) => setState(() => _doc = d),
              onContinue: () => _show(_PageKey.prepare),
            ),
          _PageKey.country => CountryPicker(
              share: _share(ScreenKey.document),
              onBack: back,
              countries: _countries,
              current: _country,
              flags: widget.flags,
              onPick: (code) {
                setState(() {
                  _country = code;
                  // Keep the chosen document if the country offers it, else
                  // take its first.
                  final offered = _docsFor(code);
                  if (!offered.contains(_doc)) {
                    _doc = offered.firstOrNull ?? DocumentType.passport;
                  }
                });
                _goBack();
              },
            ),
          _PageKey.prepare => Prepare(
              share: _share(ScreenKey.prepare),
              onBack: back,
              doc: _doc,
              country: widget.documentType == DocumentType.passport
                  ? null
                  : _country,
              flags: widget.flags,
              onShoot: () => _openCamera(Kind.front),
              onUpload: widget.pickImage != null
                  ? () => unawaited(_fromGallery(Kind.front))
                  : null,
            ),
          _PageKey.chip => ChipStep(
              share: _share(ScreenKey.chip),
              onBack: back,
              // The MRZ is on the passport's data page, and on the back of a
              // card.
              photo: _shots[Kind.back] ?? _shots[Kind.front],
              passport: _doc == DocumentType.passport,
              required: _policy == NfcPolicy.required,
              findKey: _client.mrzKey,
              onDone: _leaveChip,
              onSkip: () => _leaveChip(null),
              onExit: widget.onExit,
              reader: _reader,
            ),
          _PageKey.flip => Screen(
              share: _share(ScreenKey.flip),
              onBack: back,
              title: _t(Copy.flipTitle),
              help: _t(Copy.flipHelp),
              foot: [
                Button(
                    label: _t(Copy.shootBack),
                    icon: VnIcons.camera,
                    onTap: () => _openCamera(Kind.back)),
              ],
              children: [
                const Illustration(flipIllustration),
                Illustration(documentIllustration(DocumentArt.back)),
                if (widget.pickImage != null)
                  UploadTile(onTap: () => unawaited(_fromGallery(Kind.back))),
              ],
            ),
          _PageKey.selfiePrep => Screen(
              share: _share(ScreenKey.selfiePrep),
              onBack: back,
              title: _t(Copy.selfieTitle),
              help: _t(Copy.selfieHelp),
              foot: [
                Privacy(training: _training),
                Button(
                    label: _t(Copy.takeSelfie),
                    icon: VnIcons.camera,
                    onTap: () => _openCamera(Kind.selfie)),
              ],
              children: [
                const Illustration(selfieIllustration),
                Tips(items: [
                  (VnIcons.sun, Copy.tipFaceLight),
                  (VnIcons.glasses, Copy.tipNoGlasses),
                  (VnIcons.user, Copy.tipAlone),
                  (VnIcons.eye, Copy.tipLook),
                ]),
              ],
            ),
        },
    };

    final camera = _overlay is _Camera;
    final fonts = widget.appearance;
    return PopScope(
      canPop: !_handlesBack,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: FlowScope(
        palette: pal,
        lang: _lang,
        ops: _ops,
        links: _links,
        fontFamily: fonts?.fontFamily,
        headingFontFamily: fonts?.headingFontFamily,
        showSecured: _brand?.showSecured != false,
        showProgress: _brand?.showProgress != false,
        branded: _brand != null,
        child: DefaultTextStyle(
          style: TextStyle(
            inherit: false,
            fontFamily: fonts?.fontFamily ?? defaultFontFamily,
            fontSize: 16,
            color: pal.text,
            decoration: TextDecoration.none,
          ),
          child: ColoredBox(
            color: camera ? const Color(0xff070506) : pal.bg,
            child: SafeArea(
              child: Padding(
                // The keyboard pushes the foot up, as a scaffold would.
                padding: EdgeInsets.only(
                    bottom: MediaQuery.viewInsetsOf(context).bottom),
                child: FlowExit(
                  onExit: _exitsFromHere ? widget.onExit : null,
                  child: body,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
