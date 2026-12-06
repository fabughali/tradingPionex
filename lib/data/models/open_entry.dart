import '../technique/worm10_decision.dart';
import 'grid_bot.dart';

/// What a pair's currently-open (or just-confirmed, in dry-run) position was
/// entered on - records the direction/time/price to detect the opposite-
/// signal close later, plus which exact bot id it targets (the same-id close
/// guard, PRD rule 4). In-memory only; resets on engine restart (fully
/// re-derivable from Pionex + brain/trades.jsonl, same as the original).
class OpenEntry {
  const OpenEntry({
    required this.direction,
    required this.entryTime,
    required this.entryPrice,
    required this.investment,
    this.buOrderId,
    this.openEventType,
    this.openEventTime,
    this.entryVoteScore,
  });

  final GridDirection direction;
  final int entryTime;
  final double entryPrice;
  final double investment;
  final String? buOrderId;

  /// Worm10 Hybrid Decision technique (2026-10-25) - which exact event
  /// type opened this trade, alongside [entryTime] for its bar time.
  final Worm10EventKind? openEventType;

  /// The 1H bar time of the event that opened this bot.
  final int? openEventTime;

  /// 1H/1D/1W Hybrid vote score (0..100) that opened this bot. Frozen for the
  /// bot's whole life (U2a). An opposite vote closes the bot only when the
  /// current opposite score is >= this entry score. Null for legacy/adopted
  /// entries until adopted once from the current vote.
  final int? entryVoteScore;

  /// True when this entry represents a bot adopted at startup (not opened by
  /// the engine this session).
  bool get adopted => buOrderId != null && openEventType == null;

  /// True when [event] is the very same OPEN1 swing that opened this bot.
  bool openedBy(Worm10Event event) =>
      openEventType != null &&
      event.kind == openEventType &&
      event.time == (openEventTime ?? entryTime);

  OpenEntry copyWith({
    GridDirection? direction,
    int? entryTime,
    double? entryPrice,
    double? investment,
    String? buOrderId,
    Worm10EventKind? openEventType,
    int? openEventTime,
    int? entryVoteScore,
  }) =>
      OpenEntry(
        direction: direction ?? this.direction,
        entryTime: entryTime ?? this.entryTime,
        entryPrice: entryPrice ?? this.entryPrice,
        investment: investment ?? this.investment,
        buOrderId: buOrderId ?? this.buOrderId,
        openEventType: openEventType ?? this.openEventType,
        openEventTime: openEventTime ?? this.openEventTime,
        entryVoteScore: entryVoteScore ?? this.entryVoteScore,
      );
}