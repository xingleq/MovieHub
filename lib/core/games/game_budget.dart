import '../settings/holiday_calendar.dart';

class GameLease {
  const GameLease({
    required this.id,
    required this.playMilliseconds,
    required this.restMinutes,
    required this.expiresAt,
    this.startedAt,
  });

  factory GameLease.fromJson(Map<String, Object?> json) => GameLease(
    id: json['id'] as String,
    playMilliseconds: json['playMilliseconds'] as int,
    restMinutes: json['restMinutes'] as int,
    expiresAt: DateTime.parse(json['expiresAt'] as String),
    startedAt: DateTime.tryParse(json['startedAt'] as String? ?? ''),
  );

  static const saveWindow = Duration(minutes: 1);
  final String id;
  final int playMilliseconds;
  final int restMinutes;
  final DateTime expiresAt;
  final DateTime? startedAt;

  DateTime get effectiveStartedAt =>
      startedAt ??
      expiresAt.subtract(Duration(milliseconds: playMilliseconds) + saveWindow);

  Map<String, Object?> toJson() => {
    'id': id,
    'playMilliseconds': playMilliseconds,
    'restMinutes': restMinutes,
    'expiresAt': expiresAt.toIso8601String(),
    if (startedAt case final DateTime started)
      'startedAt': started.toIso8601String(),
  };
}

class GameBudget {
  const GameBudget({
    this.day = '',
    this.usedMilliseconds = 0,
    this.completedRounds = 0,
    this.restUntil,
    this.lease,
  });

  factory GameBudget.fromJson(Map<String, Object?> json) => GameBudget(
    day: json['day'] as String? ?? '',
    usedMilliseconds: json['usedMilliseconds'] as int? ?? 0,
    completedRounds: json['completedRounds'] as int? ?? 0,
    restUntil: DateTime.tryParse(json['restUntil'] as String? ?? ''),
    lease: switch (json['lease']) {
      final Map<String, Object?> lease => GameLease.fromJson(lease),
      _ => null,
    },
  );

  final String day;
  final int usedMilliseconds;
  final int completedRounds;
  final DateTime? restUntil;
  final GameLease? lease;

  GameBudget at(DateTime now) {
    var budget = this;
    final existing = lease;
    if (existing != null && !now.isBefore(existing.expiresAt)) {
      budget = finish(existing, existing.playMilliseconds, existing.expiresAt);
    }
    return budget.lease != null || budget.day == localDateKey(now)
        ? budget
        : GameBudget(day: localDateKey(now), restUntil: budget.restUntil);
  }

  String? blockedReason(DateTime now, int dailyRounds) {
    if (lease != null) {
      return '上一轮游戏仍在处理中，请等游戏退出或本轮到点。';
    }
    if (completedRounds >= dailyRounds) {
      return '今天的游戏次数已用完。';
    }
    final until = restUntil;
    if (until != null && now.isBefore(until)) {
      final minutes = (until.difference(now).inSeconds / 60).ceil();
      return '游戏休息中，约 $minutes 分钟后可以再玩。';
    }
    return null;
  }

  GameBudget reserve(GameLease next) => GameBudget(
    day: day,
    usedMilliseconds: usedMilliseconds,
    completedRounds: completedRounds,
    restUntil: restUntil,
    lease: next,
  );

  GameBudget withoutLease() => GameBudget(
    day: day,
    usedMilliseconds: usedMilliseconds,
    completedRounds: completedRounds,
    restUntil: restUntil,
  );

  GameBudget finish(GameLease current, int elapsedMilliseconds, DateTime now) {
    if (lease?.id != current.id) {
      return this;
    }
    final completed = elapsedMilliseconds >= current.playMilliseconds;
    return GameBudget(
      day: day,
      usedMilliseconds: completed ? 0 : usedMilliseconds + elapsedMilliseconds,
      completedRounds: completedRounds + (completed ? 1 : 0),
      restUntil: completed
          ? now.add(Duration(minutes: current.restMinutes))
          : restUntil,
    );
  }

  /// Settles a persisted lease once the host confirms its game process is no
  /// longer running (e.g. forced kill or app restart).
  GameBudget settleOrphanLease(DateTime now) {
    final budget = at(now);
    final current = budget.lease;
    if (current == null) {
      return budget;
    }
    final startedAt = current.effectiveStartedAt;
    final elapsed = now.isBefore(startedAt)
        ? current.playMilliseconds
        : now
              .difference(startedAt)
              .inMilliseconds
              .clamp(0, current.playMilliseconds);
    return budget.finish(current, elapsed, now).at(now);
  }

  Map<String, Object?> toJson() => {
    'day': day,
    'usedMilliseconds': usedMilliseconds,
    'completedRounds': completedRounds,
    'restUntil': restUntil?.toIso8601String(),
    'lease': lease?.toJson(),
  };
}
