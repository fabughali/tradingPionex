import 'package:flutter_test/flutter_test.dart';
import 'package:trading_pionex/core/core_storage.dart';
import 'package:trading_pionex/data/identity/higher_timeframe_reference_store.dart';
import 'dart:io';

void main() {
  test('U2c boRef rev only advances on newer closed bar and keeps last-good', () async {
    final dir = await Directory.systemTemp.createTemp('tp-htfref-');
    final storage = CoreStorage.forRoot(dir.path);
    final store = HigherTimeframeReferenceStore(storage);

    final a = store.update(symbol: 'BTCUSDT', resolution: 'D', anchorBarTime: 100, direction: 'LONG', closedBarTime: 1000);
    expect(a!.rev, 1);
    final b = store.update(symbol: 'BTCUSDT', resolution: 'D', anchorBarTime: 100, direction: 'LONG', closedBarTime: 1000);
    expect(b!.rev, 1); // same bar => no rev bump
    final c = store.update(symbol: 'BTCUSDT', resolution: 'D', anchorBarTime: 200, direction: 'SHORT', closedBarTime: 2000);
    expect(c!.rev, 2);
    expect(c.direction, 'SHORT');
    // older bar must not regress
    final d = store.update(symbol: 'BTCUSDT', resolution: 'D', anchorBarTime: 50, direction: 'LONG', closedBarTime: 500);
    expect(d!.closedBarTime, 2000);
    expect(d.rev, 2);
    expect(d.direction, 'SHORT');
  });
}