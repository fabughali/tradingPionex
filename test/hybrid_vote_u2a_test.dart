import 'package:flutter_test/flutter_test.dart';
import 'package:trading_pionex/data/technique/hybrid_vote.dart';

void main() {
  group('U2a entry-strength lock', () {
    test('opposite close allowed only when current >= entry', () {
      // entry 100 -> needs 100
      expect(HybridVote.oppositeCloseAllowed(currentScore: 100, entryScore: 100), isTrue);
      expect(HybridVote.oppositeCloseAllowed(currentScore: 70, entryScore: 100), isFalse);
      expect(HybridVote.oppositeCloseAllowed(currentScore: 50, entryScore: 100), isFalse);
      // entry 70 -> needs 70+
      expect(HybridVote.oppositeCloseAllowed(currentScore: 100, entryScore: 70), isTrue);
      expect(HybridVote.oppositeCloseAllowed(currentScore: 70, entryScore: 70), isTrue);
      expect(HybridVote.oppositeCloseAllowed(currentScore: 50, entryScore: 70), isFalse);
      // entry 50 -> any acting opposite (50+)
      expect(HybridVote.oppositeCloseAllowed(currentScore: 100, entryScore: 50), isTrue);
      expect(HybridVote.oppositeCloseAllowed(currentScore: 70, entryScore: 50), isTrue);
      expect(HybridVote.oppositeCloseAllowed(currentScore: 50, entryScore: 50), isTrue);
    });
  });
}