// The issuing country: its round flag, and the picker the document screen
// opens (a search field, the countries nearby, then all of them by name), as
// in @verifner/web and the React Native SDK. Flags are Circle Flags (MIT)
// on cdn.verifner.com, one small SVG each, fetched only for the rows on
// screen and kept for the app's life; when they are off or cannot load, the
// alpha-2 code in a disc.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;

import '../core/countries.dart';
import '../l10n/copy.dart';
import '../native/system.dart';
import 'icons.dart';
import 'kit.dart';
import 'svg.dart';

/// Where the round flags are, one `<alpha-2>.svg` each, as for the other
/// SDKs.
const String defaultFlagsUrl = 'https://cdn.verifner.com/flags';

/// A flag that does not come within this is shown as its code.
const Duration flagTimeout = Duration(seconds: 10);

final Map<String, SvgDrawing?> _flags = {};
final Map<String, Future<SvgDrawing?>> _flagLoads = {};

/// The client flags are fetched with; replaced in tests.
http.Client Function() flagClient = http.Client.new;

Future<SvgDrawing?> _loadFlag(String url) => _flagLoads[url] ??= () async {
      final client = flagClient();
      SvgDrawing? out;
      try {
        final r = await client.get(Uri.parse(url)).timeout(flagTimeout);
        if (r.statusCode == 200 && r.body.contains('<svg')) {
          out = parseSvg(r.body);
        }
      } catch (_) {
        out = null;
      } finally {
        client.close();
      }
      _flags[url] = out;
      return out;
    }();

String? _flagUrl(String? base, String alpha2) => base == null || !isHttps(base)
    ? null
    : '${base.replaceFirst(RegExp(r'/$'), '')}/${alpha2.toLowerCase()}.svg';

/// A country's round flag, or its code in a disc.
class Flag extends StatefulWidget {
  /// [code]'s flag from [base] (null: the code instead).
  const Flag({
    super.key,
    required this.code,
    required this.base,
    this.size = 24,
    this.load = true,
  });

  /// Alpha-3.
  final String code;

  /// Base URL of the flags, or null for the code instead.
  final String? base;

  /// Diameter.
  final double size;

  /// Fetch the flag now; a row off screen waits.
  final bool load;

  @override
  State<Flag> createState() => _FlagState();
}

class _FlagState extends State<Flag> {
  String? get _url {
    final c = countryOf(widget.code);
    return c == null ? null : _flagUrl(widget.base, c.alpha2);
  }

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  @override
  void didUpdateWidget(Flag old) {
    super.didUpdateWidget(old);
    if (old.code != widget.code ||
        old.base != widget.base ||
        old.load != widget.load) {
      _fetch();
    }
  }

  void _fetch() {
    final url = _url;
    if (url == null || !widget.load || _flags.containsKey(url)) return;
    unawaited(_loadFlag(url).then((_) {
      if (mounted) setState(() {});
    }));
  }

  @override
  Widget build(BuildContext context) {
    final f = FlowScope.of(context);
    final p = f.palette;
    final url = _url;
    final s = widget.size;
    final disc = BoxDecoration(
      color: p.surface,
      shape: BoxShape.circle,
      border: Border.all(color: p.soft, width: 0.5),
    );
    if (url != null && _flags[url] != null) {
      return ExcludeSemantics(
        child: SizedBox.square(
          dimension: s,
          child: CustomPaint(
              painter: SvgPainter(_flags[url]!, color: p.text, vars: f.vars)),
        ),
      );
    }
    // Loading: an empty disc of the same size, so the row does not jump.
    if (url != null && !_flags.containsKey(url)) {
      return Container(width: s, height: s, decoration: disc);
    }
    return Container(
      width: s,
      height: s,
      alignment: Alignment.center,
      decoration: disc,
      child: ExcludeSemantics(
        child: Txt(countryOf(widget.code)?.alpha2 ?? widget.code,
            size: s * 0.38,
            weight: FontWeight.w500,
            letterSpacing: 0.3,
            color: p.mid,
            maxLines: 1),
      ),
    );
  }
}

const double _row = 52;
const double _label = 40;

/// The picker: the countries offered, found by name in either language or
/// by code.
class CountryPicker extends StatefulWidget {
  /// The picker.
  const CountryPicker({
    super.key,
    required this.share,
    required this.countries,
    required this.current,
    required this.flags,
    required this.onPick,
    this.onBack,
  });

  /// Progress, 0 to 100.
  final int share;

  /// The back button.
  final VoidCallback? onBack;

  /// Alpha-3 codes offered.
  final List<String> countries;

  /// The country chosen so far.
  final String current;

  /// Base URL of the flags, or null.
  final String? flags;

  /// A country was tapped.
  final ValueChanged<String> onPick;

  @override
  State<CountryPicker> createState() => _CountryPickerState();
}

class _CountryPickerState extends State<CountryPicker> {
  final TextEditingController _query = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final GlobalKey _list = GlobalKey();

  /// The list's top in the scrolled content, measured after layout.
  double _listTop = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _query.addListener(() => setState(() {}));
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  @override
  void dispose() {
    _scroll.dispose();
    _query.dispose();
    super.dispose();
  }

  void _onScroll() => setState(() {});

  void _measure() {
    final box = _list.currentContext?.findRenderObject() as RenderBox?;
    final view = _scroll.hasClients
        ? _scroll.position.context.notificationContext?.findRenderObject()
            as RenderBox?
        : null;
    if (box == null || view == null || !mounted) return;
    final top = box.localToGlobal(Offset.zero).dy -
        view.localToGlobal(Offset.zero).dy +
        _scroll.offset;
    if ((top - _listTop).abs() > 0.5) setState(() => _listTop = top);
  }

  @override
  Widget build(BuildContext context) {
    final f = FlowScope.of(context);
    final p = f.palette;
    final q = _query.text;
    final entries = <Object>[];
    if (q.trim().isEmpty) {
      final near = [
        for (final c in nearby)
          if (widget.countries.contains(c)) c
      ];
      if (near.isNotEmpty && widget.countries.length > near.length + 4) {
        entries
          ..add(Copy.countryNearby)
          ..addAll(near)
          ..add(Copy.countryAll);
      }
    }
    entries.addAll(searchCountries(widget.countries, q, f.lang));
    final found = entries.any((e) => e is String);

    // Which rows are on screen, to fetch only their flags.
    final offset = _scroll.hasClients ? _scroll.offset : 0.0;
    final height = _scroll.hasClients
        ? _scroll.position.viewportDimension
        : MediaQuery.sizeOf(context).height;
    final from = offset - _listTop - _row * 4;
    final to = offset - _listTop + height + _row * 8;

    var y = 0.0;
    final rows = <Widget>[];
    for (final (i, e) in entries.indexed) {
      final at = y;
      if (e is Copy) {
        y += _label;
        rows.add(SizedBox(
          height: _label,
          child: Align(
            alignment: Alignment.bottomLeft,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Txt(f.t(e).toUpperCase(),
                  size: 13,
                  weight: FontWeight.w500,
                  letterSpacing: 0.9,
                  color: p.soft),
            ),
          ),
        ));
        continue;
      }
      final code = e as String;
      y += _row;
      final on = code == widget.current;
      final name = countryName(code, f.lang);
      rows.add(Tap(
        key: ValueKey('$i-$code'),
        onTap: () => widget.onPick(code),
        label: name,
        selected: on,
        pressedColor: p.surface,
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          height: _row,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              spacing: 14,
              children: [
                Flag(
                    code: code,
                    base: widget.flags,
                    load: at + _row >= from && at <= to),
                Expanded(
                  child: Txt(name,
                      size: 16.5,
                      weight: on ? FontWeight.w500 : FontWeight.w400,
                      maxLines: 1),
                ),
                if (on) Ico(VnIcons.check, width: 20, color: p.acc),
              ],
            ),
          ),
        ),
      ));
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());

    return Screen(
      share: widget.share,
      onBack: widget.onBack,
      title: f.t(Copy.countryTitle),
      help: f.t(Copy.countryHelp),
      scroll: _scroll,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 20, bottom: 4),
          child: Field(
            controller: _query,
            placeholder: f.t(Copy.countrySearch),
            search: true,
          ),
        ),
        Column(
          key: _list,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...rows,
            if (!found)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Txt(f.t(Copy.countryNone),
                    size: 15, height: 21, color: p.mid),
              ),
          ],
        ),
      ],
    );
  }
}
