import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:trading_pionex/core/core_storage.dart';
import 'package:trading_pionex/data/identity/sll_disabled_store.dart';

void main() {
  late Directory dir;
  late CoreStorage storage;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('sll_disabled_');
    storage = CoreStorage.forRoot(dir.path);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('default is ON (no ids disabled)', () {
    final s = SllDisabledStore(storage);
    expect(s.isDisabled('bot1'), isFalse);
    expect(s.disabledIds(), isEmpty);
  });

  test('toggle OFF then ON for one bot only', () {
    final s = SllDisabledStore(storage);
    expect(s.setDisabled('bot1', true), isTrue);
    expect(s.isDisabled('bot1'), isTrue);
    expect(s.isDisabled('bot2'), isFalse);
    expect(s.disabledIds(), {'bot1'});

    expect(s.setDisabled('bot1', false), isFalse);
    expect(s.isDisabled('bot1'), isFalse);
    expect(s.disabledIds(), isEmpty);
  });

  test('persists across instances', () {
    SllDisabledStore(storage).setDisabled('botA', true);
    SllDisabledStore(storage).setDisabled('botB', true);
    final again = SllDisabledStore(storage);
    expect(again.disabledIds(), {'botA', 'botB'});
    expect(again.isDisabled('botA'), isTrue);
    expect(again.isDisabled('botC'), isFalse);
  });
}
