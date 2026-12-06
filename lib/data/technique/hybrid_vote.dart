import '../models/signal.dart';
import '../models/trade_direction.dart';
import 'worm10_decision.dart';

/// Hybrid Decision across 1H / 1D / 1W (2026-11-28, per the user): "apply
/// 20% decision on 1h reading and 30% on 1D reading and 50% on 1w reading
/// ... app will take final decision from 1H ... if the value is less than
/// 50% then app should not start/stop this trade". Answers to the follow-up
/// questions (same day): act on the vote at every check, no waiting for a
/// new signal; 1D/1W only count signals whose own candle has closed; a pair
/// with no 1D or 1W reading is blocked; Ignite needs the vote too.
///
/// Pure logic only - the per-timeframe reading itself is the unchanged
/// Hybrid technique in `worm10_decision.dart` ([deriveWorm10Events] +
/// [worm10DecisionFor]).

/// The direction one timeframe currently says, replayed the same way the
/// retroactive audit does: start at the latest LL/HH (OPEN1) event, then walk
/// every later event forward through [worm10DecisionFor].
class TimeframeState {
  const TimeframeState({required this.direction, required this.anchor, required this.latest});

  final TradeDirection direction;

  /// The event that set [direction] (the OPEN1 start, or the last
  /// flip/recycle after it) - what a trade opened on this state records as
  /// its Open signal.
  final Worm10Event anchor;

  /// The newest eligible event of any kind.
  final Worm10Event latest;
}

/// Replays [events] (only those with `time <= eligibleUntilSec`) into the
/// timeframe's current direction. Null when no eligible OPEN1 event exists.
TimeframeState? worm10StateOf(List<Worm10Event> events, {required int eligibleUntilSec}) {
  final eligible = events.where((e) => e.time <= eligibleUntilSec).toList()
    ..sort((a, b) => a.time.compareTo(b.time));
  if (eligible.isEmpty) return null;
  final startIndex = eligible.lastIndexWhere(
    (e) => e.kind == Worm10EventKind.buyOpen1 || e.kind == Worm10EventKind.sellOpen1,
  );
  if (startIndex < 0) return null;
  var anchor = eligible[startIndex];
  var direction = worm10DecisionFor(null, anchor.kind).resultDirection!;
  for (final e in eligible.skip(startIndex + 1)) {
    final d = worm10DecisionFor(direction, e.kind);
    switch (d.action) {
      case Worm10Action.none:
      case Worm10Action.update:
        break;
      case Worm10Action.recycle:
      case Worm10Action.flip:
      case Worm10Action.openFresh:
        direction = d.resultDirection!;
        anchor = e;
    }
  }
  return TimeframeState(direction: direction, anchor: anchor, latest: eligible.last);
}

/// Last bar time (epoch seconds) whose candle of [period] has closed at [now].
int lastClosedBarTime(Duration period, DateTime now) =>
    now.toUtc().millisecondsSinceEpoch ~/ 1000 - period.inSeconds;

/// [check] with every bar after [untilSec] removed - zigzag tags, Supertrend
/// signals and RSI zones alike. The cut must happen BEFORE
/// [deriveWorm10Events]: it collapses a run of OPEN1 bars to its LAST bar,
/// which is usually the still-forming candle, so filtering derived events by
/// time afterwards would drop a whole swing that already qualified on its
/// closed bars.
Worm10Check truncateWorm10Check(Worm10Check check, int untilSec) {
  BuySellCheck cut(BuySellCheck c) => BuySellCheck(
    symbol: c.symbol,
    signals: c.signals.where((s) => s.time <= untilSec).toList(),
    latestBarTime: c.latestBarTime == null || c.latestBarTime! <= untilSec ? c.latestBarTime : untilSec,
  );
  return Worm10Check(
    symbol: check.symbol,
    zigzag: cut(check.zigzag),
    supertrend: cut(check.supertrend),
    rsiZones: check.rsiZones.where((z) => z.time <= untilSec).toList(),
    latestBarTime: check.latestBarTime == null || check.latestBarTime! <= untilSec ? check.latestBarTime : untilSec,
  );
}

/// The timeframe's state from a raw read, counting only bars up to
/// [untilSec] (closed candles).
TimeframeState? worm10StateOfCheck(Worm10Check check, int untilSec) =>
    worm10StateOf(deriveWorm10Events(truncateWorm10Check(check, untilSec)), eligibleUntilSec: untilSec);

/// Whether [latest] (a same-side OPEN1 on the closed bars up to [untilSec])
/// is a NEW swing compared with the one recorded when the trade opened at
/// [snapshotBarTime] - only a new swing recycles. A swing that just keeps
/// going moves its collapsed OPEN1 forward one bar at a time and must not
/// recycle every hour (2026-10-14 ATOM/BNB repeated recycles).
///
/// Same swing = the latest same-kind OPEN1 seen up to [snapshotBarTime] is
/// merged into [latest] (no separate same-kind event between them in the
/// full read). No same-kind OPEN1 at all up to [snapshotBarTime] = new.
bool isNewOpen1Swing(Worm10Check check, int untilSec, int snapshotBarTime, Worm10Event latest) {
  if (latest.time <= snapshotBarTime) return false;
  final atOpen = deriveWorm10Events(truncateWorm10Check(check, snapshotBarTime))
      .where((e) => e.kind == latest.kind)
      .toList();
  if (atOpen.isEmpty) return true;
  final openSwing = atOpen.last;
  final now = deriveWorm10Events(truncateWorm10Check(check, untilSec));
  return now.any((e) => e.kind == latest.kind && e.time >= openSwing.time && e.time < latest.time);
}

class HybridVote {
  const HybridVote({required this.h1, required this.d1, required this.w1});

  final TradeDirection? h1;
  final TradeDirection? d1;
  final TradeDirection? w1;

  static const weightH1 = 20;
  static const weightD1 = 30;
  static const weightW1 = 50;
  static const threshold = 50;

  /// The 1H side's total: 20 + 30 if 1D agrees + 50 if 1W agrees. 0 when
  /// 1H itself has no reading.
  int get score {
    final h = h1;
    if (h == null) return 0;
    return weightH1 + (d1 == h ? weightD1 : 0) + (w1 == h ? weightW1 : 0);
  }

  /// True when a timeframe has no reading - the pair is blocked (user's
  /// choice, 2026-11-28).
  bool get blocked => h1 == null || d1 == null || w1 == null;

  /// The direction to trade, or null = do nothing (no open, no close).
  TradeDirection? get actDirection => !blocked && score >= threshold ? h1 : null;

  String describe() {
    String n(TradeDirection? d) => d == null ? 'none' : (d == TradeDirection.long ? 'LONG' : 'SHORT');
    final verdict = blocked
        ? 'blocked (missing reading)'
        : actDirection == null
            ? 'below $threshold% - no start/stop'
            : 'act ${n(actDirection)}';
    return '1H ${n(h1)} / 1D ${n(d1)} / 1W ${n(w1)} = ${h1 == null ? 0 : score}% ${n(h1)} -> $verdict';
  }

  /// U2a: opposite vote closes a running bot only when currentScore >= entryScore.
  static bool oppositeCloseAllowed({required int currentScore, required int entryScore}) {
    return currentScore >= entryScore;
  }
}
