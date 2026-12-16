import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'logic.dart';
import 'quran_logic.dart';
import 'store.dart';

class QState {
  final QPlan? plan;
  final QSettings? settings;
  final Map<String, QDay> log;
  final String today;
  final Sync sync;
  final int rev;
  const QState({this.plan, this.settings, required this.log, required this.today, this.sync = Sync.local, this.rev = 0});
  QCalc? get calc => plan == null || settings == null ? null : QCalc(plan!, settings!, log, today);
  QState copy({QPlan? plan, QSettings? settings, Map<String, QDay>? log, String? today, Sync? sync}) =>
      QState(plan: plan ?? this.plan, settings: settings ?? this.settings, log: log ?? this.log, today: today ?? this.today, sync: sync ?? this.sync, rev: rev + 1);
}

final quranProvider = NotifierProvider<QuranNotifier, QState>(QuranNotifier.new);

/// users/{uid}/quran/main {settings, log, at}. Local cache first, then a debounced write (same pattern as the other tabs).
class QuranNotifier extends Notifier<QState> {
  SharedPreferences? _sp;
  DocumentReference<Map<String, dynamic>>? _doc;
  StreamSubscription? _sub;
  Timer? _saveT, _offlineT;
  bool _pending = false;
  String? _uid;

  @override
  QState build() {
    ref.onDispose(_cancel);
    return QState(log: {}, today: todayStr());
  }

  void _cancel() {
    _sub?.cancel();
    _saveT?.cancel();
    _offlineT?.cancel();
    _offlineT = null;
  }

  QCalc get c => state.calc!;

  Future<void> boot(User? user) async {
    final uid = user?.uid ?? 'local';
    if (_uid == uid) return;
    _uid = uid;
    _sp = await SharedPreferences.getInstance();
    final plan = QPlan(jsonDecode(await rootBundle.loadString('assets/quran.json')));
    var st = state.copy(plan: plan);
    try {
      final s = _sp!.getString('tarteeb.quran.$uid');
      if (s != null) st = _read(st, jsonDecode(s));
    } catch (_) {}
    state = st;
    if (user != null) _cloud(user.uid);
  }

  QState _read(QState st, dynamic j) {
    final logs = <String, QDay>{};
    if (j is Map && j['log'] is Map) (j['log'] as Map).forEach((k, v) => logs['$k'] = QDay.of(v));
    return QState(plan: st.plan, settings: j is Map ? QSettings.of(j['settings']) : null, log: logs, today: st.today, sync: st.sync, rev: st.rev + 1);
  }

  Map<String, dynamic> _json() => {
        if (state.settings != null) 'settings': state.settings!.toJson(),
        'log': {for (final e in state.log.entries) if (!e.value.isEmpty) e.key: e.value.toJson()},
      };

  void _cloud(String uid) {
    _doc = FirebaseFirestore.instance.collection('users').doc(uid).collection('quran').doc('main');
    _sub = _doc!.snapshots(includeMetadataChanges: true).listen((s) {
      _setSync(s.metadata.isFromCache ? Sync.offline : s.metadata.hasPendingWrites ? Sync.saving : Sync.on);
      if (s.metadata.hasPendingWrites || _pending) return;
      if (s.exists) {
        state = _read(state, s.data());
        _sp?.setString('tarteeb.quran.$_uid', jsonEncode(_json()));
      } else if (!s.metadata.isFromCache && state.settings != null) {
        _save();
      }
    }, onError: (_) => _setSync(Sync.offline));
  }

  void _setSync(Sync v) {
    if (v == Sync.saving) {
      _offlineT ??= Timer(const Duration(seconds: 4), () {
        _offlineT = null;
        if (state.sync == Sync.saving) state = state.copy(sync: Sync.offline);
      });
      if (state.sync == Sync.offline) return;
    } else {
      _offlineT?.cancel();
      _offlineT = null;
    }
    if (state.sync != v) state = state.copy(sync: v);
  }

  void _save() {
    _sp?.setString('tarteeb.quran.$_uid', jsonEncode(_json()));
    _pending = true;
    _saveT?.cancel();
    _saveT = Timer(const Duration(milliseconds: 500), () {
      _doc?.set({..._json(), 'at': DateTime.now().millisecondsSinceEpoch}).catchError((_) => toast('ما قدرت احفظ بالسحابة — محفوظ على هالجهاز'));
      _pending = false;
    });
  }

  void _changed({bool qn = false, bool qv = false}) {
    state = state.copy();
    _save();
    _link(qn, qv);
  }

  /// Quran → Plan, one way: ✓ حفظتهم (or the Friday review) ticks MM-DD-qn; near + all far pages tick MM-DD-qv.
  /// Ticks when done; unticks only when the action behind it was undone, so a habit ticked by hand stays ticked.
  void _link(bool qn, bool qv) {
    final cc = state.calc;
    if (cc == null) return;
    final id = state.today.substring(5);
    final app = ref.read(appProvider.notifier);
    if (cc.qnDone || qn) app.linkDone('$id-qn', cc.qnDone);
    if (cc.qvDone || qv) app.linkDone('$id-qv', cc.qvDone);
  }

  QDay _today() => state.log.putIfAbsent(state.today, () => QDay());

  void refreshToday() {
    final t = todayStr();
    if (t != state.today) state = state.copy(today: t);
  }

  // ---------- actions ----------
  void setup(QStart s, int daily) {
    state = state.copy(settings: QSettings(start: s.id, dir: s.dir, page: s.page, daily: daily, from: state.today));
    _save();
  }

  void rate(String d, String r) {
    final x = state.log.putIfAbsent(d, () => QDay());
    x.rate = x.rate == r ? null : r;
    _changed();
  }

  void setCount(int n) {
    _today().cnt = n == state.settings!.daily ? null : n;
    _changed();
  }

  void acceptUp(bool yes) {
    if (yes) state = state.copy(settings: state.settings!.copy(daily: (state.settings!.daily + 1).clamp(0, state.plan!.upTo)));
    _today().up = true;
    _changed();
  }

  void toggleStep(int i) {
    final x = _today();
    if (!x.steps.remove(i)) x.steps.add(i);
    _changed();
  }

  void memorized(List<int> pages) {
    final x = _today();
    if (x.fresh.isNotEmpty) {
      x.fresh = [];
    } else {
      x.fresh = List.of(pages);
      HapticFeedback.lightImpact();
    }
    _changed(qn: true);
  }

  void toggleNear() {
    _today().near = !_today().near;
    _changed(qn: true, qv: true);
  }

  void toggleFar(int p) {
    final x = _today();
    if (!x.far.remove(p)) x.far.add(p);
    _changed(qv: true);
  }

  void toggleWeak(int p) {
    final x = _today();
    if (!x.weak.remove(p)) {
      x.weak.add(p);
      HapticFeedback.mediumImpact();
    }
    _changed();
  }

  Future<void> copyWeek() async {
    try {
      await Clipboard.setData(ClipboardData(text: c.weekSummary()));
      toast('انسخ ملخص الأسبوع — الصقه لـClaude');
    } catch (_) {
      toast('ما قدرت انسخ');
    }
  }

  void signOut() {
    _cancel();
    _doc = null;
    _uid = null;
  }
}
