import 'package:flutter_test/flutter_test.dart';
import 'package:trading_pionex/data/models/signal.dart';
import 'package:trading_pionex/data/tradingview/signals_reader.dart';

void main() {
  group('U2b/U3 sequential merge', () {
    test('merges only when same bar time', () {
      final spy = Worm10SideSnapshot(symbol: 'BTCUSDT', scriptLabel: 'spy_9_26', latestBarTime: 1000, error: null, rsiZones: const []);
      final worm = Worm10SideSnapshot(symbol: 'BTCUSDT', scriptLabel: 'worm_10_26', latestBarTime: 1000, error: null, zigzagSignals: const [], supertrendSignals: const []);
      final r = mergeSequentialWorm10Snapshots(spy: spy, worm: worm);
      expect(r.check, isNotNull);
      expect(r.notReady, isFalse);
      expect(r.check!.latestBarTime, 1000);
    });

    test('rejects bar-time mismatch', () {
      final spy = Worm10SideSnapshot(symbol: 'BTCUSDT', scriptLabel: 'spy_9_26', latestBarTime: 1000, error: null);
      final worm = Worm10SideSnapshot(symbol: 'BTCUSDT', scriptLabel: 'worm_10_26', latestBarTime: 2000, error: null);
      final r = mergeSequentialWorm10Snapshots(spy: spy, worm: worm);
      expect(r.check, isNull);
      expect(r.notReady, isFalse);
      expect(r.skipReason, contains('mismatch'));
    });

    test('empty/missing bar time is not-ready (not hard failure)', () {
      final spy = Worm10SideSnapshot(symbol: 'BTCUSDT', scriptLabel: 'spy_9_26', latestBarTime: null, error: null);
      final worm = Worm10SideSnapshot(symbol: 'BTCUSDT', scriptLabel: 'worm_10_26', latestBarTime: 2000, error: null);
      final r = mergeSequentialWorm10Snapshots(spy: spy, worm: worm);
      expect(r.check, isNull);
      expect(r.notReady, isTrue);
    });

    test('hard failure stays hard failure', () {
      final spy = Worm10SideSnapshot(symbol: 'BTCUSDT', scriptLabel: 'spy_9_26', latestBarTime: 1000, error: 'spy_9_26 not found');
      final worm = Worm10SideSnapshot(symbol: 'BTCUSDT', scriptLabel: 'worm_10_26', latestBarTime: 1000, error: null);
      final r = mergeSequentialWorm10Snapshots(spy: spy, worm: worm);
      expect(r.check, isNull);
      expect(r.notReady, isFalse);
      expect(r.skipReason, contains('hard failure'));
    });
  });
}