/// One saved 1H/1D/1W Hybrid vote evaluation for a pair (2026-12-01).
///
/// Display-only: the engine writes the same numbers it already used to trade
/// (`HybridVote`), so the GUI can show a stable record on running and waiting
/// cards. [h1], [d1], [w1] and [act] are `LONG` / `SHORT`, or null when that
/// timeframe had no reading (blocked) / the vote does not act.
class VoteState {
  const VoteState({
    this.h1,
    this.d1,
    this.w1,
    required this.score,
    required this.threshold,
    required this.blocked,
    this.act,
    required this.text,
    this.at,
  });

  final String? h1;
  final String? d1;
  final String? w1;
  final int score;
  final int threshold;
  final bool blocked;

  /// The direction the vote acts on, or null when it does not act.
  final String? act;

  /// The engine's own one-line description (`HybridVote.describe()`).
  final String text;

  /// When the engine recorded this evaluation.
  final DateTime? at;

  bool get hasReading => h1 != null || d1 != null || w1 != null;

  static int _int(Object? v, [int fallback = 0]) =>
      v is num ? v.toInt() : int.tryParse('$v') ?? fallback;

  static String? _dir(Object? v) {
    final s = v?.toString();
    return s == 'LONG' || s == 'SHORT' ? s : null;
  }

  factory VoteState.fromJson(Map<String, dynamic> json) => VoteState(
        h1: _dir(json['h1']),
        d1: _dir(json['d1']),
        w1: _dir(json['w1']),
        score: _int(json['score']),
        threshold: _int(json['threshold'], 50),
        blocked: json['blocked'] == true,
        act: _dir(json['act']),
        text: '${json['text'] ?? ''}',
        at: DateTime.tryParse('${json['at'] ?? ''}'),
      );

  Map<String, dynamic> toJson() => {
        'h1': h1,
        'd1': d1,
        'w1': w1,
        'score': score,
        'threshold': threshold,
        'blocked': blocked,
        'act': act,
        'text': text,
        if (at != null) 'at': at!.toIso8601String(),
      };
}
