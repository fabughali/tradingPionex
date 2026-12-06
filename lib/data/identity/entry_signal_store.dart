import '../../core/core_storage.dart';

/// Which worm_9_26 signal type applied at a single moment - open or close -
/// for one bot instance.
class EntrySignalMoment {
  const EntrySignalMoment({
    required this.at,
    required this.type,
    this.zone,
    this.value,
  });

  final DateTime at;
  final String type;
  final String? zone;
  final double? value;

  factory EntrySignalMoment.fromJson(Map<String, dynamic> json) =>
      EntrySignalMoment(
        at: DateTime.tryParse('${json['at']}') ?? DateTime(1970),
        type: '${json['type']}',
        zone: json['zone'] as String?,
        value: (json['value'] as num?)?.toDouble(),
      );

  Map<String, dynamic> toJson() => {
    'at': at.toIso8601String(),
    'type': type,
    if (zone != null) 'zone': zone,
    if (value != null) 'value': value,
  };
}

/// One bot instance's entry-signal record.
class EntrySignalRecord {
  const EntrySignalRecord({
    required this.base,
    required this.direction,
    required this.open,
    this.entryVoteScore,
    this.update,
    this.close,
  });

  final String base;
  /// 'long'/'short' - the bot's own trend.
  final String direction;
  final EntrySignalMoment open;
  /// U2a: frozen 1H/1D/1W vote score at open (opposite close needs >= this).
  final int? entryVoteScore;
  final EntrySignalMoment? update;
  final EntrySignalMoment? close;

  EntrySignalRecord withClose(EntrySignalMoment close) => EntrySignalRecord(
    base: base,
    direction: direction,
    open: open,
    entryVoteScore: entryVoteScore,
    update: update,
    close: close,
  );

  EntrySignalRecord withUpdate(EntrySignalMoment update) => EntrySignalRecord(
    base: base,
    direction: direction,
    open: open,
    entryVoteScore: entryVoteScore,
    update: update,
    close: close,
  );

  EntrySignalRecord withEntryVoteScore(int? score) => EntrySignalRecord(
    base: base,
    direction: direction,
    open: open,
    entryVoteScore: score,
    update: update,
    close: close,
  );

  factory EntrySignalRecord.fromJson(Map<String, dynamic> json) =>
      EntrySignalRecord(
        base: '${json['base']}',
        direction: '${json['direction']}',
        open: EntrySignalMoment.fromJson(
          (json['open'] as Map).cast<String, dynamic>(),
        ),
        entryVoteScore: (json['entryVoteScore'] as num?)?.toInt(),
        update: json['update'] == null
            ? null
            : EntrySignalMoment.fromJson(
                (json['update'] as Map).cast<String, dynamic>(),
              ),
        close: json['close'] == null
            ? null
            : EntrySignalMoment.fromJson(
                (json['close'] as Map).cast<String, dynamic>(),
              ),
      );

  Map<String, dynamic> toJson() => {
    'base': base,
    'direction': direction,
    'open': open.toJson(),
    if (entryVoteScore != null) 'entryVoteScore': entryVoteScore,
    if (update != null) 'update': update!.toJson(),
    if (close != null) 'close': close!.toJson(),
  };
}

/// Per-buOrderId entry-signal store.
class EntrySignalStore {
  EntrySignalStore(this._storage) {
    load();
  }

  final CoreStorage _storage;
  final Map<String, EntrySignalRecord> _byBotId = {};

  void load() {
    final raw = _storage.readJsonObject(_storage.entrySignalsFile) ?? const {};
    _byBotId.clear();
    raw.forEach((id, value) {
      if (value is! Map) return;
      try {
        _byBotId[id] = EntrySignalRecord.fromJson(value.cast<String, dynamic>());
      } catch (_) {
        // skip malformed
      }
    });
  }

  void _persist() {
    final out = <String, dynamic>{
      for (final entry in _byBotId.entries) entry.key: entry.value.toJson(),
    };
    _storage.writeJson(_storage.entrySignalsFile, out);
  }

  EntrySignalRecord? recordFor(String? buOrderId) =>
      buOrderId == null ? null : _byBotId[buOrderId];

  int? entryVoteScoreFor(String? buOrderId) => recordFor(buOrderId)?.entryVoteScore;

  void recordEntryVoteScore(String buOrderId, int score) {
    final existing = _byBotId[buOrderId];
    if (existing == null || existing.entryVoteScore == score) return;
    _byBotId[buOrderId] = existing.withEntryVoteScore(score);
    _persist();
  }

  void recordOpen(
    String buOrderId, {
    required String base,
    required String direction,
    required DateTime at,
    required String type,
    String? zone,
    double? value,
    int? entryVoteScore,
  }) {
    final existing = _byBotId[buOrderId];
    _byBotId[buOrderId] = EntrySignalRecord(
      base: base,
      direction: direction,
      open: EntrySignalMoment(at: at, type: type, zone: zone, value: value),
      entryVoteScore: entryVoteScore ?? existing?.entryVoteScore,
      update: existing?.update,
      close: existing?.close,
    );
    _persist();
  }

  void recordClose(
    String buOrderId, {
    required DateTime at,
    required String type,
    String? zone,
    double? value,
  }) {
    final existing = _byBotId[buOrderId];
    if (existing == null) return;
    _byBotId[buOrderId] = existing.withClose(
      EntrySignalMoment(at: at, type: type, zone: zone, value: value),
    );
    _persist();
  }

  /// Records the latest same-direction signal on a running bot.
  void recordUpdate(String buOrderId, {required DateTime at, required String type}) {
    final existing = _byBotId[buOrderId];
    if (existing == null) return;
    _byBotId[buOrderId] = existing.withUpdate(EntrySignalMoment(at: at, type: type));
    _persist();
  }

  void forget(String? buOrderId) {
    if (buOrderId == null) return;
    if (_byBotId.remove(buOrderId) != null) _persist();
  }
}