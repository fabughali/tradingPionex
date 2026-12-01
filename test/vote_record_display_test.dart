import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trading_pionex/core/core_theme.dart';
import 'package:trading_pionex/data/models/auto_category.dart';
import 'package:trading_pionex/data/models/grid_bot.dart';
import 'package:trading_pionex/data/models/vote_state.dart';
import 'package:trading_pionex/widgets/grids_table.dart';
import 'package:trading_pionex/widgets/vote_record_line.dart';
import 'package:trading_pionex/widgets/waiting_bases_view.dart';

const _vote = VoteState(
  h1: 'LONG',
  d1: 'SHORT',
  w1: 'SHORT',
  score: 20,
  threshold: 50,
  blocked: false,
  act: null,
  text: '1H LONG / 1D SHORT / 1W SHORT = 20% LONG -> below 50% - no start/stop',
);

GridBot _bot() => GridBot(
      buOrderId: 'bot-1',
      base: 'BTC.PERP',
      quote: 'USDT',
      status: 'running',
      appInitiated: true,
      trend: GridDirection.long,
      leverage: 5,
      row: 40,
      startTime: DateTime.now().subtract(const Duration(hours: 3)),
    );

Widget _app(Widget child) => MaterialApp(
      theme: CoreTheme.light(),
      home: Scaffold(
        body: SingleChildScrollView(child: child),
      ),
    );

void main() {
  testWidgets('VoteRecordLine shows each timeframe, the score and verdict', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const VoteRecordLine(vote: _vote)));

    expect(find.text('1H LONG'), findsOneWidget);
    expect(find.text('1D SHORT'), findsOneWidget);
    expect(find.text('1W SHORT'), findsOneWidget);
    expect(find.text('20% · < 50%'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('blocked and acting verdicts read correctly', (tester) async {
    await tester.pumpWidget(
      _app(
        const Column(
          children: [
            VoteRecordLine(
              vote: VoteState(
                h1: null,
                d1: null,
                w1: null,
                score: 0,
                threshold: 50,
                blocked: true,
                text: 'blocked',
              ),
            ),
            VoteRecordLine(
              vote: VoteState(
                h1: 'SHORT',
                d1: 'SHORT',
                w1: 'SHORT',
                score: 100,
                threshold: 50,
                blocked: false,
                act: 'SHORT',
                text: 'act SHORT',
              ),
            ),
          ],
        ),
      ),
    );

    expect(find.text('0% · blocked'), findsOneWidget);
    expect(find.text('100% · act SHORT'), findsOneWidget);
    expect(find.text('1H —'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final width in <double>[420, 700, 1000, 1200, 1500]) {
    testWidgets('auto running card shows the vote at width $width', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(Size(width, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _app(
          GridsTable(
            grids: [_bot()],
            asCards: true,
            cardSort: CardSort.aToZ,
            voteFor: (_) => _vote,
          ),
        ),
      );

      expect(find.text('1H LONG'), findsOneWidget);
      expect(find.text('20% · < 50%'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('waiting card shows the vote at width $width', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _app(
          WaitingBasesView(
            waiting: const [
              (base: 'BTC', category: AutoCategory.oneHour, investment: 10.0),
            ],
            voteFor: (_) => _vote,
            voteReasonFor: (_) => _vote.text,
          ),
        ),
      );

      expect(find.text('1H LONG'), findsOneWidget);
      expect(find.text('20% · < 50%'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('no vote record -> no vote line is added', (tester) async {
    await tester.pumpWidget(
      _app(
        WaitingBasesView(
          waiting: const [
            (base: 'BTC', category: AutoCategory.oneHour, investment: 10.0),
          ],
          voteFor: (_) => null,
        ),
      ),
    );

    expect(find.text('1H LONG'), findsNothing);
    expect(find.byType(VoteRecordLine), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
