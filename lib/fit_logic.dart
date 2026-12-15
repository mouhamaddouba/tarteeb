// Body tab: the cut plan (fitness-plan.json, v1) and the calculations on its logs. Pure Dart.
import 'logic.dart';

const LMON = ['كانون الثاني', 'شباط', 'آذار', 'نيسان', 'أيار', 'حزيران', 'تموز', 'آب', 'أيلول', 'تشرين الأول', 'تشرين الثاني', 'كانون الأول'];
const _wkKey = ['sun', 'mon', 'tue', 'wed', 'thu', 'fri', 'sat']; // by jsDay

bool validFit(dynamic p) => p is Map && p['app'] == 'tarteeb-fit' && p['id'] is String && p['start'] is String && p['end'] is String;

double _d(dynamic v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;
int _i(dynamic v) => v is num ? v.round() : int.tryParse('$v') ?? 0;

class Opt {
  final String id, t;
  final int kcal, p;
  const Opt(this.id, this.t, this.kcal, this.p);
  static Opt of(Map m) => Opt('${m['id']}', '${m['t']}', _i(m['kcal']), _i(m['p']));
}

class Slot {
  final String id, name, time;
  final List<Opt> opts;
  Slot(this.id, this.name, this.time, this.opts);
}

class DayCfg {
  final String w; // T | rest | walk | off
  final int steps, min;
  final String note;
  final bool opt;
  DayCfg(this.w, this.steps, this.min, this.note, this.opt);
  bool get training => w == 'T';
}

class Targets {
  final int lo, hi, minKcal, protein;
  final double water;
  Targets(this.lo, this.hi, this.minKcal, this.protein, this.water);
  static Targets of(dynamic m) {
    final k = m is Map && m['kcal'] is List ? m['kcal'] as List : const [1900, 2000];
    return Targets(_i(k[0]), _i(k[1]), _i(m?['minKcal'] ?? 1700), _i(m?['protein'] ?? 120), _d(m?['water'] ?? 3));
  }
}

class Ex {
  final String id, ar, en, reps, gym, why, video;
  Ex(Map m)
      : id = '${m['id'] ?? ''}',
        ar = '${m['ar'] ?? ''}',
        en = '${m['en'] ?? ''}',
        reps = '${m['reps'] ?? ''}',
        gym = '${m['gym'] ?? ''}',
        why = '${m['why'] ?? ''}',
        video = '${m['video'] ?? ''}';
}

class FitPlan {
  final Map<String, dynamic> raw;
  late final String id = raw['id'], title = '${raw['title'] ?? 'الجسم'}', start = raw['start'], end = raw['end'];
  late final List<String> ramadan = raw['ramadan'] is List ? [for (final x in raw['ramadan']) '$x'] : const [];
  late final Map weight = raw['weight'] is Map ? raw['weight'] : const {};
  late final double wStart = _d(weight['start']), goal = _d(weight['goal']), stretch = _d(weight['stretch']);
  late final String wRule = '${weight['rule'] ?? ''}';
  late final List<(String, double)> curve = [
    if (weight['curve'] is List)
      for (final c in weight['curve'])
        if (c is List && c.length >= 2) ('${c[0]}', _d(c[1]))
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  late final Map session = raw['session'] is Map ? raw['session'] : const {};
  late final List<Opt> extras = [for (final x in (raw['extras'] as List? ?? const [])) Opt.of(x)];
  late final List<String> rules = [for (final x in (raw['rules'] as List? ?? const [])) '$x'];
  late final List<String> plate = [for (final x in (raw['plate'] as List? ?? const [])) '$x'];
  late final String source = '${raw['source'] ?? ''}';
  late final List<String> dates = () {
    final out = <String>[];
    for (var d = start; d.compareTo(end) <= 0; d = addD(d, 1)) {
      out.add(d);
    }
    return out;
  }();
  late final List<Slot> _meals = _slots(raw['meals']), _rmeals = _slots(raw['rmeals']);
  late final Targets _t = Targets.of(raw['targets']), _rt = Targets.of(raw['rtargets'] ?? raw['targets']);
  late final Map<String, List<Ex>> workouts = {
    if (raw['workouts'] is Map)
      for (final e in (raw['workouts'] as Map).entries) '${e.key}': [for (final x in (e.value['ex'] as List? ?? const [])) Ex(x)]
  };
  late final Map<String, String> workoutName = {
    if (raw['workouts'] is Map)
      for (final e in (raw['workouts'] as Map).entries) '${e.key}': '${e.value['name'] ?? 'تمرين ${e.key}'}'
  };
  final Map<String, String> _letters = {};

  FitPlan(this.raw);

  static List<Slot> _slots(dynamic m) => [
        if (m is Map)
          for (final e in m.entries)
            Slot('${e.key}', '${e.value['name'] ?? e.key}', '${e.value['time'] ?? ''}', [for (final o in (e.value['opts'] as List? ?? const [])) Opt.of(o)])
      ];

  bool isRamadan(String d) => ramadan.length >= 2 && d.compareTo(ramadan[0]) >= 0 && d.compareTo(ramadan[1]) <= 0;
  List<Slot> meals(String d) => isRamadan(d) && _rmeals.isNotEmpty ? _rmeals : _meals;
  Targets targets(String d) => isRamadan(d) ? _rt : _t;

  DayCfg cfg(String d) {
    final wk = isRamadan(d) && raw['rweek'] is Map ? raw['rweek'] : raw['week'];
    final m = wk is Map ? wk[_wkKey[jsDay(pd(d))]] : null;
    if (m is! Map) return DayCfg('off', 0, 0, '', false);
    return DayCfg('${m['w'] ?? 'off'}', _i(m['steps']), _i(m['min']), '${m['note'] ?? ''}', m['opt'] == true);
  }

  /// A or B: training days are counted from `start`; skipping one does not shift the sequence.
  String? letter(String d) {
    if (!cfg(d).training || d.compareTo(start) < 0) return null;
    if (_letters.isEmpty) {
      var n = 0;
      for (final x in dates) {
        if (cfg(x).training) _letters[x] = n++ % 2 == 0 ? 'A' : 'B';
      }
    }
    return _letters[d];
  }

  /// Cumulative expected loss (kg) from `start` to `d`, piecewise linear by day.
  double lossTo(String d) {
    if (curve.isEmpty || d.compareTo(start) <= 0) return 0;
    var total = 0.0;
    for (var i = 0; i < curve.length; i++) {
      final a = curve[i].$1.compareTo(start) < 0 ? start : curve[i].$1;
      final b0 = i + 1 < curve.length ? curve[i + 1].$1 : '9999-12-31';
      final b = b0.compareTo(d) < 0 ? b0 : d;
      if (b.compareTo(a) <= 0) continue;
      total += curve[i].$2 / 7 * pd(b).difference(pd(a)).inDays;
    }
    return total;
  }
}

/// The logs (users/{uid}/fit/{planId}).
class FitLog {
  final Map<String, double> weights, water;
  final Map<String, String> train;
  final Map<String, int> steps;
  final Map<String, Map<String, String>> meals;
  final Map<String, List<String>> extras;
  final Map<String, bool> closed;
  FitLog({Map<String, double>? weights, Map<String, double>? water, Map<String, String>? train, Map<String, int>? steps, Map<String, Map<String, String>>? meals, Map<String, List<String>>? extras, Map<String, bool>? closed})
      : weights = weights ?? {},
        water = water ?? {},
        train = train ?? {},
        steps = steps ?? {},
        meals = meals ?? {},
        extras = extras ?? {},
        closed = closed ?? {};

  factory FitLog.fromJson(dynamic j) {
    Map m(String k) => j is Map && j[k] is Map ? j[k] as Map : const {};
    return FitLog(
      weights: {for (final e in m('weights').entries) '${e.key}': _d(e.value)},
      water: {for (final e in m('water').entries) '${e.key}': _d(e.value)},
      train: {for (final e in m('train').entries) '${e.key}': '${e.value}'},
      steps: {for (final e in m('steps').entries) '${e.key}': _i(e.value)},
      meals: {for (final e in m('meals').entries) if (e.value is Map) '${e.key}': {for (final s in (e.value as Map).entries) '${s.key}': '${s.value}'}},
      extras: {for (final e in m('extras').entries) if (e.value is List) '${e.key}': [for (final x in e.value as List) '$x']},
      closed: {for (final e in m('closed').entries) if (e.value == true) '${e.key}': true},
    );
  }

  Map<String, dynamic> toJson() => {
        'weights': Map.of(weights),
        'train': Map.of(train),
        'steps': Map.of(steps),
        'meals': {for (final e in meals.entries) e.key: Map.of(e.value)},
        'extras': {for (final e in extras.entries) e.key: List.of(e.value)},
        'water': Map.of(water),
        'closed': Map.of(closed),
      };
}

/// "custom:<text>|<kcal>|<p>"
Opt? parseCustom(String v) {
  if (!v.startsWith('custom:')) return null;
  final parts = v.substring(7).split('|');
  return Opt(v, parts[0], parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0, parts.length > 2 ? int.tryParse(parts[2]) ?? 0 : 0);
}

String customValue(String text, int kcal, int p) => 'custom:${text.replaceAll('|', '/')}|$kcal|$p';

String kg(double v) => v.toStringAsFixed(1);

class FitCalc {
  final FitPlan plan;
  final FitLog log;
  final String today;
  FitCalc(this.plan, this.log, this.today);

  Opt? chosen(String d, Slot s) {
    final v = log.meals[d]?[s.id];
    if (v == null) return null;
    return parseCustom(v) ?? s.opts.where((o) => o.id == v).firstOrNull;
  }

  List<Opt> extrasOf(String d) => [for (final id in log.extras[d] ?? const <String>[]) ...plan.extras.where((x) => x.id == id)];

  int kcal(String d) => plan.meals(d).fold<int>(0, (a, s) => a + (chosen(d, s)?.kcal ?? 0)) + extrasOf(d).fold<int>(0, (a, x) => a + x.kcal);
  int protein(String d) => plan.meals(d).fold<int>(0, (a, s) => a + (chosen(d, s)?.p ?? 0)) + extrasOf(d).fold<int>(0, (a, x) => a + x.p);

  bool trainOk(String d) => !plan.cfg(d).training || log.train[d] == 'full' || log.train[d] == 'short';
  bool stepsOk(String d) => (log.steps[d] ?? 0) >= plan.cfg(d).steps;
  bool kcalOk(String d) {
    final t = plan.targets(d), k = kcal(d);
    return log.closed[d] == true && k >= t.lo && k <= t.hi;
  }

  /// 0..3: training (or rest day), steps ≥ target, day closed with kcal in range.
  int score(String d) => (trainOk(d) ? 1 : 0) + (stepsOk(d) ? 1 : 0) + (kcalOk(d) ? 1 : 0);

  String? get firstWeighDate => log.weights.isEmpty ? null : (log.weights.keys.toList()..sort()).first;

  /// Expected weight: start weight (or the first weigh-in, anchored at its date) minus the curve's loss.
  double expected(String d) {
    final f = firstWeighDate;
    if (f == null) return plan.wStart - plan.lossTo(d);
    return log.weights[f]! - (plan.lossTo(d) - plan.lossTo(f));
  }

  double? avg7(String d) {
    final xs = [for (final e in log.weights.entries) if (e.key.compareTo(d) <= 0 && e.key.compareTo(addD(d, -6)) >= 0) e.value];
    return xs.isEmpty ? null : xs.reduce((a, b) => a + b) / xs.length;
  }

  /// Week index relative to the plan start (week 0 = start..start+6).
  int weekOf(String d) => (pd(d).difference(pd(plan.start)).inDays / 7).floor();
  (String, String) weekRange(int w) => (addD(plan.start, w * 7), addD(plan.start, w * 7 + 6));

  double? weekAvg(int w) {
    final (a, b) = weekRange(w);
    final xs = [for (final e in log.weights.entries) if (e.key.compareTo(a) >= 0 && e.key.compareTo(b) <= 0) e.value];
    return xs.isEmpty ? null : xs.reduce((x, y) => x + y) / xs.length;
  }

  /// [(midDate, avg)] for weeks with weigh-ins, up to and including the week of `upTo`.
  List<(String, double)> weekly([String? upTo]) {
    final last = weekOf((upTo ?? today).compareTo(plan.end) > 0 ? plan.end : (upTo ?? today));
    return [
      for (var w = 0; w <= last; w++)
        if (weekAvg(w) != null) (addD(plan.start, w * 7 + 3), weekAvg(w)!)
    ];
  }

  /// The weekly average hasn't dropped for 2 weeks in a row.
  bool plateau([String? upTo]) {
    final ws = weekly(upTo).map((e) => e.$2).toList();
    if (ws.length < 3) return false;
    final n = ws.length;
    return ws[n - 2] >= ws[n - 3] && ws[n - 1] >= ws[n - 2];
  }

  /// Yesterday was a training day and was skipped or left empty.
  bool missedYesterday(String d) {
    final y = addD(d, -1);
    if (y.compareTo(plan.start) < 0 || y.compareTo(plan.end) > 0) return false;
    return plan.cfg(y).training && !plan.cfg(y).opt && (log.train[y] == null || log.train[y] == 'skip');
  }

  /// The two highest-protein options of the day's meal set.
  List<Opt> topProtein(String d) {
    final all = <String, Opt>{for (final s in plan.meals(d)) for (final o in s.opts) o.id: o}.values.toList()..sort((a, b) => b.p - a.p);
    return all.take(2).toList();
  }

  // ---------- week summary ----------
  String weekSummary(String d) {
    final w = weekOf(d.compareTo(plan.start) < 0 ? plan.start : d);
    final (a, b0) = weekRange(w);
    final b = b0.compareTo(plan.end) > 0 ? plan.end : b0;
    final days = [for (var x = a; x.compareTo(b) <= 0; x = addD(x, 1)) x];
    final past = days.where((x) => x.compareTo(today) <= 0).toList();
    final tDays = days.where((x) => plan.cfg(x).training).toList();
    final full = tDays.where((x) => log.train[x] == 'full').length, short = tDays.where((x) => log.train[x] == 'short').length;
    final skipped = tDays.where((x) => log.train[x] == 'skip' || (x.compareTo(today) < 0 && log.train[x] == null)).length;
    final st = [for (final x in past) if (log.steps[x] != null) log.steps[x]!];
    final closed = days.where((x) => log.closed[x] == true).toList();
    final weighs = [for (final x in days) if (log.weights[x] != null) '$x: ${kg(log.weights[x]!)}'];
    final wa = weekAvg(w), wp = w > 0 ? weekAvg(w - 1) : null;
    final extras = days.fold<int>(0, (n, x) => n + (log.extras[x]?.length ?? 0));
    int avg(List<int> xs) => xs.isEmpty ? 0 : (xs.reduce((p, q) => p + q) / xs.length).round();
    return [
      'ملخص ${plan.title} — الأسبوع ${w + 1} ($a → $b)',
      'الأوزان: ${weighs.isEmpty ? 'ما في' : weighs.join('، ')}',
      'متوسط الوزن: ${wa == null ? '—' : '${kg(wa)} كغ'}'
          '${wa != null && wp != null ? ' (التغيير عن الأسبوع الماضي: ${wa - wp >= 0 ? '+' : ''}${kg(wa - wp)})' : ''}'
          ' · المتوقع ${kg(expected(b.compareTo(today) < 0 ? b : today))}',
      'التمارين: ${full + short} من ${tDays.length} (كاملة $full، قصيرة $short، فاتت $skipped)',
      'متوسط الخطوات: ${st.isEmpty ? '—' : avg(st)} (${st.length} يوم مسجّل)',
      'الأيام المسكّرة: ${closed.length}'
          '${closed.isEmpty ? '' : ' · متوسط السعرات ≈ ${avg([for (final x in closed) kcal(x)])} · البروتين ≈ ${avg([for (final x in closed) protein(x)])} غ'}',
      'أكلات خارج الخطة: $extras',
      'ثبات الوزن أسبوعين: ${plateau(b) ? 'نعم' : 'لا'}',
    ].join('\n');
  }
}
