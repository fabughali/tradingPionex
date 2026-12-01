import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:trading_pionex/core/core_storage.dart';
import 'package:trading_pionex/data/identity/vote_state_store.dart';
import 'package:trading_pionex/data/models/vote_state.dart';

void main() {
  late Directory dir;
  late CoreStorage storage;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('vote_state_');
    storage = CoreStorage.forRoot(dir.path);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  VoteState vote({
    String? h1 = 'LONG',
    String? d1 = 'LONG',
    String? w1 = 'SHORT',
    int score = 50,
    int threshold = 50,
    bool blocked = false,
    String? act = 'LONG',
    String text = 'record',
  }) =>
      VoteState(
        h1: h1,
        d1: d1,
        w1: w1,
        score: score,
        threshold: threshold,
        blocked: blocked,
        act: act,
        text: text,
      );

  test('records a normal vote under the bare uppercase base', () {
    final store = VoteStateStore(storage);
    store.record('btc.perp', vote());

    final got = store.peek('BTC');
    expect(got, isNotNull);
    expect(got!.h1, 'LONG');
    expect(got.d1, 'LONG');
    expect(got.w1, 'SHORT');
    expect(got.score, 50);
    expect(got.threshold, 50);
    expect(got.blocked, isFalse);
    expect(got.act, 'LONG');
    expect(got.text, 'record');
    expect(got.at, isNotNull);
    expect(got.hasReading, isTrue);
  });

  test('an all-null blocked vote round-trips as blocked with no reading', () {
    final store = VoteStateStore(storage);
    store.record(
      'DOGE',
      vote(
        h1: null,
        d1: null,
        w1: null,
        score: 0,
        blocked: true,
        act: null,
        text: 'blocked',
      ),
    );

    final got = store.peek('DOGE')!;
    expect(got.h1, isNull);
    expect(got.d1, isNull);
    expect(got.w1, isNull);
    expect(got.score, 0);
    expect(got.blocked, isTrue);
    expect(got.act, isNull);
    expect(got.hasReading, isFalse);
  });

  test('a second instance reads what the first wrote', () {
    VoteStateStore(storage).record('SOL', vote(score: 70, text: 'saved'));
    final again = VoteStateStore(storage);
    expect(again.peek('sol.perp')!.score, 70);
    expect(again.peek('SOL')!.text, 'saved');
  });

  test('loadAll returns every base, keyed bare uppercase', () {
    final store = VoteStateStore(storage);
    store.record('BTC.PERP', vote(score: 100));
    store.record('eth', vote(score: 20, h1: 'SHORT', act: null));

    final all = store.loadAll();
    expect(all.keys.toSet(), {'BTC', 'ETH'});
    expect(all['BTC']!.score, 100);
    expect(all['ETH']!.score, 20);
  });

  test('clear removes exactly one base', () {
    final store = VoteStateStore(storage);
    store.record('BTC', vote());
    store.record('ETH', vote());

    store.clear('btc.perp');

    expect(store.peek('BTC'), isNull);
    expect(store.peek('ETH'), isNotNull);
  });

  test('missing file -> empty; malformed entries are skipped', () {
    final store = VoteStateStore(storage);
    expect(store.loadAll(), isEmpty);

    File(storage.voteStateFile)
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(
        jsonEncode({
          'BTC': {'h1': 'LONG', 'score': 50},
          'BROKEN': 'not a map',
          'ALSO_BAD': 12,
        }),
      );

    final all = store.loadAll();
    expect(all.keys.toSet(), {'BTC'});
    expect(all['BTC']!.h1, 'LONG');
    expect(all['BTC']!.threshold, 50, reason: 'defaults when absent');
  });
}
