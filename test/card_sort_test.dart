import 'package:flutter_test/flutter_test.dart';
import 'package:trading_pionex/data/models/grid_bot.dart';
import 'package:trading_pionex/widgets/grids_table.dart';

GridBot bot(String base, double actual, double price) => GridBot(
      buOrderId: base,
      base: base,
      quote: 'USDT',
      status: 'running',
      appInitiated: false,
      actualInvestment: actual,
      positionSize: 1,
      entryPrice: 100,
      currentPrice: price,
    );

void main() {
  // $ and % order deliberately differ:
  // A: +$10 (+10%) · B: +$2 (+20%) · C: -$10 (-20%)
  final bots = [bot('A', 100, 110), bot('B', 10, 102), bot('C', 50, 90)];

  List<String> bases(CardSort s) =>
      sortGridCards(bots, s).map((g) => g.base).toList();

  group('card sort - same function for auto and manual lists', () {
    test('dollar gainers/losers use profitAmount', () {
      expect(bases(CardSort.gainers), ['A', 'B', 'C']);
      expect(bases(CardSort.losers), ['C', 'B', 'A']);
    });

    test('percent gainers/losers use profitPercent', () {
      expect(bases(CardSort.gainersPercent), ['B', 'A', 'C']);
      expect(bases(CardSort.losersPercent), ['C', 'A', 'B']);
    });

    test('cycle includes percent sorts', () {
      expect(
        CardSort.values.map((s) => s.name),
        containsAll(['gainersPercent', 'losersPercent']),
      );
      expect(nextCardSort(CardSort.losers), CardSort.gainersPercent);
      expect(nextCardSort(CardSort.losersPercent), CardSort.duration);
    });
  });
}
