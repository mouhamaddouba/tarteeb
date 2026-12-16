// 1:1 port of the <script> in tarteeb-reference.html. Pure Dart, no Flutter.
import 'package:collection/collection.dart' show mergeSort;

const MON = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];
const WD = ['الأحد', 'الإثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت'];
const WDS = ['أحد', 'إثن', 'ثلا', 'أرب', 'خمي', 'جمع', 'سبت'];
const PRI = {1: 'حرج', 2: 'مهم', 3: 'بناء', 4: 'مرن', 5: 'مراجعة'};

// ---------- dates ----------
String pad(int n) => n.toString().padLeft(2, '0');
String ds(DateTime d) => '${d.year}-${pad(d.month)}-${pad(d.day)}';
DateTime pd(String s) {
  final p = s.split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}
String addD(String s, int n) {
  final d = pd(s);
  return ds(DateTime(d.year, d.month, d.day + n));
}
int jsDay(DateTime d) => d.weekday % 7; // JS getDay(): 0 = Sunday
String fmt(String s) {
  final d = pd(s);
  return '${WD[jsDay(d)]} ${d.day} ${MON[d.month - 1]}';
}
String fmtS(String s) {
  final d = pd(s);
  return '${d.day} ${MON[d.month - 1]}';
}
/// TODAY can be overridden for local previews: --dart-define=TODAY=2027-01-20
String todayStr() {
  const o = String.fromEnvironment('TODAY');
  return o.isNotEmpty ? o : ds(DateTime.now());
}

/// JS number → string for values like Math.round(x)/10.
String jsNum(num v) => v == v.roundToDouble() ? v.round().toString() : v.toString();

/// Stable sort (JS Array.prototype.sort is stable).
List<T> ssort<T>(Iterable<T> it, int Function(T, T) cmp) {
  final l = it.toList();
  mergeSort<T>(l, compare: cmp);
  return l;
}
int sc(String a, String b) => a.compareTo(b);

// ---------- model ----------
class Task {
  final String id, t, c, d, k, due, dk;
  final int p, s;
  final int? l;
  final int m;
  final bool h, f;
  Task({required this.id, required this.t, required this.c, required this.p, required this.l, required this.d,
      required this.m, required this.k, required this.s, required this.due, required this.dk, required this.h, required this.f});
}

int _num(dynamic v) {
  if (v is num) return v.isNaN ? 0 : v.toInt();
  if (v is String) return num.tryParse(v)?.toInt() ?? 0;
  if (v is bool) return v ? 1 : 0;
  return 0;
}
bool _truthy(dynamic v) => v != null && v != false && v != 0 && v != '';

bool validPlan(dynamic p) =>
    p is Map && p['app'] == 'tarteeb' && p['id'] is String && p['days'] is Map && p['cats'] != null && p['cats'] != false;

class Plan {
  final Map<String, dynamic> raw;
  late final String id = raw['id'] as String;
  late final String title = (raw['title'] ?? '').toString();
  late final Map cats = (raw['cats'] as Map?) ?? {};
  late final List links = raw['links'] is List ? raw['links'] as List : const [];
  late final Map det = raw['det'] is Map ? raw['det'] as Map : const {};
  late final Map days = raw['days'] as Map;
  final List<String> dates = [];
  final List<Task> tasks = [];
  final Map<String, Task> byId = {};
  final Map<String, List<Task>> track = {};

  Plan(this.raw) {
    // index()
    dates.addAll(days.keys.map((e) => e.toString()).toList()..sort());
    for (final d in dates) {
      final day = days[d];
      final rows = (day is Map && day['t'] is List) ? day['t'] as List : const [];
      for (final r0 in rows) {
        final r = r0 as List;
        dynamic at(int i) => i < r.length ? r[i] : null;
        final x = (at(5) is Map) ? at(5) as Map : const {};
        final t = Task(
          id: '${at(0)}',
          t: '${at(1)}',
          c: '${at(2)}',
          p: _num(at(3)),
          l: at(4) is num ? (at(4) as num).toInt() : null,
          d: d,
          m: _num(x['m']),
          k: _truthy(x['k']) ? '${x['k']}' : '',
          s: _num(x['s']),
          due: _truthy(x['due']) ? '${x['due']}' : '',
          dk: _truthy(x['d']) ? '${x['d']}' : '',
          h: _truthy(x['h']),
          f: '${at(2)}' == 'fx' || _truthy(x['f']),
        );
        tasks.add(t);
        byId[t.id] = t;
        if (t.k.isNotEmpty) track.putIfAbsent(t.k, () => []).add(t);
      }
    }
    for (final k in track.keys.toList()) {
      track[k] = ssort(track[k]!, (a, b) => a.s - b.s);
    }
  }

  int capOf(String d) {
    final v = days[d];
    final c = v is Map ? _num(v['c']) : 0;
    return c == 0 ? 180 : c;
  }

  String noteOf(String d) {
    final v = days[d];
    return v is Map && _truthy(v['n']) ? '${v['n']}' : '';
  }

  /// [name, color]
  (String, String) catOf(String c) {
    final v = cats[c];
    if (v is List && v.length >= 2) return ('${v[0]}', '${v[1]}');
    return ('—', '#8a8f98');
  }

  (String, String)? linkOf(Task t) {
    if (t.l == null || t.l! < 0 || t.l! >= links.length) return null;
    final lk = links[t.l!];
    if (lk is List && lk.length >= 2 && '${lk[1]}'.startsWith('https://')) return ('${lk[0]}', '${lk[1]}');
    return null;
  }

  /// Selected-day fallback from index().
  String clampSel(String sel, String today) {
    if (dates.isEmpty || dates.contains(sel)) return sel;
    if (today.compareTo(dates.first) < 0) return dates.first;
    if (today.compareTo(dates.last) > 0) return dates.last;
    return dates.first;
  }
}

/// My own item on a day (progress.custom[date]). Never counted, never late, never rebalanced.
class CItem {
  final String id;
  String t, kind; // kind: 'fixed' (default) | 'task'
  String? group, time, note; // time: "HH:mm"
  CItem({required this.id, required this.t, this.kind = 'fixed', this.group, this.time, this.note});
  bool get isTask => kind == 'task';

  static String? _s(dynamic v) => v is String && v.trim().isNotEmpty ? v.trim() : null;
  static CItem? of(dynamic m) {
    if (m is! Map || m['id'] is! String || _s(m['t']) == null) return null;
    return CItem(id: m['id'], t: _s(m['t'])!, kind: m['kind'] == 'task' ? 'task' : 'fixed', group: _s(m['group']), time: _s(m['time']), note: _s(m['note']));
  }

  Map<String, dynamic> toJson() => {'id': id, 't': t, 'kind': kind, if (group != null) 'group': group, if (time != null) 'time': time, if (note != null) 'note': note};
}

class Prog {
  final Map<String, int> done;
  final Map<String, String> moved;
  final Map<String, List<CItem>> custom;
  Prog([Map<String, int>? done, Map<String, String>? moved, Map<String, List<CItem>>? custom])
      : done = done ?? {},
        moved = moved ?? {},
        custom = custom ?? {};

  List<CItem> customOf(String d) => custom[d] ?? const [];

  /// Group names I used, most recent day first.
  List<String> recentGroups() {
    final out = <String>[];
    for (final d in custom.keys.toList()..sort((a, b) => b.compareTo(a))) {
      for (final x in custom[d]!.reversed) {
        if (x.group != null && !out.contains(x.group)) out.add(x.group!);
      }
    }
    return out;
  }

  factory Prog.fromJson(dynamic j) {
    final p = Prog();
    if (j is! Map) return p;
    final d = j['done'];
    if (d is Map) {
      d.forEach((k, v) {
        if (_truthy(v)) p.done['$k'] = 1;
      });
    } else if (d is List) {
      for (final k in d) {
        p.done['$k'] = 1;
      }
    }
    final m = j['moved'];
    if (m is Map) m.forEach((k, v) => p.moved['$k'] = '$v');
    final cu = j['custom'];
    if (cu is Map) {
      cu.forEach((k, v) {
        if (v is! List) return;
        final xs = [for (final x in v) ?CItem.of(x)];
        if (xs.isNotEmpty) p.custom['$k'] = xs;
      });
    }
    return p;
  }

  Map<String, dynamic> toJson() => {
        'done': Map.of(done),
        'moved': Map.of(moved),
        'custom': {for (final e in custom.entries) e.key: [for (final x in e.value) x.toJson()]},
      };
  bool get isEmpty => done.isEmpty && moved.isEmpty && custom.isEmpty;
}

class RMove {
  final Task t;
  final String from, to, why;
  final bool warn;
  RMove(this.t, this.from, this.to, this.why, this.warn);
}

/// All the derived functions from the script, bound to a plan, progress and TODAY.
class Calc {
  final Plan plan;
  final Prog prog;
  final String today;
  Calc(this.plan, this.prog, this.today);

  List<Task> get tasks => plan.tasks;
  String eff(Task t) => prog.moved[t.id] ?? t.d;
  bool isDone(Task t) => prog.done.containsKey(t.id);
  static bool real(Task t) => !t.f;
  static bool work(Task t) => !t.f && !t.h;
  static int mins(Task t) => t.m != 0 ? t.m : 45;
  static bool counts(Task t) => work(t) && t.k != 'en';
  int capOf(String d) => plan.capOf(d);

  List<Task> lateList() => tasks.where((t) => work(t) && !isDone(t) && eff(t).compareTo(today) < 0).toList();

  int loadOf(String d, [Task? skip]) {
    var n = 0;
    for (final t in tasks) {
      if (counts(t) && eff(t) == d && !identical(t, skip)) n += mins(t);
    }
    return n;
  }

  List<Task> suggestions() {
    final out = <Task>[];
    final seen = <String>{};
    final cand = ssort(tasks.where((t) => work(t) && !isDone(t) && eff(t).compareTo(today) > 0), (Task a, Task b) {
      final c = sc(eff(a), eff(b));
      return c != 0 ? c : a.p - b.p;
    });
    for (final t in cand) {
      if (t.k.isNotEmpty) {
        if (seen.contains(t.k)) continue;
        seen.add(t.k);
        final first = plan.track[t.k]!.firstWhereOrNull((x) => !isDone(x));
        if (!identical(first, t)) continue;
      }
      out.add(t);
      if (out.length >= 4) break;
    }
    return out;
  }

  List<RMove> rebalance() {
    final late = lateList();
    if (late.isEmpty) return [];
    final dates = plan.dates;
    final end = dates.last, after = addD(end, 1);
    final load = <String, int>{};
    final moves = <RMove>[];
    int ld(String d) => load.putIfAbsent(d, () => loadOf(d));
    final days = dates.where((d) => d.compareTo(today) >= 0).toList();
    int spare(String d) => capOf(d) - ld(d);
    void put(Task t, String d, String why, bool warn) {
      final from = eff(t);
      if (d == from) return;
      if (counts(t)) {
        load[from] = ld(from) - mins(t);
        if (d.compareTo(end) <= 0) load[d] = ld(d) + mins(t);
      }
      moves.add(RMove(t, from, d, why, warn));
    }

    int minP(String k) => plan.track[k]!.map((x) => x.p != 0 ? x.p : 9).reduce((a, b) => a < b ? a : b);
    final keys = ssort(<String>{for (final t in late) if (t.k.isNotEmpty) t.k}, (String a, String b) => minP(a) - minP(b));
    for (final k in keys) {
      final tr = plan.track[k]!;
      final u = tr.where((t) => !isDone(t) && work(t)).toList();
      final wds = {for (final t in tr) jsDay(pd(t.d))};
      final slots = u.where((t) => eff(t).compareTo(today) >= 0).map(eff).toList()..sort();
      var need = u.length - slots.length;
      final dues = u.map((t) => t.due).where((s) => s.isNotEmpty).toList()..sort();
      final due = dues.isEmpty ? '' : dues.first;
      final used = slots.toSet();
      final m0 = mins(u[0]) < 45 ? mins(u[0]) : 45;
      bool fit(String d) => !used.contains(d) && wds.contains(jsDay(pd(d))) && spare(d) >= m0;
      // deadline tracks: compress before the due date, allowing a 30% heavier day
      bool tight(String d) => wds.contains(jsDay(pd(d))) && capOf(d) * 1.3 - ld(d) >= m0;
      final lastSlot = slots.isEmpty ? '' : slots.last;
      final pool = due.isNotEmpty
          ? days.where((d) => d.compareTo(due) <= 0 && (fit(d) || tight(d))).toList()
          : days.where((d) => d.compareTo(lastSlot) > 0 && fit(d)).toList();
      if (due.isNotEmpty && pool.length < need) pool.addAll(days.where((d) => d.compareTo(due) > 0 && fit(d)));
      final extra = _jsSlice(pool, need);
      need -= extra.length;
      final all2 = [...slots, ...extra]..sort();
      while (need-- > 0) {
        all2.add(after);
      }
      for (var i = 0; i < u.length; i++) {
        final t = u[i], d = all2[i];
        final warn = t.due.isNotEmpty && d.compareTo(t.due) > 0;
        put(t, d, due.isNotEmpty ? 'ضغط قبل الموعد بالأيام يلي فيها وقت' : 'المسار كله بيتأخر خطوة ليضل الترتيب', warn);
      }
    }
    for (final t in ssort(late.where((t) => t.k.isEmpty), (Task a, Task b) => (a.p != 0 ? a.p : 9) - (b.p != 0 ? b.p : 9))) {
      final d = days.firstWhereOrNull((d) => spare(d) >= mins(t)) ?? after;
      put(t, d, 'أقرب يوم فيه وقت كافي', false);
    }
    return moves;
  }

  static List<String> _jsSlice(List<String> l, int end) {
    var e = end < 0 ? l.length + end : end;
    if (e < 0) e = 0;
    if (e > l.length) e = l.length;
    return l.sublist(0, e);
  }

  Map<String, dynamic> report() {
    final late = tasks.where((t) => work(t) && !isDone(t) && (eff(t).compareTo(today) < 0 || !plan.dates.contains(eff(t))));
    return {
      'plan': plan.id,
      'at': today,
      'done': prog.done.keys.toList(),
      'moved': Map.of(prog.moved),
      'late': [for (final t in late) {'id': t.id, 'date': eff(t), 'cat': plan.catOf(t.c).$1, 'task': t.t}],
    };
  }

  /// The text built in the #cpyB handler.
  String lateSummaryText() {
    final r = report();
    final late = r['late'] as List;
    final lines = [for (final x in late) '- ${x['date']} | ${x['cat']} | ${x['task']}'];
    final body = lines.isEmpty ? 'ما في متأخر' : lines.join('\n');
    return 'ملخص ${plan.raw['title']} ($today)\nالمنجز: ${(r['done'] as List).length} · المتأخر: ${late.length}\n\n$body';
  }

  /// The text built in the `cp` handler.
  String taskCopyText(Task t) {
    final e = eff(t);
    final st = isDone(t) ? 'خلصت' : e.compareTo(today) < 0 ? 'متأخرة من $e' : 'مخططة $e';
    return '[${t.id}] ${t.t}\nالحالة: $st\nالمشكلة أو السؤال: ';
  }
}

extension _FirstOrNull<T> on Iterable<T> {
  T? firstWhereOrNull(bool Function(T) f) {
    for (final x in this) {
      if (f(x)) return x;
    }
    return null;
  }
}

// ---------- bidi ----------
// Same Latin-run pattern as bidi() in the reference. There it runs on escaped
// HTML, so "&" never joins two runs (it is "&amp;"); only "+ " does.
final _latin = RegExp(r'[A-Za-z](?:[A-Za-z0-9./_#-]*[A-Za-z0-9#])?\+*(?: (?:\+ )?[A-Za-z0-9](?:[A-Za-z0-9./_#-]*[A-Za-z0-9#])?\+*)*');

/// Wraps Latin runs in LRM marks so they keep their order inside RTL text.
String bidi(String s) => s.replaceAllMapped(_latin, (m) => '\u200E${m[0]}\u200E');

// ---------- light markdown ----------
enum MdKind { h, p, ul, ol }

class MdInline {
  final String text;
  final bool bold, code;
  final String? href;
  MdInline(this.text, {this.bold = false, this.code = false, this.href});
}

class MdBlock {
  final MdKind kind;
  final List<List<MdInline>> items; // one item for h/p, many for lists
  MdBlock(this.kind, this.items);
}

final _inl = RegExp(r'\*\*([^*]+)\*\*|`([^`]+)`|\[([^\]]+)\]\((https://[^)\s]+)\)');

List<MdInline> mdInline(String s) {
  final out = <MdInline>[];
  var i = 0;
  for (final m in _inl.allMatches(s)) {
    if (m.start > i) out.add(MdInline(s.substring(i, m.start)));
    if (m[1] != null) {
      out.add(MdInline(m[1]!, bold: true));
    } else if (m[2] != null) {
      out.add(MdInline(m[2]!, code: true));
    } else {
      out.add(MdInline('${m[3]} ↗', href: m[4]));
    }
    i = m.end;
  }
  if (i < s.length) out.add(MdInline(s.substring(i)));
  return out;
}

List<MdBlock> md(String src) {
  final out = <MdBlock>[];
  MdBlock? list;
  void close() => list = null;
  final ul = RegExp(r'^-\s+(.*)'), ol = RegExp(r'^\d+\.\s+(.*)');
  for (final raw in src.split('\n')) {
    final l = raw.trim();
    if (l.isEmpty) {
      close();
      continue;
    }
    if (l.startsWith('## ')) {
      close();
      out.add(MdBlock(MdKind.h, [mdInline(l.substring(3))]));
      continue;
    }
    var m = ul.firstMatch(l);
    if (m != null) {
      if (list?.kind != MdKind.ul) {
        list = MdBlock(MdKind.ul, []);
        out.add(list!);
      }
      list!.items.add(mdInline(m[1]!));
      continue;
    }
    m = ol.firstMatch(l);
    if (m != null) {
      if (list?.kind != MdKind.ol) {
        list = MdBlock(MdKind.ol, []);
        out.add(list!);
      }
      list!.items.add(mdInline(m[1]!));
      continue;
    }
    close();
    out.add(MdBlock(MdKind.p, [mdInline(l)]));
  }
  return out;
}

/// Plain text of a task's details: title, the det text without markdown, then the link URLs.
String detailPlainText(String title, String det, String? link) {
  final urls = <String>[if (link != null) link];
  final blocks = <String>[];
  String inl(List<MdInline> xs) => xs.map((x) {
        if (x.href != null) {
          if (!urls.contains(x.href)) urls.add(x.href!);
          return x.text.endsWith(' ↗') ? x.text.substring(0, x.text.length - 2) : x.text;
        }
        return x.text;
      }).join();
  for (final b in md(det)) {
    switch (b.kind) {
      case MdKind.h:
      case MdKind.p:
        blocks.add(inl(b.items[0]));
      case MdKind.ul:
        blocks.add(b.items.map((i) => '- ${inl(i)}').join('\n'));
      case MdKind.ol:
        blocks.add([for (var i = 0; i < b.items.length; i++) '${i + 1}. ${inl(b.items[i])}'].join('\n'));
    }
  }
  return [title, if (blocks.isNotEmpty) blocks.join('\n\n'), if (urls.isNotEmpty) urls.join('\n')].join('\n\n');
}
