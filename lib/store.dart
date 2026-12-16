import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fit_store.dart';
import 'logic.dart';
import 'quran_store.dart';

enum Sync { local, saving, on, offline }

class AppState {
  final Plan? plan;
  final Prog prog;
  final String sel;
  final String today;
  final Sync sync;
  final bool openDone;
  final int rev;
  final int dir; // direction of the last day switch, 0 = same day re-render
  const AppState({this.plan, required this.prog, required this.sel, required this.today, this.sync = Sync.local, this.openDone = false, this.rev = 0, this.dir = 0});

  Calc? get calc => plan == null ? null : Calc(plan!, prog, today);

  AppState copy({Plan? plan, Prog? prog, String? sel, String? today, Sync? sync, bool? openDone, int dir = 0}) => AppState(
        plan: plan ?? this.plan,
        prog: prog ?? this.prog,
        sel: sel ?? this.sel,
        today: today ?? this.today,
        sync: sync ?? this.sync,
        openDone: openDone ?? this.openDone,
        rev: rev + 1,
        dir: dir,
      );
}

/// Toasts and the "just ticked" id for the pop animation live outside state.
final toastBus = ValueNotifier<(String, int)>(('', 0));
void toast(String m) => toastBus.value = (m, toastBus.value.$2 + 1);
String? popId;
DateTime popAt = DateTime(0);

final appProvider = NotifierProvider<AppNotifier, AppState>(AppNotifier.new);

class AppNotifier extends Notifier<AppState> {
  SharedPreferences? _sp;
  DocumentReference<Map<String, dynamic>>? _root; // users/{uid}
  StreamSubscription? _metaSub, _planSub, _progSub;
  String? _planJson; // raw JSON string of the current plan, to compare with the cloud
  Timer? _saveT;
  bool _pending = false;

  @override
  AppState build() {
    ref.onDispose(_cancel);
    final t = todayStr();
    return AppState(prog: Prog(), sel: t, today: t);
  }

  void _cancel() {
    _metaSub?.cancel();
    _planSub?.cancel();
    _progSub?.cancel();
    _saveT?.cancel();
    _offlineT?.cancel();
    _offlineT = null;
  }

  Calc get c => state.calc!;

  // ---------- boot ----------
  String? _uid;
  Future<void> boot(User? user) async {
    final uid = user?.uid ?? 'local';
    if (_uid == uid) return;
    _uid = uid;
    _sp = await SharedPreferences.getInstance();
    final cached = _sp!.getString('tarteeb.plan');
    Map<String, dynamic>? p;
    try {
      if (cached != null) p = jsonDecode(cached);
    } catch (_) {}
    if (!validPlan(p)) {
      final s = await rootBundle.loadString('assets/plan.json');
      p = jsonDecode(s);
    }
    _setPlan(p!, local: true, upload: false);
    if (user != null) _cloud(user.uid);
  }

  Prog _localProg(String id) {
    try {
      final s = _sp?.getString('tarteeb.prog.$id');
      if (s != null) return Prog.fromJson(jsonDecode(s));
    } catch (_) {}
    return Prog();
  }

  void _setPlan(Map<String, dynamic> p, {bool local = false, bool upload = true}) {
    final json = jsonEncode(p);
    final same = state.plan?.id == p['id'];
    final plan = Plan(p);
    _planJson = json;
    _sp?.setString('tarteeb.plan', json);
    var prog = state.prog;
    var sel = state.sel;
    if (!same) {
      prog = _localProg(plan.id);
      sel = state.today;
    }
    state = state.copy(plan: plan, prog: prog, sel: plan.clampSel(sel, state.today));
    if (!same) _subProg();
    if (upload && _root != null) {
      _root!.collection('plans').doc(plan.id).set({'json': json, 'at': DateTime.now().millisecondsSinceEpoch}).catchError((_) {});
      _root!.collection('meta').doc('active').set({'planId': plan.id}).catchError((_) {});
    }
  }

  void _cloud(String uid) {
    final db = FirebaseFirestore.instance;
    _root = db.collection('users').doc(uid);
    String? activeId;
    _metaSub = _root!.collection('meta').doc('active').snapshots(includeMetadataChanges: true).listen((s) {
      if (s.exists) {
        final id = s.data()?['planId'];
        if (id is String && id != activeId) {
          activeId = id;
          _subPlan(id);
        }
      } else if (!s.metadata.isFromCache && state.plan != null) {
        // nothing in the cloud yet: upload what we have
        _setPlan(state.plan!.raw, upload: true);
      }
    }, onError: (_) => _setSync(Sync.offline));
    _subProg();
  }

  void _subPlan(String id) {
    _planSub?.cancel();
    _planSub = _root!.collection('plans').doc(id).snapshots().listen((s) {
      final j = s.data()?['json'];
      if (j is! String || j == _planJson) return;
      try {
        final p = jsonDecode(j);
        if (validPlan(p)) _setPlan(p, upload: false);
      } catch (_) {}
    }, onError: (_) {});
  }

  void _subProg() {
    final plan = state.plan;
    if (_root == null || plan == null) return;
    _progSub?.cancel();
    final id = plan.id;
    _progSub = _root!.collection('progress').doc(id).snapshots(includeMetadataChanges: true).listen((s) {
      if (state.plan?.id != id) return;
      _setSync(s.metadata.isFromCache ? Sync.offline : s.metadata.hasPendingWrites ? Sync.saving : Sync.on);
      if (s.metadata.hasPendingWrites || _pending) return;
      if (s.exists) {
        final prog = Prog.fromJson(s.data());
        _cacheProg(id, prog);
        state = state.copy(prog: prog);
      } else if (!s.metadata.isFromCache && !state.prog.isEmpty) {
        _save();
      }
    }, onError: (_) => _setSync(Sync.offline));
  }

  Timer? _offlineT;

  /// Firestore is slow to notice a dropped connection, so a write that the
  /// server hasn't acknowledged after 4 s is shown as "no connection".
  void _setSync(Sync v) {
    if (v == Sync.saving) {
      _offlineT ??= Timer(const Duration(seconds: 4), () {
        _offlineT = null;
        if (state.sync == Sync.saving) state = state.copy(sync: Sync.offline);
      });
      if (state.sync == Sync.offline) return; // stay "offline" until the server answers
    } else {
      _offlineT?.cancel();
      _offlineT = null;
    }
    if (state.sync != v) state = state.copy(sync: v);
  }

  void _cacheProg(String id, Prog p) => _sp?.setString('tarteeb.prog.$id', jsonEncode(p.toJson()));

  /// Optimistic: local first, then one debounced cloud write (500 ms).
  /// Firestore queues the write in its offline cache and sends it when online.
  void _save() {
    final plan = state.plan!;
    _cacheProg(plan.id, state.prog);
    _pending = true;
    _saveT?.cancel();
    _saveT = Timer(const Duration(milliseconds: 500), () {
      final ref = _root?.collection('progress').doc(plan.id);
      if (ref == null) {
        _pending = false;
        return;
      }
      final body = {...state.prog.toJson(), 'at': DateTime.now().millisecondsSinceEpoch};
      // set() lands in the local cache right away; the future waits for the server.
      ref.set(body).catchError((_) => toast('ما قدرت احفظ بالسحابة — محفوظ على هالجهاز'));
      _pending = false;
    });
  }

  // ---------- UI state ----------
  void select(String d) {
    if (d == state.sel) return;
    final dir = d.compareTo(state.sel) > 0 ? 1 : -1;
    state = state.copy(sel: d, dir: dir);
  }

  void step(int by) {
    final dates = state.plan?.dates ?? const [];
    final i = dates.indexOf(state.sel) + by;
    if (i >= 0 && i < dates.length) select(dates[i]);
  }

  void setOpenDone(bool v) => state = state.copy(openDone: v);

  void refreshToday() {
    final t = todayStr();
    if (t != state.today) state = state.copy(today: t, sel: state.sel == state.today ? t : state.sel);
  }

  // ---------- actions (act() in the reference) ----------
  void act(String a, String id) {
    final t = state.plan?.byId[id];
    if (t == null) return;
    final p = state.prog, today = state.today;
    if (a == 'tog') {
      if (p.done.containsKey(id)) {
        p.done.remove(id);
      } else {
        p.done[id] = 1;
        HapticFeedback.lightImpact();
        popId = id;
        popAt = DateTime.now();
      }
    } else if (a == 'today') {
      if (t.d == today) {
        p.moved.remove(id);
      } else {
        p.moved[id] = today;
      }
      toast('انضافت لليوم');
    } else if (a == 'tmr') {
      final e = c.eff(t);
      final base = e.compareTo(today) < 0 ? today : e, n = addD(base, 1);
      if (n == t.d) {
        p.moved.remove(id);
      } else {
        p.moved[id] = n;
      }
      toast(state.plan!.dates.contains(n) ? 'انتقلت لـ${fmtS(n)}' : 'انتقلت لبعد آخر الخطة — بتطلع بملخص المتأخر');
    } else if (a == 'back') {
      p.moved.remove(id);
      toast('رجعت لموعدها');
    }
    state = state.copy();
    _save();
  }

  // ---------- my own items (progress.custom) ----------
  /// Adds or replaces (same id) an item on day d.
  void saveCustom(String d, CItem x) {
    final l = state.prog.custom.putIfAbsent(d, () => []);
    final i = l.indexWhere((y) => y.id == x.id);
    if (i >= 0) {
      l[i] = x;
    } else {
      l.add(x);
    }
    state = state.copy();
    _save();
  }

  void deleteCustom(String d, String id) {
    final l = state.prog.custom[d];
    l?.removeWhere((y) => y.id == id);
    if (l != null && l.isEmpty) state.prog.custom.remove(d);
    state.prog.done.remove(id);
    state = state.copy();
    _save();
  }

  void moveCustom(String from, String to, String id) {
    if (from == to) return;
    final l = state.prog.custom[from];
    final x = l?.firstWhere((y) => y.id == id);
    if (x == null) return;
    l!.remove(x);
    if (l.isEmpty) state.prog.custom.remove(from);
    state.prog.custom.putIfAbsent(to, () => []).add(x);
    state = state.copy();
    _save();
    toast('انتقلت لـ${fmtS(to)}');
  }

  /// Ticks one of my items (same done map as plan tasks).
  void toggleCustom(String id) {
    if (state.prog.done.remove(id) == null) {
      state.prog.done[id] = 1;
      HapticFeedback.lightImpact();
      popId = id;
      popAt = DateTime.now();
    }
    state = state.copy();
    _save();
  }

  /// Collapsed group cards, remembered on this device ("tasks:Duininus", "fixed:زيارات").
  late final Set<String> collapsed = {...?_sp?.getStringList('tarteeb.collapsed')};
  void toggleGroup(String key) {
    if (!collapsed.remove(key)) collapsed.add(key);
    _sp?.setStringList('tarteeb.collapsed', collapsed.toList());
    state = state.copy();
  }

  /// Called by the Body tab only (one way: Body → Plan). Ticks or unticks a plan task if it exists.
  void linkDone(String id, bool done) {
    if (state.plan?.byId[id] == null || state.prog.done.containsKey(id) == done) return;
    if (done) {
      state.prog.done[id] = 1;
    } else {
      state.prog.done.remove(id);
    }
    state = state.copy();
    _save();
  }

  void applyRebalance(List<RMove> moves) {
    for (final m in moves) {
      if (m.to == m.t.d) {
        state.prog.moved.remove(m.t.id);
      } else {
        state.prog.moved[m.t.id] = m.to;
      }
    }
    state = state.copy();
    _save();
    toast('تم ترتيب المتأخر');
  }

  // ---------- files ----------
  Future<String?> _pickJson() async {
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['json']);
    if (files.isEmpty) return null;
    final bytes = await files.first.xFile.readAsBytes();
    return utf8.decode(bytes);
  }

  Future<void> importPlan() async {
    try {
      final s = await _pickJson();
      if (s == null) return;
      final p = jsonDecode(s);
      if (!validPlan(p)) throw 0;
      _setPlan(Map<String, dynamic>.from(p));
      toast('انضافت الخطة: ${state.plan!.tasks.length} مهمة');
    } catch (_) {
      toast('الملف مو ملف خطة صالح');
    }
  }

  /// Accepts the HTML app's export {plan, at, done:[ids], moved, late} and merges it.
  Future<void> importProgress() async {
    try {
      final s = await _pickJson();
      if (s == null) return;
      final j = jsonDecode(s);
      if (j is! Map || (j['done'] == null && j['moved'] == null)) throw 0;
      final inc = Prog.fromJson(j);
      final plan = state.plan!;
      final known = inc.done.keys.where(plan.byId.containsKey).length + inc.moved.keys.where(plan.byId.containsKey).length;
      state.prog.done.addAll(inc.done);
      state.prog.moved.addAll(inc.moved);
      state = state.copy();
      _save();
      final other = j['plan'] is String && j['plan'] != plan.id ? ' (من خطة ${j['plan']})' : '';
      toast('انضاف التقدّم: ${inc.done.length} منجزة، ${inc.moved.length} مؤجلة$other${known == 0 ? ' — ما في مهام مطابقة' : ''}');
    } catch (_) {
      toast('الملف مو ملف تقدّم صالح');
    }
  }

  Future<void> exportProgress() async {
    final txt = const JsonEncoder.withIndent(' ').convert(c.report());
    try {
      final uri = await FilePicker.saveFile(
          fileName: 'progress-${state.plan!.id}.json', bytes: Uint8List.fromList(utf8.encode(txt)), mimeType: 'application/json');
      if (uri == null && !kIsWeb) return;
      toast('تم التصدير');
    } catch (_) {
      try {
        await Clipboard.setData(ClipboardData(text: txt));
        toast('ما انحفظ ملف — نسخت المحتوى، الصقه بالمحادثة');
      } catch (_) {
        toast('ما قدرت احفظ الملف');
      }
    }
  }

  Future<void> copyLateSummary() => _copy(c.lateSummaryText(), 'انسخ الملخص — الصقه لـClaude');
  Future<void> copyTask(Task t) => _copy(c.taskCopyText(t), 'انسخت — الصقها بالمحادثة وكمّل سؤالك');

  Future<void> copyText(String txt, String ok) => _copy(txt, ok);

  Future<void> _copy(String txt, String ok) async {
    try {
      await Clipboard.setData(ClipboardData(text: txt));
      toast(ok);
    } catch (_) {
      toast('ما قدرت انسخ');
    }
  }

  Future<void> signOut() async {
    _cancel();
    _root = null;
    _uid = null;
    ref.read(fitProvider.notifier).signOut();
    ref.read(quranProvider.notifier).signOut();
    await FirebaseAuth.instance.signOut();
  }
}

