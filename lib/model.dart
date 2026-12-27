import 'dart:convert';

typedef Json = Map<String, dynamic>;

final firstDay = DateTime(2026);
DateTime dayOf(DateTime d, [int offset = 0]) =>
    DateTime(d.year, d.month, d.day + offset);
const weighInHour = 4;
DateTime weightDay(DateTime local) {
  // Use calendar arithmetic so daylight saving changes don't shift the cutoff.
  final date = dayOf(local, local.hour < weighInHour ? -1 : 0);
  return date.isBefore(firstDay) ? firstDay : date;
}

DateTime monthOf(DateTime d, [int offset = 0]) =>
    DateTime(d.year, d.month + offset);
String keyOf(DateTime d) => d.toIso8601String().substring(0, 10);
String shortDate(DateTime d) => '${d.month}月${d.day}日';
String longDate(DateTime d) => '${d.year}年${shortDate(d)}';
String weekday(DateTime d) => '周${'一二三四五六日'[d.weekday - 1]}';
String decimal(num n) =>
    n.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
int dayNumber(DateTime d) =>
    DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/
    Duration.millisecondsPerDay;

double? measure(String input, {double max = 600, bool allowZero = false}) {
  final text = input.trim();
  if (!RegExp(r'^\d{1,4}(\.\d{1,2})?$').hasMatch(text)) return null;
  final n = double.parse(text);
  return (n > 0 || allowZero) && n <= max ? n : null;
}

void check(bool condition) {
  if (!condition) throw const FormatException('记录格式有误');
}

String _label(String value, int max, {bool optional = false}) {
  check((optional || value.trim().isNotEmpty) && value.length <= max);
  return value;
}

double _number(num value, {double max = 600, bool allowZero = false}) {
  check(
    value.isFinite &&
        measure(decimal(value), max: max, allowZero: allowZero) == value,
  );
  return value.toDouble();
}

class Profile {
  const Profile({
    this.name = '',
    this.height,
    this.adult = false,
    this.cycle = 3,
  });
  final String name;
  final double? height;
  final bool adult;
  final int cycle;
  String get schedule => cycle == 3 ? '练三休一' : '练五休一';
  double? bmi(double? kg) =>
      kg == null || height == null ? null : kg * 10000 / (height! * height!);
  String? category(double? bmi) {
    if (!adult || bmi == null) return null;
    if (bmi < 18.5) return '体重偏低';
    if (bmi < 25) return '健康范围';
    if (bmi < 30) return '超重';
    return '肥胖';
  }

  Json toJson() => {
    'name': name,
    'height': height,
    'adult': adult,
    'cycle': cycle,
  };
  factory Profile.read(Json j) {
    check(j['cycle'] == 3 || j['cycle'] == 5);
    return Profile(
      name: _label(j['name'], 48, optional: true),
      height: j['height'] == null ? null : _number(j['height'], max: 300),
      adult: j['adult'],
      cycle: j['cycle'],
    );
  }
}

class Move {
  const Move(this.name, this.kg, this.reps, this.sets);
  final String name;
  final double kg;
  final int reps, sets;
  String get load => kg == 0 ? '自重' : '${decimal(kg)} kg';
  String get details => '$load   ·   $reps 次 × $sets 组';
  Json toJson() => {'name': name, 'kg': kg, 'reps': reps, 'sets': sets};
  factory Move.read(Json j) {
    final int reps = j['reps'], sets = j['sets'];
    check(reps >= 1 && reps <= 999 && sets >= 1 && sets <= 99);
    return Move(
      _label(j['name'], 128),
      _number(j['kg'], max: 2000, allowZero: true),
      reps,
      sets,
    );
  }
}

class Routine {
  Routine(this.title, Iterable<Move> entries)
    : moves = List.unmodifiable(entries);
  final String title;
  final List<Move> moves;
  int get sets => moves.fold(0, (sum, e) => sum + e.sets);
  Json toJson() => {'title': title, 'moves': moves};
  factory Routine.read(Json j) {
    final entries = j['moves'] as List;
    check(entries.isNotEmpty && entries.length <= 100);
    return Routine(_label(j['title'], 128), entries.map((m) => Move.read(m)));
  }
}

class Session {
  const Session({this.routine, this.note = ''});
  final Routine? routine;
  final String note;
  Json toJson() => {'routine': routine, 'note': note};
  factory Session.read(Json j) => Session(
    routine: j['routine'] == null ? null : Routine.read(j['routine']),
    note: _label(j['note'], 1600, optional: true),
  );
}

String exerciseKey(String name) => name.trim().toLowerCase();

// Legacy plans stored their own names. Keep every move and its original
// spelling in the plan, while creating a single selectable name per exercise.
List<String> planExercises(Iterable<Routine> plans) {
  final names = <String, String>{};
  for (final plan in plans) {
    for (final move in plan.moves) {
      names.putIfAbsent(exerciseKey(move.name), () => move.name.trim());
    }
  }
  return names.values.toList();
}

class LogData {
  LogData({
    this.profile = const Profile(),
    Map<String, Session> days = const {},
    Map<String, Routine> plans = const {},
    Map<String, double> weights = const {},
    Iterable<String> exercises = const [],
    Iterable<double> presets = const [],
  }) : days = Map.unmodifiable(days),
       plans = Map.unmodifiable(plans),
       exercises = List.unmodifiable(exercises.toList()..sort()),
       presets = List.unmodifiable(presets.toList()..sort()),
       weights = Map.unmodifiable(weights);
  final Profile profile;
  final Map<String, Session> days;
  final Map<String, Routine> plans;
  final Map<String, double> weights;
  final List<String> exercises;
  final List<double> presets;

  bool hasExercise(String name) =>
      exercises.any((e) => exerciseKey(e) == exerciseKey(name));
  Iterable<Routine> plansUsing(String name) => plans.values.where(
    (plan) => plan.moves.any((m) => exerciseKey(m.name) == exerciseKey(name)),
  );
  List<String> get weighDates =>
      weights.keys.toList()..sort((a, b) => b.compareTo(a));
  int count(DateTime month, {bool year = false}) {
    final prefix = keyOf(month).substring(0, year ? 4 : 7);
    return days.keys.where((k) => k.startsWith(prefix)).length;
  }

  int previousStreak(DateTime day) {
    var n = 0;
    while (days.containsKey(keyOf(dayOf(day, -1 - n)))) {
      n++;
    }
    return n;
  }

  bool rest(DateTime day) => previousStreak(day) >= profile.cycle;
  int streak(DateTime day) =>
      previousStreak(day) + (days.containsKey(keyOf(day)) ? 1 : 0);

  String export() => jsonEncode({
    'app': 'qiangqiang',
    'version': 2,
    'exercises': exercises,
    'presets': presets,
    'profile': profile,
    'days': days,
    'plans': plans,
    'weights': weights,
  });
  factory LogData.restore(String raw, DateTime today) {
    try {
      final Json root = jsonDecode(raw);
      check(
        root['app'] == 'qiangqiang' &&
            (root['version'] == 1 || root['version'] == 2),
      );
      return LogData.read(root, until: today, legacy: root['version'] == 1);
    } catch (_) {
      throw const FormatException('备份格式、日期或版本不正确');
    }
  }
  factory LogData.read(Json root, {DateTime? until, bool legacy = false}) {
    String dateKey(String key) {
      final d = DateTime.parse(key);
      check(
        keyOf(d) == key &&
            !d.isBefore(firstDay) &&
            (until == null || !d.isAfter(until)),
      );
      return key;
    }

    final plans = (root['plans'] as Json).map(
      (k, v) => MapEntry(_label(k, 64), Routine.read(v)),
    );
    final names = legacy
        ? planExercises(plans.values)
        : (root['exercises'] as List)
              .map((n) => _label(n, 128).trim())
              .toList();
    final keys = names.map(exerciseKey).toSet();
    check(keys.length == names.length);
    check(
      plans.values.every(
        (r) => r.moves.every((m) => keys.contains(exerciseKey(m.name))),
      ),
    );
    final presets = legacy
        ? <double>[]
        : (root['presets'] as List).map((n) => _number(n, max: 2000)).toList();
    check(presets.toSet().length == presets.length);
    return LogData(
      profile: Profile.read(root['profile']),
      days: (root['days'] as Json).map(
        (k, v) => MapEntry(dateKey(k), Session.read(v)),
      ),
      weights: (root['weights'] as Json).map(
        (k, v) => MapEntry(dateKey(k), _number(v)),
      ),
      plans: plans,
      exercises: names,
      presets: presets,
    );
  }
}
