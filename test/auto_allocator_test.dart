import 'package:flutter_test/flutter_test.dart';
import 'package:trading_pionex/data/engine/auto_allocator.dart';

void main() {
  group('U5 auto allocator (Pionex-adapted)', () {
    test('ranks by 30d realized desc, thin history treated as 0', () {
      final plan = allocateAutoInvestments(
        candidates: const [
          AutoAllocationCandidate(key: 'A|1H', pair: 'A', desiredInvestment: 10, minInvestment: 1, realized30dUsd: 5, hasHistory: true, isOpenOrResting: false),
          AutoAllocationCandidate(key: 'B|1H', pair: 'B', desiredInvestment: 10, minInvestment: 1, realized30dUsd: 20, hasHistory: true, isOpenOrResting: false),
          AutoAllocationCandidate(key: 'C|1H', pair: 'C', desiredInvestment: 10, minInvestment: 1, realized30dUsd: 0, hasHistory: false, isOpenOrResting: false),
        ],
        freeBudgetUsdt: 1000,
        committedAutoBudgetUsdt: 0,
      );
      expect(plan.results[0].key, 'B|1H');
      expect(plan.results[0].rank, 1);
      expect(plan.results[1].key, 'A|1H');
      expect(plan.results[2].key, 'C|1H');
    });

    test('max 5 concurrent holds open slots and blocks extras', () {
      final candidates = List.generate(7, (i) => AutoAllocationCandidate(
        key: 'P$i|1H', pair: 'P$i', desiredInvestment: 10, minInvestment: 1,
        realized30dUsd: (100 - i).toDouble(), hasHistory: true, isOpenOrResting: i < 4,
      ));
      final plan = allocateAutoInvestments(candidates: candidates, freeBudgetUsdt: 1000, committedAutoBudgetUsdt: 0, maxConcurrent: 5);
      final fits = plan.results.where((r) => r.fits).map((r) => r.key).toList();
      expect(fits.length, 5);
      expect(fits, contains('P0|1H'));
      expect(fits, contains('P4|1H')); // 4 open + 1 new = 5
      expect(plan.results.firstWhere((r) => r.key == 'P5|1H').fits, isFalse);
    });

    test('min investment drop gives waiting reason', () {
      final plan = allocateAutoInvestments(
        candidates: const [
          AutoAllocationCandidate(key: 'BIG|1H', pair: 'BIG', desiredInvestment: 100, minInvestment: 100, realized30dUsd: 10, hasHistory: true, isOpenOrResting: false),
        ],
        freeBudgetUsdt: 10, // pool 8.5, share 8.5 < min 100
        committedAutoBudgetUsdt: 0,
      );
      expect(plan.results.single.fits, isFalse);
      expect(plan.results.single.reason, contains('min'));
    });
  });
}