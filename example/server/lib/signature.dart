// The check every webhook receiver runs before trusting a VerifNer event.
//
// The `VerifNer-Signature` header is `t=<unix seconds>,v1=<hex>`, where v1 is
// the HMAC-SHA256, keyed with the endpoint's secret, of "<t>.<raw body>".
import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Signatures older (or newer) than this are refused, as VerifNer's own
/// receivers do: a captured request cannot be replayed later.
const Duration signatureTolerance = Duration(seconds: 300);

/// Whether [header] signs [body] with [secret], within [signatureTolerance]
/// of [now]. Compares in constant time.
bool signatureOk(String? header, String body, String? secret, {DateTime? now}) {
  if (secret == null || secret.isEmpty || header == null) return false;
  final parts = <String, String>{};
  for (final kv in header.split(',')) {
    final i = kv.indexOf('=');
    if (i > 0) parts[kv.substring(0, i).trim()] = kv.substring(i + 1).trim();
  }
  final t = int.tryParse(parts['t'] ?? '');
  final v1 = parts['v1'];
  if (t == null || v1 == null || v1.isEmpty) return false;
  final at = (now ?? DateTime.now()).millisecondsSinceEpoch ~/ 1000;
  if ((at - t).abs() > signatureTolerance.inSeconds) return false;
  return _same(sign(secret, t, body), v1);
}

/// The v1 value for [body] sent at [t] (seconds).
String sign(String secret, int t, String body) =>
    Hmac(sha256, utf8.encode(secret))
        .convert(utf8.encode('$t.$body'))
        .toString();

bool _same(String a, String b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
  }
  return diff == 0;
}
