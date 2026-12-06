class AutoAllocationCandidate {
  const AutoAllocationCandidate({
    required this.key,
    required this.pair,
    required this.desiredInvestment,
    required this.minInvestment,
    required this.realized30dUsd,
    required this.hasHistory,
    required this.isOpenOrResting,
  });

  final String key; // base|category
  final String pair;
  final double desiredInvestment;
  final double minInvestment;
  final double realized30dUsd;
  final bool hasHistory;
  final bool isOpenOrResting;
}

class AutoAllocationResult {
  const AutoAllocationResult({
    required this.key,
    required this.fits,
    required this.allocatedInvestment,
    required this.reason,
    required this.rank,
  });

  final String key;
  final bool fits;
  final double allocatedInvestment;
  final String reason;
  final int rank;

  Map<String, dynamic> toJson() => {
        'key': key,
        'fits': fits,
        'allocatedInvestment': allocatedInvestment,
        'reason': reason,
        'rank': rank,
      };
}

class AutoAllocationPlan {
  const AutoAllocationPlan({required this.results, required this.selectedKeys});
  final List<AutoAllocationResult> results;
  final Set<String> selectedKeys;
}

/// U5 (Pionex-adapted): priority allocation by 30d realized result.
/// - priority by realized30dUsd desc; thin/no history at 0; tie-break by key.
/// - running/resting bots hold slots.
/// - max [maxConcurrent] auto bots total.
/// - auto pool = 85% of (freeBudget + committedAutoBudget); 15% buffer reserved.
/// - per-pair cap = 65% of auto pool.
/// - equal shares across selected prefix, maximize count that can meet min investment.
/// - if not fit => fits false with reason (never send blocked min-size bot).
AutoAllocationPlan allocateAutoInvestments({
  required List<AutoAllocationCandidate> candidates,
  required double freeBudgetUsdt,
  required double committedAutoBudgetUsdt,
  int maxConcurrent = 5,
  double poolFraction = 0.85,
  double perPairCapFraction = 0.65,
}) {
  final poolBudget = (freeBudgetUsdt + committedAutoBudgetUsdt) * poolFraction;
  final perPairCap = poolBudget * perPairCapFraction;
  final sorted = [...candidates]
    ..sort((a, b) {
      final cmp = b.realized30dUsd.compareTo(a.realized30dUsd);
      if (cmp != 0) return cmp;
      // thin history (0) naturally lands by value; tie-break stable by key
      return a.key.compareTo(b.key);
    });

  final open = sorted.where((c) => c.isOpenOrResting).map((c) => c.key).toSet();
  final waiting = sorted.where((c) => !c.isOpenOrResting).toList();
  final selected = <String>{...open};
  final availableSlots = (maxConcurrent - open.length).clamp(0, maxConcurrent);
  final chosen = <AutoAllocationCandidate>[];

  bool canFitPrefix(List<AutoAllocationCandidate> prefix) {
    if (prefix.isEmpty) return true;
    if (open.length + prefix.length > maxConcurrent) return false;
    final share = poolBudget / (open.length + prefix.length);
    for (final c in prefix) {
      final alloc = _capAlloc(share, c.desiredInvestment, perPairCap);
      if (alloc + 1e-9 < c.minInvestment) return false;
    }
    return true;
  }

  final eligibleByPriority = waiting.take(availableSlots).toList();
  var prefixLen = 0;
  for (var i = 1; i <= eligibleByPriority.length; i++) {
    final prefix = eligibleByPriority.take(i).toList();
    if (canFitPrefix(prefix)) prefixLen = i;
  }
  // If some cannot fit due to min investment, try dropping from end (lowest priority) first.
  var dropped = <String>{};
  var prefix = eligibleByPriority.take(prefixLen).toList();
  // also allow skipping a high item that can't fit minimum while keeping lower ones? no, priority first.
  // but if the best one is too big/small, drop it and try next ones while respecting slots.
  if (prefixLen == 0 && eligibleByPriority.isNotEmpty) {
    final kept = <AutoAllocationCandidate>[];
    for (final c in eligibleByPriority) {
      final trial = [...kept, c];
      if (canFitPrefix(trial)) {
        kept.add(c);
      } else {
        dropped.add(c.key);
      }
    }
    prefix = kept;
  } else {
    for (final c in eligibleByPriority.skip(prefixLen)) {
      dropped.add(c.key);
    }
  }
  for (final c in prefix) {
    selected.add(c.key);
    chosen.add(c);
  }

  final totalCount = (open.length + chosen.length).clamp(1, 9999);
  final share = poolBudget / totalCount;
  final results = <AutoAllocationResult>[];
  var rank = 0;
  for (final c in sorted) {
    rank++;
    if (c.isOpenOrResting) {
      results.add(AutoAllocationResult(key: c.key, fits: true, allocatedInvestment: c.desiredInvestment, reason: 'already open/resting (slot held)', rank: rank));
      continue;
    }
    final idxInWaiting = waiting.indexWhere((w) => w.key == c.key);
    if (idxInWaiting >= availableSlots) {
      results.add(AutoAllocationResult(key: c.key, fits: false, allocatedInvestment: 0, reason: 'no slot: max $maxConcurrent concurrent auto bots (rank $rank)', rank: rank));
      continue;
    }
    if (selected.contains(c.key)) {
      final alloc = _capAlloc(share, c.desiredInvestment, perPairCap);
      if (alloc + 1e-9 < c.minInvestment) {
        results.add(AutoAllocationResult(key: c.key, fits: false, allocatedInvestment: 0, reason: 'share ${alloc.toStringAsFixed(2)} below min ${c.minInvestment.toStringAsFixed(2)}', rank: rank));
      } else {
        results.add(AutoAllocationResult(key: c.key, fits: true, allocatedInvestment: alloc, reason: 'fits (rank $rank, share ${alloc.toStringAsFixed(2)})', rank: rank));
      }
    } else {
      final alloc = _capAlloc(share, c.desiredInvestment, perPairCap);
      final reason = alloc + 1e-9 < c.minInvestment
          ? 'no room/share: alloc ${alloc.toStringAsFixed(2)} < min ${c.minInvestment.toStringAsFixed(2)} (rank $rank)'
          : 'no slot/priority budget (rank $rank)';
      results.add(AutoAllocationResult(key: c.key, fits: false, allocatedInvestment: 0, reason: reason, rank: rank));
    }
  }
  return AutoAllocationPlan(results: results, selectedKeys: selected);
}

double _capAlloc(double share, double desired, double perPairCap) {
  var v = share;
  if (desired > 0 && desired < v) v = desired;
  if (perPairCap > 0 && v > perPairCap) v = perPairCap;
  if (v < 0) v = 0;
  return double.parse(v.toStringAsFixed(2));
}