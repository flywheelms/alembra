/// Hybrid logical clocks (G3, docs/GoogleDrive.md, Records): every record's
/// id is a timestamp that orders changes across devices, even when a
/// device's clock runs fast or slow.
library;

import 'dart:math';

/// One hybrid logical clock reading: wall-clock milliseconds, a counter for
/// changes within the same millisecond (or while the clock is behind), and
/// the replica that made it. Its string form sorts in causal order.
class Hlc implements Comparable<Hlc> {
  const Hlc(this.millis, this.counter, this.replica);

  /// Reads a record id such as `1766484902123-0000-r7f3k2`.
  factory Hlc.parse(String id) {
    final parts = id.split('-');
    if (parts.length < 3) throw FormatException('Not a record id: $id');
    return Hlc(int.parse(parts[0]), int.parse(parts[1]), parts.sublist(2).join('-'));
  }

  static Hlc? tryParse(String id) {
    try {
      return Hlc.parse(id);
    } on FormatException {
      return null;
    }
  }

  final int millis;
  final int counter;
  final String replica;

  /// Fixed widths, so sorting the strings sorts the clocks.
  @override
  String toString() => '${millis.toString().padLeft(13, '0')}-${counter.toString().padLeft(4, '0')}-$replica';

  @override
  int compareTo(Hlc other) => toString().compareTo(other.toString());

  @override
  bool operator ==(Object other) => other is Hlc && other.toString() == toString();

  @override
  int get hashCode => toString().hashCode;
}

/// A replica's clock. [next] stamps a change made here; [observe] takes in a
/// change from another replica, so nothing made here afterwards can sort
/// before it, whatever this device's clock says.
class HlcClock {
  HlcClock(this.replica, {DateTime Function()? now}) : _now = now ?? DateTime.now;

  final String replica;
  final DateTime Function() _now;
  int _millis = 0;
  int _counter = 0;

  Hlc next() {
    final wall = _now().millisecondsSinceEpoch;
    if (wall > _millis) {
      _millis = wall;
      _counter = 0;
    } else {
      _counter++;
    }
    return Hlc(_millis, _counter, replica);
  }

  void observe(Hlc remote) {
    final wall = _now().millisecondsSinceEpoch;
    final m = max(wall, max(_millis, remote.millis));
    if (m == _millis && m == remote.millis) {
      _counter = max(_counter, remote.counter) + 1;
    } else if (m == _millis) {
      _counter++;
    } else if (m == remote.millis) {
      _counter = remote.counter + 1;
    } else {
      _counter = 0;
    }
    _millis = m;
  }
}

/// A new replica id: six random lowercase letters and digits. Each running
/// copy of the app has one (one per desktop install, one per browser profile).
String newReplicaId([Random? random]) {
  final rng = random ?? Random.secure();
  const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
  return [for (var i = 0; i < 6; i++) chars[rng.nextInt(chars.length)]].join();
}
