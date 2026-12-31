/// A short fingerprint of a text (FNV-1a, 32 bits, as eight hex digits). It
/// tells changed or damaged content apart; it is not a signature, since
/// anyone can compute it (D110).
library;

import 'dart:convert';

String fnv1a(String text) {
  var h = 0x811c9dc5;
  for (final unit in text.codeUnits) {
    // The FNV prime is 2^24 + 0x193: multiplied in two parts, so no step
    // passes 2^53 and the web, where numbers are doubles, gets the same.
    final x = h ^ unit;
    h = (((x << 24) & 0xffffffff) + x * 0x193) & 0xffffffff;
  }
  return h.toRadixString(16).padLeft(8, '0');
}

/// [value] as JSON that reads the same on the desktop and the web: a whole
/// number held as a double is written as an int, since the web writes `1.0`
/// as `1` and the desktop as `1.0`. Fingerprints are taken over this, so a
/// file made on one is not refused as edited on the other.
String canonicalJson(Object? value) => jsonEncode(_canonical(value));

Object? _canonical(Object? v) => switch (v) {
  final double d when d.isFinite && d == d.truncateToDouble() => d.toInt(),
  final Map<Object?, Object?> m => {for (final e in m.entries) '${e.key}': _canonical(e.value)},
  final List<Object?> l => [for (final e in l) _canonical(e)],
  _ => v,
};
