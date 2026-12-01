import '../../core/core_storage.dart';
import '../models/vote_state.dart';

/// Latest 1H/1D/1W vote record per base (2026-12-01).
///
/// The engine writes this on every vote evaluation so the GUI can show a
/// stable per-timeframe record on running and waiting cards, even when no
/// waiting reason is set. Keys are bare uppercase bases (`BTC`), so a Pionex
/// symbol like `BTC.PERP` is stored as `BTC`.
class VoteStateStore {
  VoteStateStore(this._storage);

  final CoreStorage _storage;

  /// Bare uppercase base key - strips a trailing `.PERP`.
  static String keyFor(String base) =>
      base.toUpperCase().replaceAll(RegExp(r'\.PERP$'), '');

  /// Every saved record, keyed by bare uppercase base. Malformed entries are
  /// skipped; a missing/unreadable file reads as empty.
  Map<String, VoteState> loadAll() {
    try {
      final raw = _storage.readJsonObject(_storage.voteStateFile) ?? const {};
      final out = <String, VoteState>{};
      raw.forEach((k, v) {
        if (v is Map) {
          out[keyFor(k)] = VoteState.fromJson(Map<String, dynamic>.from(v));
        }
      });
      return out;
    } catch (_) {
      return const {};
    }
  }

  VoteState? peek(String base) => loadAll()[keyFor(base)];

  /// Replaces the saved record for [base], stamping the current time.
  void record(String base, VoteState state) {
    final map = <String, dynamic>{};
    try {
      final raw = _storage.readJsonObject(_storage.voteStateFile);
      if (raw != null) map.addAll(raw);
    } catch (_) {}
    map[keyFor(base)] = {
      ...state.toJson(),
      'at': DateTime.now().toIso8601String(),
    };
    _storage.writeJson(_storage.voteStateFile, map);
  }

  void clear(String base) {
    final map = <String, dynamic>{};
    try {
      final raw = _storage.readJsonObject(_storage.voteStateFile);
      if (raw != null) map.addAll(raw);
    } catch (_) {}
    if (map.remove(keyFor(base)) != null) {
      _storage.writeJson(_storage.voteStateFile, map);
    }
  }
}
