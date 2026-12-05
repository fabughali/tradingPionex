import '../../core/core_storage.dart';

/// Per-bot SLL OFF switch (2026-12-05).
///
/// Default is ON for every trade. Only bot IDs present in this file are
/// disabled. The file is shared by the GUI (writes) and the engine (reads),
/// so reads are tolerant of a missing/partial file.
class SllDisabledStore {
  SllDisabledStore(this._storage);

  final CoreStorage _storage;
  Set<String> _lastGood = const {};

  Set<String> _read() {
    try {
      final ids = _storage
          .readJsonArrayStrict(_storage.sllDisabledFile)
          .map((e) => '$e')
          .where((e) => e.isNotEmpty)
          .toSet();
      _lastGood = ids;
      return ids;
    } catch (_) {
      return _lastGood;
    }
  }

  void _write(Set<String> ids) {
    _storage.writeJson(_storage.sllDisabledFile, ids.toList()..sort());
    _lastGood = Set<String>.from(ids);
  }

  bool isDisabled(String buOrderId) => _read().contains(buOrderId);

  Set<String> disabledIds() => _read();

  /// Returns the new disabled state.
  bool setDisabled(String buOrderId, bool disabled) {
    final ids = _read();
    if (disabled) {
      ids.add(buOrderId);
    } else {
      ids.remove(buOrderId);
    }
    _write(ids);
    return disabled;
  }
}
