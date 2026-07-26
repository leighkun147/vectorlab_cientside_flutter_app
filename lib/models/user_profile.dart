class UserProfile {
  const UserProfile({
    this.name = '',
    this.grade = 12,
    this.xp = 0,
    this.streak = 0,
    this.accuracy = 0,
    this.sprints = 0,
    this.battlesWon = 0,
    this.gender,
    this.avatar = 'initials',
    this.phoneNumber,
    this.school,
    this.region,
    this.notificationsEnabled = false,
    this.isFirstTime = false,
    this.profileComplete = false,
    this.creditsBalance = 0,
    this.tierLevel = 'free',
    this.telegramId,
    this.telegramUsername,
  });

  final String name;
  final int grade;
  final int xp;
  final int streak;
  final int accuracy;
  final int sprints;
  final int battlesWon;
  final String? gender;
  final String avatar;
  final String? phoneNumber;
  final String? school;
  final String? region;
  final bool notificationsEnabled;
  final bool isFirstTime;
  final bool profileComplete;
  final int creditsBalance;
  final String tierLevel;
  final int? telegramId;
  final String? telegramUsername;

  UserProfile copyWith({
    String? name,
    int? grade,
    int? xp,
    int? streak,
    int? accuracy,
    int? sprints,
    int? battlesWon,
    String? gender,
    String? avatar,
    String? phoneNumber,
    String? school,
    String? region,
    bool? notificationsEnabled,
    bool? isFirstTime,
    bool? profileComplete,
    int? creditsBalance,
    String? tierLevel,
    int? telegramId,
    String? telegramUsername,
  }) {
    return UserProfile(
      name: name ?? this.name,
      grade: grade ?? this.grade,
      xp: xp ?? this.xp,
      streak: streak ?? this.streak,
      accuracy: accuracy ?? this.accuracy,
      sprints: sprints ?? this.sprints,
      battlesWon: battlesWon ?? this.battlesWon,
      gender: gender ?? this.gender,
      avatar: avatar ?? this.avatar,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      school: school ?? this.school,
      region: region ?? this.region,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      isFirstTime: isFirstTime ?? this.isFirstTime,
      profileComplete: profileComplete ?? this.profileComplete,
      creditsBalance: creditsBalance ?? this.creditsBalance,
      tierLevel: tierLevel ?? this.tierLevel,
      telegramId: telegramId ?? this.telegramId,
      telegramUsername: telegramUsername ?? this.telegramUsername,
    );
  }
}
