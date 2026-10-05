/// Ethiopian (EAT) display helpers — port of TMA `ethiopianTime.js`.
///
/// Wall clock uses Africa/Addis_Ababa (UTC+3). Ethiopian clock hour is the
/// 12-hour cycle shifted by +6 from Western EAT hour.
library;

class _PeriodLabel {
  const _PeriodLabel(this.start, this.end, this.en, this.am);
  final int start;
  final int end;
  final String en;
  final String am;
}

const _periodLabels = <_PeriodLabel>[
  _PeriodLabel(0, 5, 'dawn', 'ሌሊት'),
  _PeriodLabel(6, 11, 'morning', 'ጠዋት'),
  _PeriodLabel(12, 12, 'noon', 'ቀን'),
  _PeriodLabel(13, 17, 'afternoon', 'ከሰዓት'),
  _PeriodLabel(18, 23, 'night', 'ማታ'),
];

/// Fixed EAT offset (no DST in Ethiopia).
const eatOffset = Duration(hours: 3);

DateTime _toEat(DateTime utcOrLocal) {
  final utc = utcOrLocal.toUtc();
  return utc.add(eatOffset);
}

int _ethiopianClockHour(int eatHour) {
  final shifted = (eatHour + 6) % 12;
  return shifted == 0 ? 12 : shifted;
}

_PeriodLabel _periodFor(int hour) {
  for (final p in _periodLabels) {
    if (hour >= p.start && hour <= p.end) return p;
  }
  return _periodLabels.first;
}

/// TMA `formatToEthiopianTime` — e.g. `ጠዋት 4:30 ሰዓት`.
String formatToEthiopianTime(DateTime timestamp) {
  try {
    final eat = _toEat(timestamp);
    final hour = eat.hour;
    final minute = eat.minute.toString().padLeft(2, '0');
    final ethiopianHour = _ethiopianClockHour(hour);
    final amharic = _periodFor(hour).am;
    return '$amharic $ethiopianHour:$minute ሰዓት';
  } catch (_) {
    return 'Scheduled';
  }
}

/// TMA `formatEthiopianTime` — e.g. `4:30 morning (ጠዋት)`.
String formatEthiopianTime(DateTime timestamp, {bool includeAmharic = true}) {
  try {
    final eat = _toEat(timestamp);
    final hour = eat.hour;
    final minute = eat.minute.toString().padLeft(2, '0');
    final ethiopianHour = _ethiopianClockHour(hour);
    final period = _periodFor(hour);
    final label =
        includeAmharic ? '${period.en} (${period.am})' : period.en;
    return '$ethiopianHour:$minute $label';
  } catch (_) {
    return 'Scheduled';
  }
}

/// Relative delay option for challenge scheduling (TMA `START_DELAYS`).
class ChallengeStartDelay {
  const ChallengeStartDelay({
    required this.label,
    required this.ms,
    this.amharicHint,
  });

  final String label;
  final int ms;
  final String? amharicHint;

  Duration get duration => Duration(milliseconds: ms);
}

/// Preset delays matching TMA Community create UI.
const challengeStartDelays = <ChallengeStartDelay>[
  ChallengeStartDelay(
    label: 'Start Now (10s)',
    ms: 10 * 1000,
    amharicHint: 'አሁን',
  ),
  ChallengeStartDelay(
    label: 'In 1 minute',
    ms: 60 * 1000,
    amharicHint: 'ከ 1 ደቂቃ በኋላ',
  ),
  ChallengeStartDelay(
    label: 'In 3 minutes',
    ms: 180 * 1000,
    amharicHint: 'ከ 3 ደቂቃ በኋላ',
  ),
  ChallengeStartDelay(
    label: 'In 5 minutes',
    ms: 300 * 1000,
    amharicHint: 'ከ 5 ደቂቃ በኋላ',
  ),
  ChallengeStartDelay(
    label: 'In 15 minutes',
    ms: 15 * 60 * 1000,
    amharicHint: 'ከ 15 ደቂቃ በኋላ',
  ),
  ChallengeStartDelay(
    label: 'In 30 minutes',
    ms: 30 * 60 * 1000,
    amharicHint: 'ከ 30 ደቂቃ በኋላ',
  ),
];

/// Amharic relative hint for a custom minute delay (“ከ … ሰዓት/ደቂቃ በኋላ”).
String relativeDelayAmharic(Duration delay) {
  final totalMin = delay.inMinutes;
  if (totalMin <= 0) {
    final sec = delay.inSeconds;
    if (sec <= 10) return 'አሁን';
    return 'ከ $sec ሰከንድ በኋላ';
  }
  if (totalMin < 60) return 'ከ $totalMin ደቂቃ በኋላ';
  final h = totalMin ~/ 60;
  final m = totalMin % 60;
  if (m == 0) return 'ከ $h ሰዓት በኋላ';
  return 'ከ $h ሰዓት $m ደቂቃ በኋላ';
}

/// Convert an EAT wall-clock (hour/minute today) to a UTC [DateTime].
/// If that moment already passed in EAT, use tomorrow.
DateTime eatWallClockToUtc({
  required int hour,
  required int minute,
  DateTime? now,
}) {
  final n = (now ?? DateTime.now()).toUtc();
  final eatNow = n.add(eatOffset);
  var candidateEat = DateTime(
    eatNow.year,
    eatNow.month,
    eatNow.day,
    hour.clamp(0, 23),
    minute.clamp(0, 59),
  );
  if (!candidateEat.isAfter(eatNow)) {
    candidateEat = candidateEat.add(const Duration(days: 1));
  }
  return candidateEat.subtract(eatOffset);
}

/// Resolve challenge start from either a relative delay or an EAT wall clock.
DateTime resolveChallengeStartTime({
  required bool useExactEat,
  Duration? delay,
  int? eatHour,
  int? eatMinute,
  DateTime? now,
}) {
  final n = now ?? DateTime.now();
  if (useExactEat && eatHour != null && eatMinute != null) {
    return eatWallClockToUtc(hour: eatHour, minute: eatMinute, now: n);
  }
  return n.add(delay ?? const Duration(seconds: 10));
}

const _ethMonthsEn = <String>[
  'Meskerem',
  'Tikimt',
  'Hidar',
  'Tahsas',
  'Tir',
  'Yekatit',
  'Megabit',
  'Miazia',
  'Ginbot',
  'Sene',
  'Hamle',
  'Nehase',
  'Pagumen',
];

const _ethMonthsAm = <String>[
  'መስከረም',
  'ጥቅምት',
  'ኅዳር',
  'ታኅሣሥ',
  'ጥር',
  'የካቲት',
  'መጋቢት',
  'ሚያዝያ',
  'ግንቦት',
  'ሰኔ',
  'ሐምሌ',
  'ነሐሴ',
  'ጳጉሜን',
];

int _gregorianToJdn(int year, int month, int day) {
  final a = ((14 - month) / 12).floor();
  final y = year + 4800 - a;
  final m = month + 12 * a - 3;
  return day +
      ((153 * m + 2) / 5).floor() +
      365 * y +
      (y / 4).floor() -
      (y / 100).floor() +
      (y / 400).floor() -
      32045;
}

({int year, int month, int day}) gregorianToEthiopian(
  int year,
  int month,
  int day,
) {
  final jdn = _gregorianToJdn(year, month, day);
  final r = (jdn - 1723856) % 1461;
  final n = (r % 365) + 365 * (r / 1460).floor();
  final ey = 4 * ((jdn - 1723856) / 1461).floor() +
      (r / 365).floor() -
      (r / 1460).floor();
  final em = (n / 30).floor() + 1;
  final ed = (n % 30) + 1;
  return (year: ey, month: em, day: ed);
}

/// Full Ethiopian calendar date + clock — TMA `formatEthiopianDateTime`.
///
/// Amharic: `23 ነሐሴ 2018 ዓ.ም. · ጠዋት 4:38 ሰዓት`
/// English: `23 Nehase 2018 E.C. · morning 4:38`
String formatEthiopianDateTime(
  DateTime timestamp, {
  String locale = 'am',
}) {
  try {
    final eat = _toEat(timestamp);
    final eth = gregorianToEthiopian(eat.year, eat.month, eat.day);
    final ethHour = _ethiopianClockHour(eat.hour);
    final minute = eat.minute.toString().padLeft(2, '0');
    final period = _periodFor(eat.hour);
    if (locale == 'en') {
      final month = eth.month >= 1 && eth.month <= _ethMonthsEn.length
          ? _ethMonthsEn[eth.month - 1]
          : 'Month ${eth.month}';
      return '${eth.day} $month ${eth.year} E.C. · ${period.en} $ethHour:$minute';
    }
    final month = eth.month >= 1 && eth.month <= _ethMonthsAm.length
        ? _ethMonthsAm[eth.month - 1]
        : 'ወር ${eth.month}';
    return '${eth.day} $month ${eth.year} ዓ.ም. · ${period.am} $ethHour:$minute ሰዓት';
  } catch (_) {
    return 'Scheduled';
  }
}

/// Monthly credit refill copy — always include the calendar date.
String formatMonthlyResetLabel(DateTime timestamp) {
  try {
    return formatEthiopianDateTime(timestamp, locale: 'am');
  } catch (_) {
    return 'next month';
  }
}
