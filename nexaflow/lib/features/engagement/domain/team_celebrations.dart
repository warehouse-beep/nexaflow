class BirthdayPerson {
  const BirthdayPerson({
    required this.userId,
    required this.fullName,
    required this.birthMonth,
    required this.birthDay,
    required this.daysUntil,
    required this.isToday,
  });

  final String userId;
  final String fullName;
  final int birthMonth;
  final int birthDay;
  final int daysUntil;
  final bool isToday;

  factory BirthdayPerson.fromJson(Map<String, dynamic> json) {
    return BirthdayPerson(
      userId: json['user_id']?.toString() ?? '',
      fullName: json['full_name']?.toString() ?? 'زميلنا',
      birthMonth: (json['birth_month'] as num?)?.toInt() ?? 1,
      birthDay: (json['birth_day'] as num?)?.toInt() ?? 1,
      daysUntil: (json['days_until'] as num?)?.toInt() ?? 0,
      isToday: json['is_today'] as bool? ?? false,
    );
  }
}

class LeaderboardEntry {
  const LeaderboardEntry({
    required this.userId,
    required this.fullName,
    required this.logsCount,
    required this.withImageCount,
    required this.activeDays,
    required this.points,
  });

  final String userId;
  final String fullName;
  final int logsCount;
  final int withImageCount;
  final int activeDays;
  final int points;

  factory LeaderboardEntry.fromJson(Map<String, dynamic> json) {
    return LeaderboardEntry(
      userId: json['user_id']?.toString() ?? '',
      fullName: json['full_name']?.toString() ?? 'موظف',
      logsCount: (json['logs_count'] as num?)?.toInt() ?? 0,
      withImageCount: (json['with_image_count'] as num?)?.toInt() ?? 0,
      activeDays: (json['active_days'] as num?)?.toInt() ?? 0,
      points: (json['points'] as num?)?.toInt() ?? 0,
    );
  }
}

class TeamCelebrations {
  const TeamCelebrations({
    this.birthdays = const [],
    this.leaderboard = const [],
  });

  final List<BirthdayPerson> birthdays;
  final List<LeaderboardEntry> leaderboard;

  static const TeamCelebrations empty = TeamCelebrations();

  List<BirthdayPerson> get todayBirthdays =>
      birthdays.where((b) => b.isToday).toList(growable: false);

  factory TeamCelebrations.fromJson(Map<String, dynamic> json) {
    final rawBdays = json['birthdays'];
    final rawBoard = json['leaderboard'];

    return TeamCelebrations(
      birthdays: rawBdays is List
          ? rawBdays
              .whereType<Map>()
              .map(
                (e) => BirthdayPerson.fromJson(Map<String, dynamic>.from(e)),
              )
              .toList(growable: false)
          : const [],
      leaderboard: rawBoard is List
          ? rawBoard
              .whereType<Map>()
              .map(
                (e) => LeaderboardEntry.fromJson(Map<String, dynamic>.from(e)),
              )
              .toList(growable: false)
          : const [],
    );
  }
}
