import 'package:flutter/material.dart';

import '../data/models/vote_state.dart';

/// Compact one-line 1H/1D/1W vote record for a card (2026-12-01).
///
/// Colours each timeframe by its side (green LONG, red SHORT, muted none) and
/// appends the score with the vote's verdict. The full engine text and
/// timestamp are in the tooltip. Wraps rather than overflowing at narrow card
/// widths.
class VoteRecordLine extends StatelessWidget {
  const VoteRecordLine({super.key, required this.vote});

  final VoteState vote;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Color dirColor(String? d) => switch (d) {
          'LONG' => Colors.green.shade700,
          'SHORT' => Colors.red.shade700,
          _ => scheme.outline,
        };
    Widget chip(String label, String? d) => Text(
          '$label ${d ?? '—'}',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: dirColor(d),
          ),
        );
    final verdict = vote.blocked
        ? 'blocked'
        : vote.act != null
            ? 'act ${vote.act}'
            : '< ${vote.threshold}%';
    final at = vote.at;
    return Tooltip(
      message: [
        vote.text.isEmpty ? '1H/1D/1W vote' : vote.text,
        if (at != null) 'Recorded ${_time(at)}',
      ].join('\n'),
      child: Wrap(
        spacing: 8,
        runSpacing: 2,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          chip('1H', vote.h1),
          chip('1D', vote.d1),
          chip('1W', vote.w1),
          Text(
            '${vote.score}% · $verdict',
            style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  static String _time(DateTime t) {
    final l = t.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(l.day)}/${two(l.month)} ${two(l.hour)}:${two(l.minute)}';
  }
}
