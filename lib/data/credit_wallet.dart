/// Phone credit reserve + pending profile — TMA `creditDelta.js` / `useAppStore` credit fields.
///
/// D1 holds the unreserved monthly pool. This object spends a bulk grant first,
/// then `reservedCreditsRemaining`. Profile sync runs when pending spend reaches
/// 20, or when the next action needs a new chunk (`reserveReload`).
library;

const int creditReserveChunk = 20;
const int creditSyncThreshold = creditReserveChunk;

/// Telegram channel-membership receipt TTL. Matches TMA `channelMemberCloud.js`
/// (currently 1 minute while that client is in the short test window).
const int channelMemberTtlMs = 60 * 1000;

class CreditSyncDecision {
  const CreditSyncDecision({
    required this.shouldSync,
    required this.shouldPeel,
    required this.hasThresholdSpend,
    required this.needPeel,
    required this.depletedBlock,
  });

  final bool shouldSync;
  final bool shouldPeel;
  final bool hasThresholdSpend;
  final bool needPeel;
  final bool depletedBlock;
}

class CreditReserveResult {
  const CreditReserveResult({
    required this.ok,
    this.cost = 0,
    this.error,
    this.depleted = false,
  });

  final bool ok;
  final int cost;
  final String? error;
  final bool depleted;
}

class CreditWallet {
  int pendingCreditsSpent = 0;
  int availableGrantAmount = 0;
  String? availableGrantExpiresAt;
  int availableGrantTotal = 0;
  String? grantCampaignKey;
  int pendingGrantSpent = 0;
  int reservedCreditsRemaining = 0;
  bool creditReserveDepleted = false;
  String? creditReserveDepletedUntil;
  String? creditReserveMonthKey;
  bool pendingProfileDirty = false;
  int profileSyncEpoch = 0;
  Map<String, dynamic> pendingProfileDelta = emptyPendingDelta();
  Map<String, dynamic> pendingProfileFields = {};
  List<dynamic> academicProgress = [];
  dynamic studyPlanProgress;
  int channelMemberUntil = 0;

  int localSpendableRemaining() {
    final grant = availableGrantAmount < 0 ? 0 : availableGrantAmount;
    final reserved =
        reservedCreditsRemaining < 0 ? 0 : reservedCreditsRemaining;
    return grant + reserved;
  }

  bool depletedUntilPassed(String? until, [DateTime? now]) {
    if (until == null || until.isEmpty) return false;
    final ms = DateTime.tryParse(until)?.millisecondsSinceEpoch;
    if (ms == null) return false;
    final clock = now ?? DateTime.now();
    return clock.millisecondsSinceEpoch >= ms;
  }

  /// Blocks a peel only when the D1 pool is empty and the depleted flag is live.
  bool shouldBlockReserveReload(int dbCreditsBalance, [DateTime? now]) {
    if (dbCreditsBalance > 0) return false;
    if (!creditReserveDepleted) return false;
    if (depletedUntilPassed(creditReserveDepletedUntil, now)) return false;
    return true;
  }

  CreditSyncDecision resolveProfileSyncDecision({
    required int dbCreditsBalance,
    bool force = false,
    bool reserveReload = false,
    DateTime? now,
  }) {
    final hasThresholdSpend = pendingCreditsSpent >= creditSyncThreshold;
    final localRemaining = localSpendableRemaining();
    final depletedBlock = shouldBlockReserveReload(dbCreditsBalance, now);
    final needPeel = localRemaining <= 0 && !depletedBlock;
    final shouldPeel = reserveReload || (hasThresholdSpend && needPeel);
    final shouldSync = force || reserveReload || hasThresholdSpend;
    return CreditSyncDecision(
      shouldSync: shouldSync,
      shouldPeel: shouldPeel,
      hasThresholdSpend: hasThresholdSpend,
      needPeel: needPeel,
      depletedBlock: depletedBlock,
    );
  }

  void applyLocalCreditReservation(int cost) {
    var left = cost < 0 ? 0 : cost;
    final grantUsed = left < availableGrantAmount ? left : availableGrantAmount;
    availableGrantAmount -= grantUsed;
    if (availableGrantAmount < 0) availableGrantAmount = 0;
    pendingGrantSpent += grantUsed;
    left -= grantUsed;
    reservedCreditsRemaining -= left;
    if (reservedCreditsRemaining < 0) reservedCreditsRemaining = 0;
    pendingCreditsSpent += cost < 0 ? 0 : cost;
    pendingProfileDirty = true;
    profileSyncEpoch += 1;
  }

  void releaseLocalCreditReservation(int cost) {
    var left = cost < 0 ? 0 : cost;
    final grantRestore = left < pendingGrantSpent ? left : pendingGrantSpent;
    availableGrantAmount += grantRestore;
    pendingGrantSpent -= grantRestore;
    if (pendingGrantSpent < 0) pendingGrantSpent = 0;
    left -= grantRestore;
    reservedCreditsRemaining += left;
    pendingCreditsSpent -= cost < 0 ? 0 : cost;
    if (pendingCreditsSpent < 0) pendingCreditsSpent = 0;
    profileSyncEpoch += 1;
  }

  void applyReserveReload(int chunk, {Map<String, dynamic>? meta}) {
    final added = chunk < 0 ? 0 : chunk;
    final monthReset = meta?['month_reset'] == true;
    if (monthReset && added <= 0) {
      final key = meta?['budget_month_key']?.toString();
      if (key != null && key.isNotEmpty) creditReserveMonthKey = key;
      return;
    }
    final nextReserved = monthReset
        ? added
        : reservedCreditsRemaining + added;
    final resetAt = meta?['reset_at']?.toString() ?? creditReserveDepletedUntil;
    final exhausted = meta?['exhausted'] == true && nextReserved <= 0;
    reservedCreditsRemaining = nextReserved;
    if (monthReset) {
      creditReserveDepleted = false;
    } else if (added > 0) {
      creditReserveDepleted = false;
    } else {
      creditReserveDepleted = exhausted;
    }
    if (exhausted || added > 0 || monthReset) {
      creditReserveDepletedUntil = resetAt ?? creditReserveDepletedUntil;
    }
    final monthKey = meta?['budget_month_key']?.toString();
    if (monthKey != null && monthKey.isNotEmpty) {
      creditReserveMonthKey = monthKey;
    }
  }

  void markCreditReserveDepleted(String? resetAt) {
    creditReserveDepleted = true;
    creditReserveDepletedUntil =
        (resetAt != null && resetAt.isNotEmpty)
            ? resetAt
            : creditReserveDepletedUntil;
  }

  /// Same-month boot must not invent a free local refill. `reserved_chunk` is 0.
  void applyCreditReserveFromBoot(
    Map<String, dynamic>? credits, [
    DateTime? now,
  ]) {
    if (credits == null) return;
    final resetAt = credits['reset_at']?.toString();
    final monthKey = credits['budget_month_key']?.toString();
    final rawChunk = _asInt(credits['reserved_chunk']);
    final monthReset = credits['month_reset'] == true;
    final untilPassed = depletedUntilPassed(creditReserveDepletedUntil, now);
    final monthChanged = monthKey != null &&
        monthKey.isNotEmpty &&
        creditReserveMonthKey != null &&
        creditReserveMonthKey != monthKey;
    final dbBalance = _asInt(
      credits['credits_balance'] ?? credits['tier_credits'],
    );

    final acceptServerChunk = monthReset || monthChanged || untilPassed;
    final targetReserved = acceptServerChunk
        ? rawChunk
        : (reservedCreditsRemaining < 0 ? 0 : reservedCreditsRemaining);

    if (dbBalance > 0 && creditReserveDepleted) {
      creditReserveDepleted = false;
      creditReserveDepletedUntil = resetAt ?? creditReserveDepletedUntil;
      creditReserveMonthKey = monthKey ?? creditReserveMonthKey;
      reservedCreditsRemaining = targetReserved;
      return;
    }

    if (acceptServerChunk) {
      reservedCreditsRemaining = targetReserved;
      creditReserveDepleted = false;
      creditReserveDepletedUntil = resetAt;
      creditReserveMonthKey = monthKey;
      return;
    }

    reservedCreditsRemaining = targetReserved;
    creditReserveMonthKey = monthKey ?? creditReserveMonthKey;
    if (creditReserveDepleted) {
      creditReserveDepletedUntil = creditReserveDepletedUntil ?? resetAt;
    }
  }

  void applyBulkGrantFromBoot(Map<String, dynamic>? grant) {
    if (grant == null) return;
    final amount = _asInt(grant['amount'] ?? grant['grant_amount']);
    final expiresAt =
        (grant['expires_at'] ?? grant['expiresAt'])?.toString();
    final campaignKey =
        (grant['campaign_key'] ?? grant['campaignKey'])?.toString();
    final sameCampaign = grantCampaignKey != null &&
        campaignKey != null &&
        grantCampaignKey == campaignKey;
    if (sameCampaign) {
      availableGrantExpiresAt = expiresAt;
      if (amount > availableGrantTotal) availableGrantTotal = amount;
      return;
    }
    if (amount <= 0 && (campaignKey == null || campaignKey.isEmpty)) return;
    availableGrantAmount = amount < 0 ? 0 : amount;
    availableGrantExpiresAt = expiresAt;
    availableGrantTotal = amount < 0 ? 0 : amount;
    grantCampaignKey = campaignKey;
    pendingGrantSpent = 0;
  }

  bool expireAvailableGrantIfNeeded([DateTime? now]) {
    final raw = availableGrantExpiresAt;
    if (raw == null || raw.isEmpty) return false;
    final end = DateTime.tryParse(raw)?.millisecondsSinceEpoch;
    if (end == null) return false;
    final clock = now ?? DateTime.now();
    if (end > clock.millisecondsSinceEpoch) return false;
    availableGrantAmount = 0;
    availableGrantExpiresAt = null;
    availableGrantTotal = 0;
    grantCampaignKey = null;
    pendingGrantSpent = 0;
    return true;
  }

  /// Identity columns ride the next profile sync. No `/api/user/update`.
  void queueProfileFields(Map<String, dynamic> fields) {
    if (fields.isEmpty) return;
    pendingProfileFields = {...pendingProfileFields, ...fields};
    pendingProfileDirty = true;
    profileSyncEpoch += 1;
  }

  /// Study / exam outcome stays on the phone until profile sync.
  void applySessionDelta({
    required int xpEarned,
    int sprintsDelta = 0,
    int correctCount = 0,
    int wrongCount = 0,
    String? sessionType,
    String? timestamp,
  }) {
    final earned = xpEarned < 0 ? 0 : xpEarned;
    final sprints = sprintsDelta < 0 ? 0 : sprintsDelta;
    final correct = correctCount < 0 ? 0 : correctCount;
    final wrong = wrongCount < 0 ? 0 : wrongCount;
    final d = {...pendingProfileDelta};
    d['xpDelta'] = _asInt(d['xpDelta']) + earned;
    d['sprintsDelta'] = _asInt(d['sprintsDelta']) + sprints;
    final ts = (timestamp == null || timestamp.isEmpty)
        ? DateTime.now().toUtc().toIso8601String()
        : timestamp;
    final hist = d['consecutiveHistory'] is List
        ? List<dynamic>.from(d['consecutiveHistory'] as List)
        : <dynamic>[];
    for (var i = 0; i < correct; i++) {
      hist.insert(0, '1,$ts');
    }
    for (var i = 0; i < wrong; i++) {
      hist.insert(0, '0,$ts');
    }
    d['consecutiveHistory'] = hist.length > 50 ? hist.sublist(0, 50) : hist;
    if (sessionType != null && sessionType.isNotEmpty) {
      d['lastSessionType'] = sessionType;
    }
    pendingProfileDelta = d;
    pendingProfileDirty = true;
    profileSyncEpoch += 1;
  }

  void clearPendingSyncState() {
    pendingCreditsSpent = 0;
    pendingGrantSpent = 0;
    pendingProfileDirty = false;
    pendingProfileDelta = emptyPendingDelta();
    pendingProfileFields = {};
    profileSyncEpoch += 1;
  }

  /// Keep mutations that happened after the payload was built.
  void acknowledgeSyncedPayload(Map<String, dynamic> sentPayload) {
    final sent = sentPayload['deltas'] is Map
        ? Map<String, dynamic>.from(sentPayload['deltas'] as Map)
        : (sentPayload['profile'] is Map
            ? Map<String, dynamic>.from(sentPayload['profile'] as Map)
            : sentPayload);
    final d = pendingProfileDelta;
    int sub(String key) {
      final left = _asInt(d[key]) - _asInt(sent[key]);
      return left < 0 ? 0 : left;
    }

    List<dynamic> subtractList(String key) {
      final pending = d[key] is List ? List<dynamic>.from(d[key] as List) : <dynamic>[];
      final sentList = sent[key] is List ? sent[key] as List : const [];
      final sentSet = sentList.map((e) => '$e').toSet();
      return pending.where((row) => !sentSet.contains('$row')).toList();
    }

    pendingProfileDelta = {
      ...d,
      'xpDelta': sub('xpDelta'),
      'sprintsDelta': sub('sprintsDelta'),
      'battlesWonDelta': sub('battlesWonDelta'),
      'pastChallenges': subtractList('pastChallenges'),
      'pastH2h': subtractList('pastH2h'),
      'pastOlympiads': subtractList('pastOlympiads'),
      'consecutiveHistory': subtractList('consecutiveHistory'),
      'consecutiveMathHistory': subtractList('consecutiveMathHistory'),
      'consecutivePhysicsHistory': subtractList('consecutivePhysicsHistory'),
      'consecutiveBiologyHistory': subtractList('consecutiveBiologyHistory'),
      'academicProgress': subtractList('academicProgress'),
    };
    final synced = _asInt(
      sentPayload['pendingCreditsSpent'] ?? sent['pendingCreditsSpent'],
    );
    pendingCreditsSpent -= synced;
    if (pendingCreditsSpent < 0) pendingCreditsSpent = 0;
    pendingGrantSpent = 0;
    final next = pendingProfileDelta;
    final stillDirty = _asInt(next['xpDelta']) > 0 ||
        _asInt(next['sprintsDelta']) > 0 ||
        _asInt(next['battlesWonDelta']) > 0 ||
        _listLen(next['pastChallenges']) > 0 ||
        _listLen(next['pastH2h']) > 0 ||
        _listLen(next['pastOlympiads']) > 0 ||
        _listLen(next['academicProgress']) > 0 ||
        _listLen(next['consecutiveHistory']) > 0 ||
        _listLen(next['consecutiveMathHistory']) > 0 ||
        _listLen(next['consecutivePhysicsHistory']) > 0 ||
        _listLen(next['consecutiveBiologyHistory']) > 0 ||
        pendingProfileFields.isNotEmpty;
    pendingProfileDirty = stillDirty;
    profileSyncEpoch += 1;
  }

  Map<String, dynamic> buildSyncPayload({required bool reserveReload}) {
    final d = pendingProfileDelta;
    final deltas = <String, dynamic>{
      'xpDelta': _asInt(d['xpDelta']),
      'sprintsDelta': _asInt(d['sprintsDelta']),
      'battlesWonDelta': _asInt(d['battlesWonDelta']),
      'pastChallenges': d['pastChallenges'] ?? const [],
      'pastH2h': d['pastH2h'] ?? const [],
      'pastOlympiads': d['pastOlympiads'] ?? const [],
      'academicProgress': academicProgress,
      'studyPlanProgress': studyPlanProgress,
      'consecutiveHistory': d['consecutiveHistory'] ?? const [],
      'consecutiveMathHistory': d['consecutiveMathHistory'] ?? const [],
      'consecutivePhysicsHistory': d['consecutivePhysicsHistory'] ?? const [],
      'consecutiveBiologyHistory': d['consecutiveBiologyHistory'] ?? const [],
      'daily_challenges_count': _asInt(d['daily_challenges_count']),
      'daily_h2h_count': _asInt(d['daily_h2h_count']),
      'daily_activity_date': d['daily_activity_date'],
      'lastSessionType': d['lastSessionType'],
      'lastChallengeId': d['lastChallengeId'],
    };
    return {
      'reserveReload': reserveReload,
      'pendingCreditsSpent': pendingCreditsSpent,
      'creditsSpent': reserveReload ? creditReserveChunk : 0,
      'xpDelta': deltas['xpDelta'],
      'sprintsDelta': deltas['sprintsDelta'],
      'battlesWonDelta': deltas['battlesWonDelta'],
      'deltas': deltas,
      'profile': Map<String, dynamic>.from(deltas),
      'profileFields': pendingProfileFields,
      'sessionAchievementHint': {
        'session_max_consecutive': _asInt(d['session_max_consecutive']),
        'session_max_consecutive_math': _asInt(d['session_max_consecutive_math']),
        'session_max_consecutive_physics':
            _asInt(d['session_max_consecutive_physics']),
        'session_max_consecutive_biology':
            _asInt(d['session_max_consecutive_biology']),
        'subject': d['lastSessionSubject'],
        'isExamBundle': d['isExamBundle'] == true,
        'scorePercent': d['examScorePercent'],
        'allSubchaptersCompletedToday': d['allSubchaptersCompletedToday'] == true,
      },
    };
  }

  /// UI credits: monthly remaining = D1 unreserved pool + local reserved chunk.
  Map<String, dynamic> creditsForDisplay(Map<String, dynamic>? credits) {
    final src = credits ?? const <String, dynamic>{};
    final tier = (src['tier_level'] ?? 'free').toString();
    final isPro = tier == 'pro';
    final grantWallet = availableGrantAmount < 0 ? 0 : availableGrantAmount;
    final grantTotal = availableGrantTotal > grantWallet
        ? availableGrantTotal
        : grantWallet;
    final reserved =
        reservedCreditsRemaining < 0 ? 0 : reservedCreditsRemaining;
    final dbUnreserved = _asInt(
      src['credits_balance'] ?? src['tier_credits'] ?? src['balance'],
    );
    final monthlyDisplay = dbUnreserved + reserved;
    final allowance = _asInt(src['allowance']);
    final scale = allowance > 0 ? allowance : 1;
    return {
      ...src,
      'tier_level': isPro ? 'pro' : 'free',
      'tier_label': isPro ? 'Pro' : (src['tier_label'] ?? 'Free'),
      'grant_wallet': grantWallet,
      'grant_total': grantTotal,
      'grant_expires_at': availableGrantExpiresAt,
      'remaining_baseline': dbUnreserved,
      'reserved_credits': reserved,
      'pending_spend': 0,
      'remaining': grantWallet + monthlyDisplay,
      'monthly_remaining': monthlyDisplay,
      'allowance': allowance,
      'remaining_percent':
          ((monthlyDisplay / scale) * 100).round().clamp(0, 100),
    };
  }

  bool channelReceiptValid([DateTime? now]) {
    final until = channelMemberUntil;
    if (until <= 0) return false;
    final clock = (now ?? DateTime.now()).millisecondsSinceEpoch;
    if (until <= clock) return false;
    if (until - clock > channelMemberTtlMs) return false;
    return true;
  }

  void writeChannelReceipt([DateTime? now]) {
    final clock = (now ?? DateTime.now()).millisecondsSinceEpoch;
    channelMemberUntil = clock + channelMemberTtlMs;
  }

  void clearChannelReceipt() {
    channelMemberUntil = 0;
  }

  Map<String, dynamic> toJson() => {
        'v': 1,
        'pendingCreditsSpent': pendingCreditsSpent,
        'availableGrantAmount': availableGrantAmount,
        'availableGrantExpiresAt': availableGrantExpiresAt,
        'availableGrantTotal': availableGrantTotal,
        'grantCampaignKey': grantCampaignKey,
        'pendingGrantSpent': pendingGrantSpent,
        'reservedCreditsRemaining': reservedCreditsRemaining,
        'creditReserveDepleted': creditReserveDepleted,
        'creditReserveDepletedUntil': creditReserveDepletedUntil,
        'creditReserveMonthKey': creditReserveMonthKey,
        'pendingProfileDirty': pendingProfileDirty,
        'profileSyncEpoch': profileSyncEpoch,
        'pendingProfileDelta': pendingProfileDelta,
        'pendingProfileFields': pendingProfileFields,
        'academicProgress': academicProgress,
        'studyPlanProgress': studyPlanProgress,
        'channelMemberUntil': channelMemberUntil,
      };

  void loadFromJson(Map<String, dynamic>? json) {
    if (json == null) return;
    pendingCreditsSpent = _asInt(json['pendingCreditsSpent']);
    availableGrantAmount = _asInt(json['availableGrantAmount']);
    availableGrantExpiresAt = json['availableGrantExpiresAt']?.toString();
    availableGrantTotal = _asInt(json['availableGrantTotal']);
    grantCampaignKey = json['grantCampaignKey']?.toString();
    pendingGrantSpent = _asInt(json['pendingGrantSpent']);
    reservedCreditsRemaining = _asInt(json['reservedCreditsRemaining']);
    creditReserveDepleted = json['creditReserveDepleted'] == true;
    creditReserveDepletedUntil = json['creditReserveDepletedUntil']?.toString();
    creditReserveMonthKey = json['creditReserveMonthKey']?.toString();
    pendingProfileDirty = json['pendingProfileDirty'] == true;
    profileSyncEpoch = _asInt(json['profileSyncEpoch']);
    final delta = json['pendingProfileDelta'];
    pendingProfileDelta = delta is Map
        ? {...emptyPendingDelta(), ...Map<String, dynamic>.from(delta)}
        : emptyPendingDelta();
    final fields = json['pendingProfileFields'];
    pendingProfileFields =
        fields is Map ? Map<String, dynamic>.from(fields) : {};
    academicProgress = json['academicProgress'] is List
        ? List<dynamic>.from(json['academicProgress'] as List)
        : [];
    studyPlanProgress = json['studyPlanProgress'];
    channelMemberUntil = _asInt(json['channelMemberUntil']);
  }

  void resetMemory() {
    pendingCreditsSpent = 0;
    availableGrantAmount = 0;
    availableGrantExpiresAt = null;
    availableGrantTotal = 0;
    grantCampaignKey = null;
    pendingGrantSpent = 0;
    reservedCreditsRemaining = 0;
    creditReserveDepleted = false;
    creditReserveDepletedUntil = null;
    creditReserveMonthKey = null;
    pendingProfileDirty = false;
    profileSyncEpoch = 0;
    pendingProfileDelta = emptyPendingDelta();
    pendingProfileFields = {};
    academicProgress = [];
    studyPlanProgress = null;
    channelMemberUntil = 0;
  }
}

Map<String, dynamic> emptyPendingDelta() => {
      'xpDelta': 0,
      'sprintsDelta': 0,
      'battlesWonDelta': 0,
      'pastChallenges': <dynamic>[],
      'pastH2h': <dynamic>[],
      'pastOlympiads': <dynamic>[],
      'academicProgress': <dynamic>[],
      'consecutiveHistory': <dynamic>[],
      'consecutiveMathHistory': <dynamic>[],
      'consecutivePhysicsHistory': <dynamic>[],
      'consecutiveBiologyHistory': <dynamic>[],
      'daily_challenges_count': 0,
      'daily_h2h_count': 0,
      'daily_activity_date': null,
      'lastSessionType': null,
      'lastChallengeId': null,
    };

int _asInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.floor();
  return int.tryParse('$value') ?? 0;
}

int _listLen(dynamic value) => value is List ? value.length : 0;
