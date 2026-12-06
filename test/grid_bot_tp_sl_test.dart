import 'package:flutter_test/flutter_test.dart';
import 'package:trading_pionex/data/models/grid_bot.dart';

GridBot botWith({
  String? profitStopType,
  String? profitStop,
  bool stopProfitEnabled = false,
  String? lossStopType,
  String? lossStop,
  bool stopLossEnabled = false,
}) {
  return GridBot.fromPionexOrder({
    'buOrderId': 'bot-1',
    'buOrderData': {
      'buOrderId': 'bot-1',
      'base': 'ETH.PERP',
      'quote': 'USDT',
      'status': 'running',
      'trend': 'long',
      'top': '5000',
      'bottom': '2000',
      'profitStopType': profitStopType,
      'profitStop': profitStop,
      'stopProfitEnabled': stopProfitEnabled,
      'lossStopType': lossStopType,
      'lossStop': lossStop,
      'stopLossEnabled': stopLossEnabled,
    },
  }, appInitiated: false);
}

void main() {
  group('TP/SL card display (Pionex set, card blank bug)', () {
    test('price TP shows even though stopProfitEnabled never flips true', () {
      final b = botWith(profitStopType: 'price', profitStop: '5000');
      expect(b.takeProfitPrice, 5000);
    });

    test('blank TP stays blank', () {
      expect(botWith(profitStopType: 'price', profitStop: '').takeProfitPrice,
          isNull);
      expect(botWith().takeProfitPrice, isNull);
    });

    test('ratio/amount TP is not shown as a price', () {
      expect(
          botWith(profitStopType: 'profit_ratio', profitStop: '0.20')
              .takeProfitPrice,
          isNull);
      expect(
          botWith(profitStopType: 'profit_amount', profitStop: '30')
              .takeProfitPrice,
          isNull);
    });

    test('price SL shows; profit_amount lock is not a price', () {
      expect(
          botWith(lossStopType: 'price', lossStop: '2100').stopLossPrice, 2100);
      expect(
          botWith(lossStopType: 'profit_amount', lossStop: '30').stopLossPrice,
          isNull);
    });

    test('copyWith keeps TP/SL (GUI adds live price through copyWith)', () {
      final b = botWith(
        profitStopType: 'price',
        profitStop: '5000',
        lossStopType: 'price',
        lossStop: '2100',
      );
      final c = b.copyWith(currentPrice: 3200);
      expect(c.takeProfitPrice, 5000);
      expect(c.stopLossPrice, 2100);
      expect(c.profitStopType, 'price');
      expect(c.currentPrice, 3200);
    });
  });
}
