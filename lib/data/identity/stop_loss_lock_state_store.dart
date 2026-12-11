import '../../core/core_storage.dart';

/// Per-buOrderId state for Stop Loss Lock (rewritten 2026-11-09, per the
/// user - see `sll_rules.dart`). Persisted so an engine restart never
/// re-clears an SL that SLL already locked, and never loosens a lock.
///
/// - [started]: the bot's start-of-trade TP/SL was set once (TP at the
///   range edge, SL blank) - never touched again.
/// - [lockedUsd]: the profit (USDT) SL is locked at - only ever goes up.
class StopLossLockStateStore {
  StopLossLockStateStore(this._storage) {
    load();
  }

  final CoreStorage _storage;
  final Set<String> _startedIds = {};
  final Map<String, double> _lockedUsdByBotId = {};

  /// Money taken out of a bot's margin for a top-up whose add-investment
  /// step failed (per the user, 2026-11-09): it stays booked for that bot
  /// and is retried until it is added.
  final Map<String, double> _owedByBotId = {};

  /// When SL was last cleared for a top-up (per the user, 2026-11-15): the
  /// $50 lock waits [sllLockPauseAfterTopUp] after this, then starts fresh.
  final Map<String, DateTime> _topUpAtByBotId = {};

  /// Manual-only SLL recycle (2026-12-06): when a top-up set the 50% P&L
  /// percentage SL instead of blank, we arm recycle for this bot until the
  /// 30-min window ends or the SL is hit (reopen). Snapshot holds params
  /// needed to reopen the same manual trade.
  final Map<String, DateTime> _recycleArmedAtByBotId = {};
  final Map<String, Map<String, dynamic>> _recycleSnapshotByBotId = {};

  /// Manual SL signature we auto-disabled recycle for (so user re-enable sticks
  /// until SL changes to a different manual value).
  final Map<String, String> _manualSlSigByBotId = {};

  void load() {
    final raw =
        _storage.readJsonObject(_storage.stopLossLockStateFile) ?? const {};
    _startedIds.clear();
    _lockedUsdByBotId.clear();
    _owedByBotId.clear();
    _topUpAtByBotId.clear();
    _recycleArmedAtByBotId.clear();
    _recycleSnapshotByBotId.clear();
    _manualSlSigByBotId.clear();
    raw.forEach((id, value) {
      if (value is! Map) return;
      if (value['started'] == true) _startedIds.add(id);
      final usd = value['lockedUsd'];
      if (usd is num) _lockedUsdByBotId[id] = usd.toDouble();
      final owed = value['owed'];
      if (owed is num && owed > 0) _owedByBotId[id] = owed.toDouble();
      final at = DateTime.tryParse('${value['topUpAt']}');
      if (at != null) _topUpAtByBotId[id] = at;
      final recycleAt = DateTime.tryParse('${value['recycleArmedAt']}');
      if (recycleAt != null) _recycleArmedAtByBotId[id] = recycleAt;
      final snap = value['recycleSnapshot'];
      if (snap is Map) {
        _recycleSnapshotByBotId[id] = snap.map((k, v) => MapEntry('$k', v));
      }
      final ms = value['manualSlSig'];
      if (ms is String && ms.isNotEmpty) _manualSlSigByBotId[id] = ms;
    });
  }

  void _persist() {
    final ids = {
      ..._startedIds,
      ..._lockedUsdByBotId.keys,
      ..._owedByBotId.keys,
      ..._topUpAtByBotId.keys,
      ..._recycleArmedAtByBotId.keys,
      ..._recycleSnapshotByBotId.keys,
      ..._manualSlSigByBotId.keys,
    };
    _storage.writeJson(_storage.stopLossLockStateFile, {
      for (final id in ids)
        id: {
          'started': _startedIds.contains(id),
          if (_lockedUsdByBotId[id] != null) 'lockedUsd': _lockedUsdByBotId[id],
          if (_owedByBotId[id] != null) 'owed': _owedByBotId[id],
          if (_topUpAtByBotId[id] != null)
            'topUpAt': _topUpAtByBotId[id]!.toIso8601String(),
          if (_recycleArmedAtByBotId[id] != null)
            'recycleArmedAt': _recycleArmedAtByBotId[id]!.toIso8601String(),
          if (_recycleSnapshotByBotId[id] != null)
            'recycleSnapshot': _recycleSnapshotByBotId[id],
          if (_manualSlSigByBotId[id] != null)
            'manualSlSig': _manualSlSigByBotId[id],
        },
    });
  }

  DateTime? lastTopUpAt(String buOrderId) => _topUpAtByBotId[buOrderId];

  /// SL was cleared on Pionex for a top-up: the old lock is gone, and the
  /// pause before a fresh lock restarts from [at].
  void markSlClearedForTopUp(String buOrderId, DateTime at) {
    _lockedUsdByBotId.remove(buOrderId);
    _topUpAtByBotId[buOrderId] = at;
    _persist();
  }

  /// Manual recycle (2026-12-06): after a top-up we set a 50% P&L percentage
  /// SL (not blank). The 30-min pause still applies; after the window SLL
  /// applies scenario 1. The snapshot is kept for scenario 2 reopen.
  void markRecycleArmed(
    String buOrderId,
    DateTime at,
    Map<String, dynamic> snapshot,
  ) {
    _lockedUsdByBotId.remove(buOrderId);
    _topUpAtByBotId[buOrderId] = at;
    _recycleArmedAtByBotId[buOrderId] = at;
    _recycleSnapshotByBotId[buOrderId] = snapshot;
    _persist();
  }

  DateTime? recycleArmedAt(String buOrderId) =>
      _recycleArmedAtByBotId[buOrderId];

  Map<String, dynamic>? recycleSnapshot(String buOrderId) =>
      _recycleSnapshotByBotId[buOrderId];

  bool isRecycleArmed(String buOrderId) =>
      _recycleArmedAtByBotId.containsKey(buOrderId);

  Set<String> recycleArmedIds() => _recycleArmedAtByBotId.keys.toSet();

  String? manualSlSig(String buOrderId) => _manualSlSigByBotId[buOrderId];

  void setManualSlSig(String buOrderId, String? sig) {
    if (sig == null || sig.isEmpty) {
      if (_manualSlSigByBotId.remove(buOrderId) == null) return;
      _persist();
      return;
    }
    if (_manualSlSigByBotId[buOrderId] == sig) return;
    _manualSlSigByBotId[buOrderId] = sig;
    _persist();
  }

  /// Arm recycle for reopen monitoring without touching top-up/lock state.
  /// Used for manual trades that have an app-managed SL (-300%/50% etc.) so any
  /// SL-hit close can reopen them.
  void markRecycleMonitorArmed(String buOrderId, Map<String, dynamic> snapshot) {
    final had = _recycleArmedAtByBotId.containsKey(buOrderId);
    _recycleArmedAtByBotId[buOrderId] ??= DateTime.now();
    _recycleSnapshotByBotId[buOrderId] = snapshot;
    // No-op if already armed with same snapshot? still persist to refresh snapshot.
    _persist();
    if (!had) {
      // no extra side effects
    }
  }

  void updateRecycleSnapshot(String buOrderId, Map<String, dynamic> snapshot) {
    if (!_recycleArmedAtByBotId.containsKey(buOrderId)) return;
    _recycleSnapshotByBotId[buOrderId] = snapshot;
    _persist();
  }

  void clearRecycleArmed(String buOrderId) {
    final removed = (_recycleArmedAtByBotId.remove(buOrderId) != null) |
        (_recycleSnapshotByBotId.remove(buOrderId) != null);
    if (removed) _persist();
  }

  double? owed(String buOrderId) => _owedByBotId[buOrderId];

  /// All booked top-up money, across bots.
  double get totalOwed => _owedByBotId.values.fold(0.0, (a, b) => a + b);

  /// 0 (or less) clears it.
  void setOwed(String buOrderId, double amount) {
    if (amount > 0) {
      _owedByBotId[buOrderId] = amount;
    } else if (_owedByBotId.remove(buOrderId) == null) {
      return;
    }
    _persist();
  }

  bool started(String buOrderId) => _startedIds.contains(buOrderId);

  void markStarted(String buOrderId) {
    if (_startedIds.add(buOrderId)) _persist();
  }

  double? lockedUsd(String buOrderId) => _lockedUsdByBotId[buOrderId];

  /// Never lowers an existing lock.
  void recordLock(String buOrderId, double usd) {
    final current = _lockedUsdByBotId[buOrderId];
    if (current != null && usd <= current) return;
    _lockedUsdByBotId[buOrderId] = usd;
    _persist();
  }

  void forget(String buOrderId) {
    final removed =
        _startedIds.remove(buOrderId) |
        (_lockedUsdByBotId.remove(buOrderId) != null) |
        (_owedByBotId.remove(buOrderId) != null) |
        (_topUpAtByBotId.remove(buOrderId) != null) |
        (_recycleArmedAtByBotId.remove(buOrderId) != null) |
        (_recycleSnapshotByBotId.remove(buOrderId) != null) |
        (_manualSlSigByBotId.remove(buOrderId) != null);
    if (removed) _persist();
  }
}
