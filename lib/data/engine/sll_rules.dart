/// Stop Loss Lock rules (2026-11-09, per the user's exact spec). SLL is
/// mandatory for every running Auto bot - no toggle.
///
/// - A trade starts with TP and SL blank.
/// - P&L >= 300%: move money from extra margin into the investment so the
///   actual investment becomes the next whole dollar (0.55 -> 1, 1.2 -> 2,
///   2.00 -> 3), i.e. +1 each time once it is whole; repeated (30 min
///   cooldown between adds, see below) while P&L stays >= 300% until extra
///   margin is 0. If extra margin is under $1, the whole extra margin is
///   moved.
/// - P&L >= $50: SL locks profit at P&L - $20 in $10 steps ($50 -> $30,
///   $60 -> $40, ...); it only ever moves up.
/// - Before every top-up SL is set blank (2026-11-15, per the user). The $50
///   lock then waits [sllLockPauseAfterTopUp] (30 min, per the user,
///   2026-12-06) after the last top-up and starts from scratch, ignoring
///   any earlier lock.
library;

const Duration sllLockPauseAfterTopUp = Duration(minutes: 30);

/// P&L percent needed to add investment (per the user, 2026-12-06: 300%,
/// not 200%).
const double sllTopUpPnlPercent = 300;

/// Wait after a top-up before the NEXT top-up (per the user, 2026-12-06):
/// even if P&L stays >= 300%, the next extra-margin -> investment add waits
/// this long after the last add. Separate from the $50 lock pause above.
const Duration sllTopUpCooldown = Duration(minutes: 30);

/// True while [lastTopUpAt] is still within [sllTopUpCooldown] of [now] -
/// no new top-up in that window.
bool sllTopUpOnCooldown(DateTime? lastTopUpAt, DateTime now) =>
    lastTopUpAt != null && now.difference(lastTopUpAt) < sllTopUpCooldown;

/// How much to move from extra margin into the investment, or 0 for none.
double sllTopUpAmount({
  required double actualInvestment,
  required double extraMargin,
}) {
  final extra = _round(extraMargin);
  if (extra <= 0) return 0;
  if (extra < 1) return extra;
  final actual = _round(actualInvestment);
  final need = _round(actual.floorToDouble() + 1 - actual);
  return need < extra ? need : extra;
}

/// The profit (USDT) SL should lock for floating P&L [profit], or null
/// below $50.
double? sllLockUsd(double profit) {
  if (profit < 50) return null;
  return ((profit / 10).floor() * 10 - 20).toDouble();
}

double _round(double v) => (v * 100).round() / 100;
