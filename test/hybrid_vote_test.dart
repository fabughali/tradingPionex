import 'package:flutter_test/flutter_test.dart';
import 'package:trading_pionex/data/technique/hybrid_vote.dart';
import 'package:trading_pionex/data/technique/worm10_decision.dart';
import 'package:trading_pionex/data/models/signal.dart';
import 'package:trading_pionex/data/models/trade_direction.dart';

const L = TradeDirection.long;
const S = TradeDirection.short;

Worm10Event ev(Worm10EventKind k, int t) => Worm10Event(kind: k, time: t);

void main() {
  group('HybridVote 20/30/50 - user examples', () {
    test('L/L/L = 100% long, act long', () {
      const v = HybridVote(h1: L, d1: L, w1: L);
      expect(v.score, 100);
      expect(v.actDirection, L);
    });
    test('L/L/S = 50% long, act long (50 is not below 50)', () {
      const v = HybridVote(h1: L, d1: L, w1: S);
      expect(v.score, 50);
      expect(v.actDirection, L);
    });
    test('L/S/L = 70% long, act long', () {
      const v = HybridVote(h1: L, d1: S, w1: L);
      expect(v.score, 70);
      expect(v.actDirection, L);
    });
    test('L/S/S = 20% long, no start/stop - and never a short', () {
      const v = HybridVote(h1: L, d1: S, w1: S);
      expect(v.score, 20);
      expect(v.actDirection, isNull);
    });
    test('mirror: S/S/S, S/S/L, S/L/S act short; S/L/L does nothing', () {
      expect(const HybridVote(h1: S, d1: S, w1: S).actDirection, S);
      expect(const HybridVote(h1: S, d1: S, w1: L).actDirection, S);
      expect(const HybridVote(h1: S, d1: L, w1: S).actDirection, S);
      expect(const HybridVote(h1: S, d1: L, w1: L).actDirection, isNull);
    });
  });

  group('HybridVote missing readings block the pair', () {
    test('any missing timeframe -> blocked, no action', () {
      expect(const HybridVote(h1: L, d1: null, w1: L).actDirection, isNull);
      expect(const HybridVote(h1: L, d1: L, w1: null).actDirection, isNull);
      expect(const HybridVote(h1: null, d1: L, w1: L).actDirection, isNull);
      expect(const HybridVote(h1: L, d1: L, w1: null).blocked, isTrue);
    });
  });

  group('worm10StateOf replay', () {
    test('no OPEN1 event -> null', () {
      expect(worm10StateOf([ev(Worm10EventKind.zigzagBuy, 10)], eligibleUntilSec: 100), isNull);
      expect(worm10StateOf(const [], eligibleUntilSec: 100), isNull);
    });
    test('latest OPEN1 then an opposite zigzag flips the state', () {
      final s = worm10StateOf([
        ev(Worm10EventKind.sellOpen1, 10),
        ev(Worm10EventKind.buyOpen1, 20),
        ev(Worm10EventKind.zigzagSell, 30),
      ], eligibleUntilSec: 100)!;
      expect(s.direction, S);
      expect(s.anchor.time, 30);
      expect(s.latest.time, 30);
    });
    test('same-direction zigzag is an update - anchor stays on the OPEN1', () {
      final s = worm10StateOf([
        ev(Worm10EventKind.buyOpen1, 20),
        ev(Worm10EventKind.zigzagBuy, 30),
      ], eligibleUntilSec: 100)!;
      expect(s.direction, L);
      expect(s.anchor.time, 20);
      expect(s.latest.time, 30);
    });
    test('events after eligibleUntil (forming candle) are ignored', () {
      final s = worm10StateOf([
        ev(Worm10EventKind.buyOpen1, 20),
        ev(Worm10EventKind.zigzagSell, 90),
      ], eligibleUntilSec: 50)!;
      expect(s.direction, L);
      expect(worm10StateOf([ev(Worm10EventKind.buyOpen1, 60)], eligibleUntilSec: 50), isNull);
    });
    test('starts from the LATEST OPEN1, not an older one', () {
      final s = worm10StateOf([
        ev(Worm10EventKind.buyOpen1, 10),
        ev(Worm10EventKind.zigzagSell, 15),
        ev(Worm10EventKind.sellOpen1, 20),
        ev(Worm10EventKind.zigzagSell, 25),
      ], eligibleUntilSec: 100)!;
      expect(s.direction, S);
      expect(s.anchor.time, 20);
    });
  });

  group('closed candles are cut BEFORE deriving events', () {
    // Hourly bars at t = k * 3600. An old HH swing (SELL_OPEN1 @ bar 5), then
    // Supertrend turns short and RSI blue from bar 9; LL tags on bars 11..15,
    // bar 15 still forming (cutoff = bar 14).
    const hr = 3600;
    Worm10Check build({List<int> llBars = const [11, 12, 13, 14, 15], Map<int, RsiZone> rsiOverride = const {}}) {
      final rsi = <RsiZoneSample>[];
      for (var b = 0; b <= 20; b++) {
        final zone = rsiOverride[b] ?? (b <= 6 ? RsiZone.yellow : (b <= 8 ? RsiZone.white : RsiZone.blue));
        rsi.add(RsiZoneSample(zone: zone, time: b * hr));
      }
      return Worm10Check(
        symbol: 'TESTUSD',
        zigzag: BuySellCheck(
          symbol: 'TESTUSD',
          signals: [
            const Signal(tag: SignalTag.hh, time: 5 * hr),
            for (final b in llBars) Signal(tag: SignalTag.ll, time: b * hr),
          ],
          latestBarTime: null,
        ),
        supertrend: BuySellCheck(
          symbol: 'TESTUSD',
          signals: const [Signal(tag: SignalTag.buy, time: 1 * hr), Signal(tag: SignalTag.sell, time: 9 * hr)],
          latestBarTime: null,
        ),
        rsiZones: rsi,
        latestBarTime: null,
      );
    }

    test('a swing still running on the forming candle keeps its closed bars: LONG, not the old SHORT', () {
      final s = worm10StateOfCheck(build(), 14 * hr)!;
      expect(s.direction, L);
      expect(s.anchor.kind, Worm10EventKind.buyOpen1);
      expect(s.anchor.time, 14 * hr);
      // The naive way (derive first, then drop by time) loses the swing:
      final naive = worm10StateOf(deriveWorm10Events(build()), eligibleUntilSec: 14 * hr)!;
      expect(naive.direction, S);
    });

    test('recycle: the same swing extending by one bar is NOT a new swing', () {
      final c = build();
      final latest = worm10StateOfCheck(c, 14 * hr)!.latest;
      // Trade opened when the run's collapsed OPEN1 was bar 13.
      expect(isNewOpen1Swing(c, 14 * hr, 13 * hr, latest), isFalse);
    });

    test('recycle: a separate later swing IS a new swing', () {
      // RSI leaves blue on bars 14-15 (run broken), a new LL run on 17-18.
      final c = build(
        llBars: const [11, 12, 13, 17, 18],
        rsiOverride: const {14: RsiZone.white, 15: RsiZone.white},
      );
      final latest = worm10StateOfCheck(c, 18 * hr)!.latest;
      expect(latest.time, 18 * hr);
      expect(isNewOpen1Swing(c, 18 * hr, 13 * hr, latest), isTrue);
    });

    test('recycle: never on the event that opened the trade', () {
      final c = build();
      final latest = worm10StateOfCheck(c, 14 * hr)!.latest;
      expect(isNewOpen1Swing(c, 14 * hr, 14 * hr, latest), isFalse);
    });
  });

  test('lastClosedBarTime: a bar is closed once its whole period passed', () {
    final now = DateTime.utc(2026, 11, 28, 12);
    final epoch = now.millisecondsSinceEpoch ~/ 1000;
    expect(lastClosedBarTime(const Duration(days: 1), now), epoch - 86400);
  });
}
