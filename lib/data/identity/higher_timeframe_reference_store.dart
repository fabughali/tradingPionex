import '../../core/core_storage.dart';

/// Persistent last-good 1D/1W reference anchored to TradingView closed bars (U2c).
class HigherTimeframeReference {
  const HigherTimeframeReference({
    required this.symbol,
    required this.resolution,
    required this.anchorBarTime,
    required this.direction,
    required this.closedBarTime,
    required this.rev,
  });

  final String symbol;
  final String resolution;
  final int anchorBarTime;
  final String direction;
  final int closedBarTime;
  final int rev;

  Map<String, dynamic> toJson() => {
        'symbol': symbol,
        'resolution': resolution,
        'anchorBarTime': anchorBarTime,
        'direction': direction,
        'closedBarTime': closedBarTime,
        'rev': rev,
      };

  static HigherTimeframeReference? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final symbol = '${raw['symbol'] ?? ''}';
    final resolution = '${raw['resolution'] ?? ''}';
    final anchor = (raw['anchorBarTime'] as num?)?.toInt();
    final direction = '${raw['direction'] ?? ''}';
    final closed = (raw['closedBarTime'] as num?)?.toInt();
    final rev = (raw['rev'] as num?)?.toInt();
    if (symbol.isEmpty || resolution.isEmpty || anchor == null || closed == null || rev == null || direction.isEmpty) {
      return null;
    }
    return HigherTimeframeReference(
      symbol: symbol,
      resolution: resolution,
      anchorBarTime: anchor,
      direction: direction,
      closedBarTime: closed,
      rev: rev,
    );
  }

  String wire() => '$symbol|$resolution|$anchorBarTime|$direction|$closedBarTime|$rev';

  static String key(String symbol, String resolution) => '${symbol.toUpperCase()}|$resolution';
}

class HigherTimeframeReferenceStore {
  HigherTimeframeReferenceStore(this._storage);
  final CoreStorage _storage;
  final Map<String, HigherTimeframeReference> _byKey = {};
  bool _loaded = false;

  void _ensureLoaded() {
    if (_loaded) return;
    _loaded = true;
    final raw = _storage.readJsonObject(_storage.higherTimeframeReferenceFile);
    if (raw == null) return;
    for (final e in raw.entries) {
      final ref = HigherTimeframeReference.fromJson(e.value);
      if (ref != null) _byKey[e.key] = ref;
    }
  }

  void _save() {
    _storage.writeJson(_storage.higherTimeframeReferenceFile, {
      for (final e in _byKey.entries) e.key: e.value.toJson(),
    });
  }

  HigherTimeframeReference? get(String symbol, String resolution) {
    _ensureLoaded();
    return _byKey[HigherTimeframeReference.key(symbol, resolution)];
  }

  /// Update only when [closedBarTime] is genuinely newer. Returns stored ref.
  HigherTimeframeReference? update({
    required String symbol,
    required String resolution,
    required int anchorBarTime,
    required String direction,
    required int closedBarTime,
  }) {
    _ensureLoaded();
    final k = HigherTimeframeReference.key(symbol, resolution);
    final prev = _byKey[k];
    if (prev != null && closedBarTime <= prev.closedBarTime) {
      return prev; // keep last-good / do not regress rev
    }
    final next = HigherTimeframeReference(
      symbol: symbol.toUpperCase(),
      resolution: resolution,
      anchorBarTime: anchorBarTime,
      direction: direction,
      closedBarTime: closedBarTime,
      rev: (prev?.rev ?? 0) + (prev == null ? 1 : (closedBarTime > prev.closedBarTime ? 1 : 0)),
    );
    _byKey[k] = next;
    _save();
    return next;
  }
}