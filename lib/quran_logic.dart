// Quran tab: new memorization (حفظ) from quran-plan.json and the daily log. Pure Dart.
import 'logic.dart';

const _wkKey = ['sun', 'mon', 'tue', 'wed', 'thu', 'fri', 'sat']; // by jsDay

int _i(dynamic v) => v is num ? v.round() : int.tryParse('$v') ?? 0;
List<int> _ints(dynamic v) => [if (v is List) for (final x in v) _i(x)];

bool validQuran(dynamic p) => p is Map && p['app'] == 'tarteeb-quran' && p['mushaf'] is Map;

class QStart {
  final String id, t;
  final int page, dir;
  QStart(this.id, this.t, this.page, this.dir);
}

class QPlan {
  final Map<String, dynamic> raw;
  QPlan(this.raw);
  late final Map mushaf = raw['mushaf'] as Map;
  late final String title = '${raw['title'] ?? 'القرآن'}';
  late final int pages = _i(mushaf['pages']) == 0 ? 604 : _i(mushaf['pages']);
  late final String pageUrl = '${mushaf['pageUrl'] ?? 'https://quran.com/page/{n}'}';
  late final List<(String, int)> surahs = [
    for (final s in (mushaf['surahs'] as List? ?? const []))
      if (s is List && s.length >= 2) ('${s[0]}', _i(s[1]))
  ];
  late final List<int> juz = _ints(mushaf['juz']);
  late final List<QStart> starts = [
    for (final s in (raw['starts'] as List? ?? const []))
      if (s is Map) QStart('${s['id']}', '${s['t']}', _i(s['page']), _i(s['dir']) < 0 ? -1 : 1)
  ];
  late final Map daily = raw['daily'] is Map ? raw['daily'] : const {};
  late final int dMin = _i(daily['min']), dMax = _i(daily['max']) == 0 ? 6 : _i(daily['max']);
  late final int dDefault = _i(daily['default']) == 0 ? 2 : _i(daily['default']), upTo = _i(daily['upTo']) == 0 ? 4 : _i(daily['upTo']);
  late final String gate = '${daily['gate'] ?? ''}', upRule = '${daily['upRule'] ?? ''}';
  late final Set<String> noNewDays = {for (final x in (raw['noNewDays'] as List? ?? const [])) '$x'};
  late final String friNote = '${raw['friNote'] ?? ''}';
  late final int near = _i(raw['near']) == 0 ? 10 : _i(raw['near']);
  late final int farCycleDays = _i(raw['farCycleDays']) == 0 ? 7 : _i(raw['farCycleDays']);
  late final int farMax = _i(raw['farMax']) == 0 ? 20 : _i(raw['farMax']);
  late final List<String> method = [for (final x in (raw['method'] as List? ?? const [])) '$x'];
  late final List<(String, String, String)> rates = [
    for (final r in (raw['rates'] as List? ?? const []))
      if (r is List && r.isNotEmpty) ('${r[0]}', r.length > 1 ? '${r[1]}' : '${r[0]}', r.length > 2 ? '${r[2]}' : '')
  ];
  late final List<String> rules = [for (final x in (raw['rules'] as List? ?? const [])) '$x'];

  String url(int page) => pageUrl.replaceAll('{n}', '$page');
  bool noNew(String d) => noNewDays.contains(_wkKey[jsDay(pd(d))]);

  /// Surah name (tashkeel kept) of a page: the last surah starting on or before it.
  String surahOf(int page) {
    var name = surahs.isEmpty ? '' : surahs.first.$1;
    for (final (n, p) in surahs) {
      if (p <= page) name = n;
    }
    return name;
  }

  int juzOf(int page) {
    var j = 1;
    for (var i = 0; i < juz.length; i++) {
      if (juz[i] <= page) j = i + 1;
    }
    return j;
  }

  String rateName(String? id) => rates.where((r) => r.$1 == id).map((r) => r.$2).firstOrNull ?? '';
}

class QSettings {
  final String start;
  final int dir, page, daily;
  final String from;
  QSettings({required this.start, required this.dir, required this.page, required this.daily, required this.from});
  static QSettings? of(dynamic m) {
    if (m is! Map || m['start'] is! String) return null;
    return QSettings(start: m['start'], dir: _i(m['dir']) < 0 ? -1 : 1, page: _i(m['page']), daily: _i(m['daily']), from: '${m['from'] ?? ''}');
  }

  QSettings copy({int? daily}) => QSettings(start: start, dir: dir, page: page, daily: daily ?? this.daily, from: from);
  Map<String, dynamic> toJson() => {'start': start, 'dir': dir, 'page': page, 'daily': daily, 'from': from};
}

/// One day of users/{uid}/quran/main.log.
class QDay {
  List<int> fresh; // "new": pages memorized that day
  String? rate; // perfect | ok | redo — the next-morning self-test of `fresh`
  bool near; // near review done (on Fridays: the week review)
  List<int> far, weak;
  int? cnt; // today's count, when changed with the stepper
  List<int> steps; // method checklist (resets daily)
  bool up; // the "+1 page?" offer was answered
  QDay({List<int>? fresh, this.rate, this.near = false, List<int>? far, List<int>? weak, this.cnt, List<int>? steps, this.up = false})
      : fresh = fresh ?? [],
        far = far ?? [],
        weak = weak ?? [],
        steps = steps ?? [];
  static QDay of(dynamic m) {
    if (m is! Map) return QDay();
    final r = m['rate'];
    return QDay(
      fresh: _ints(m['new']),
      rate: r is String && r.isNotEmpty ? r : null,
      near: m['near'] == true,
      far: _ints(m['far']),
      weak: _ints(m['weak']),
      cnt: m['cnt'] is num ? _i(m['cnt']) : null,
      steps: _ints(m['steps']),
      up: m['up'] == true,
    );
  }

  bool get isEmpty => fresh.isEmpty && rate == null && !near && far.isEmpty && weak.isEmpty && cnt == null && steps.isEmpty && !up;
  Map<String, dynamic> toJson() => {
        'new': fresh,
        if (rate != null) 'rate': rate,
        'near': near,
        'far': far,
        'weak': weak,
        if (cnt != null) 'cnt': cnt,
        if (steps.isNotEmpty) 'steps': steps,
        if (up) 'up': true,
      };
}

class QCalc {
  final QPlan plan;
  final QSettings set;
  final Map<String, QDay> log;
  final String today;
  QCalc(this.plan, this.set, this.log, this.today);

  QDay day(String d) => log[d] ?? QDay();

  /// Pages in memorizing order, from the chosen start, in its direction.
  late final List<int> seq = set.dir > 0 ? [for (var p = set.page; p <= plan.pages; p++) p] : [for (var p = set.page; p >= 1; p--) p];
  late final Map<int, int> _pos = {for (var i = 0; i < seq.length; i++) seq[i]: i};
  int pos(int page) => _pos[page] ?? -1;
  List<int> inOrder(Iterable<int> ps) => ps.toSet().toList()..sort((a, b) => pos(a) - pos(b));

  late final List<String> _days = log.keys.toList()..sort();

  /// Memorized = every `new` page whose day isn't rated `redo` (unrated ones count, as "pending").
  Set<int> memorized({String? except}) => {
        for (final d in _days)
          if (d != except && day(d).rate != 'redo') ...day(d).fresh
      };
  late final Set<int> memAll = memorized(), memBefore = memorized(except: today);

  /// The last day before today with new pages.
  late final String? prevNewDay = _days.where((d) => d.compareTo(today) < 0 && day(d).fresh.isNotEmpty).lastOrNull;

  /// That day, while it still needs its morning check.
  String? get pendingCheck => prevNewDay != null && day(prevNewDay!).rate == null ? prevNewDay : null;
  bool get redoDay => prevNewDay != null && day(prevNewDay!).rate == 'redo';

  int? get nextPage {
    final ps = memBefore.map(pos).where((i) => i >= 0);
    final i = ps.isEmpty ? 0 : ps.reduce((a, b) => a > b ? a : b) + 1;
    return i < seq.length ? seq[i] : null;
  }

  int get count => day(today).cnt ?? set.daily;
  bool get doneToday => day(today).fresh.isNotEmpty;
  bool get noNewToday => plan.noNew(today);

  /// Today's new pages: logged ones, else redo of the last day, else `count` pages from the next page.
  List<int> get todayPages {
    if (doneToday) return day(today).fresh;
    if (noNewToday) return const [];
    if (redoDay) return day(prevNewDay!).fresh;
    final n = nextPage;
    if (n == null) return const [];
    final i = pos(n);
    return seq.sublist(i, (i + count).clamp(0, seq.length));
  }

  /// The last `near` memorized pages before today's new ones.
  List<int> get nearPages {
    final m = inOrder(memBefore);
    return m.sublist((m.length - plan.near).clamp(0, m.length));
  }

  /// Friday: all pages memorized in the 6 days before today.
  List<int> get weekPages => inOrder({
        for (var i = 1; i <= 6; i++)
          if (day(addD(today, -i)).rate != 'redo') ...day(addD(today, -i)).fresh
      }.where(memBefore.contains));

  /// Everything older than the near range.
  List<int> get oldPages {
    final n = nearPages.toSet();
    return inOrder(memBefore).where((p) => !n.contains(p)).toList();
  }

  /// Old pages split so the whole old part comes round every farCycleDays (stretched past farMax),
  /// read from a rotating cursor (all far pages done before today); yesterday's weak pages first.
  List<int> get farPages {
    final old = oldPages;
    final weakY = [for (final p in day(addD(today, -1)).weak) if (memBefore.contains(p)) p];
    final out = <int>[...weakY];
    if (old.isNotEmpty) {
      final per = (old.length / plan.farCycleDays).ceil().clamp(1, plan.farMax);
      final done = _days.where((d) => d.compareTo(today) < 0).fold<int>(0, (a, d) => a + day(d).far.length);
      for (var k = 0; k < per && k < old.length; k++) {
        final p = old[(done + k) % old.length];
        if (!out.contains(p)) out.add(p);
      }
    }
    return out;
  }

  int get farCycle {
    final n = oldPages.length;
    if (n == 0) return plan.farCycleDays;
    final per = (n / plan.farCycleDays).ceil().clamp(1, plan.farMax);
    return (n / per).ceil();
  }

  bool get qnDone => doneToday || (noNewToday && day(today).near);
  bool get qvDone {
    final f = farPages, t = day(today);
    if (nearPages.isEmpty && f.isEmpty && !noNewToday) return false;
    return t.near && f.every(t.far.contains);
  }

  /// Two perfect days in a row (the last two days with new pages) and still under upTo.
  bool get offerUp {
    if (day(today).up || set.daily >= plan.upTo || doneToday || noNewToday) return false;
    final ds = _days.where((d) => d.compareTo(today) < 0 && day(d).fresh.isNotEmpty).toList();
    return ds.length >= 2 && day(ds[ds.length - 1]).rate == 'perfect' && day(ds[ds.length - 2]).rate == 'perfect';
  }

  bool _counted(String d) => day(d).fresh.isNotEmpty || (plan.noNew(d) && day(d).near);
  int get streak {
    var d = _counted(today) ? today : addD(today, -1), n = 0;
    while (_counted(d)) {
      n++;
      d = addD(d, -1);
    }
    return n;
  }

  /// "23 – 24" runs in memorizing order.
  String ranges(List<int> ps) {
    final o = inOrder(ps), out = <String>[];
    var i = 0;
    while (i < o.length) {
      var j = i;
      while (j + 1 < o.length && pos(o[j + 1]) == pos(o[j]) + 1) {
        j++;
      }
      out.add(i == j ? '${o[i]}' : '${o[i]} – ${o[j]}');
      i = j + 1;
    }
    return out.join('، ');
  }

  String weekSummary() {
    final days = [for (var i = 6; i >= 0; i--) addD(today, -i)];
    final lines = <String>['ملخص ${plan.title} — من ${days.first} لـ $today'];
    for (final d in days) {
      final x = day(d);
      if (x.fresh.isEmpty) continue;
      lines.add('- $d: صفحات ${ranges(x.fresh)} (${plan.surahOf(x.fresh.first)}) · ${x.rate == null ? 'بدون تقييم' : plan.rateName(x.rate)}');
    }
    if (lines.length == 1) lines.add('- ما في حفظ جديد هالأسبوع');
    final weak = inOrder({for (final d in days) ...day(d).weak});
    lines.addAll([
      'المجموع المحفوظ: ${memAll.length} من ${plan.pages} صفحة',
      'أيام المراجعة (القريب): ${days.where((d) => day(d).near).length} من 7',
      'الصفحات الضعيفة: ${weak.isEmpty ? 'ما في' : weak.join('، ')}',
    ]);
    return lines.join('\n');
  }
}
