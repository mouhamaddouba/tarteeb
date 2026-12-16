import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fit_logic.dart';
import 'logic.dart';
import 'store.dart';

class FitState {
  final FitPlan? plan;
  final FitLog log;
  final String sel, today;
  final Sync sync;
  final int rev, dir;
  const FitState({this.plan, required this.log, required this.sel, required this.today, this.sync = Sync.local, this.rev = 0, this.dir = 0});

  FitCalc? get calc => plan == null ? null : FitCalc(plan!, log, today);

  FitState copy({FitPlan? plan, FitLog? log, String? sel, String? today, Sync? sync, int dir = 0}) =>
      FitState(plan: plan ?? this.plan, log: log ?? this.log, sel: sel ?? this.sel, today: today ?? this.today, sync: sync ?? this.sync, rev: rev + 1, dir: dir);
}

final fitProvider = NotifierProvider<FitNotifier, FitState>(FitNotifier.new);

/// Same pattern as AppNotifier: local cache first, then a debounced Firestore write.
/// users/{uid}/meta/fit {planId}, users/{uid}/fitPlans/{id} {json, at}, users/{uid}/fit/{id} {logs…, at}
class FitNotifier extends Notifier<FitState> {
  SharedPreferences? _sp;
  DocumentReference<Map<String, dynamic>>? _root;
  StreamSubscription? _metaSub, _planSub, _logSub;
  String? _planJson, _uid;
  Map<String, dynamic>? _bundled; // assets/fitness.json
  Timer? _saveT, _offlineT;
  bool _pending = false;

  @override
  FitState build() {
    ref.onDispose(_cancel);
    final t = todayStr();
    return FitState(log: FitLog(), sel: t, today: t);
  }

  void _cancel() {
    _metaSub?.cancel();
    _planSub?.cancel();
    _logSub?.cancel();
    _saveT?.cancel();
    _offlineT?.cancel();
    _offlineT = null;
  }

  FitCalc get c => state.calc!;

  Future<void> boot(User? user) async {
    final uid = user?.uid ?? 'local';
    if (_uid == uid) return;
    _uid = uid;
    _sp = await SharedPreferences.getInstance();
    Map<String, dynamic>? p;
    try {
      final cached = _sp!.getString('tarteeb.fitPlan');
      if (cached != null) p = jsonDecode(cached);
    } catch (_) {}
    _bundled = jsonDecode(await rootBundle.loadString('assets/fitness.json'));
    if (!validFit(p) || _older(p)) p = _bundled;
    _setPlan(p!, upload: false);
    if (user != null) _cloud(user.uid);
  }

  /// The stored plan is the bundled plan at a lower version: replace it (the logs are keyed by id and stay).
  bool _older(Map? p) {
    final b = _bundled;
    if (p == null || b == null || p['id'] != b['id']) return false;
    final pv = p['v'] is num ? (p['v'] as num).toInt() : 0, bv = b['v'] is num ? (b['v'] as num).toInt() : 0;
    return pv < bv;
  }

  FitLog _localLog(String id) {
    try {
      final s = _sp?.getString('tarteeb.fit.$id');
      if (s != null) return FitLog.fromJson(jsonDecode(s));
    } catch (_) {}
    return FitLog();
  }

  String _clamp(FitPlan p, String d) => d.compareTo(p.start) < 0 ? p.start : d.compareTo(p.end) > 0 ? p.end : d;

  void _setPlan(Map<String, dynamic> p, {bool upload = true}) {
    final json = jsonEncode(p);
    final same = state.plan?.id == p['id'];
    final plan = FitPlan(p);
    _planJson = json;
    _sp?.setString('tarteeb.fitPlan', json);
    state = state.copy(plan: plan, log: same ? state.log : _localLog(plan.id), sel: same ? _clamp(plan, state.sel) : _clamp(plan, state.today));
    if (!same) _subLog();
    if (upload && _root != null) {
      _root!.collection('fitPlans').doc(plan.id).set({'json': json, 'at': DateTime.now().millisecondsSinceEpoch}).catchError((_) {});
      _root!.collection('meta').doc('fit').set({'planId': plan.id}).catchError((_) {});
    }
  }

  void _cloud(String uid) {
    _root = FirebaseFirestore.instance.collection('users').doc(uid);
    String? activeId;
    _metaSub = _root!.collection('meta').doc('fit').snapshots(includeMetadataChanges: true).listen((s) {
      if (s.exists) {
        final id = s.data()?['planId'];
        if (id is String && id != activeId) {
          activeId = id;
          _planSub?.cancel();
          _planSub = _root!.collection('fitPlans').doc(id).snapshots().listen((d) {
            final j = d.data()?['json'];
            if (j is! String || j == _planJson) return;
            try {
              final p = jsonDecode(j);
              if (!validFit(p)) return;
              if (_older(p)) {
                _setPlan(_bundled!); // re-upload the newer bundled plan
              } else {
                _setPlan(p, upload: false);
              }
            } catch (_) {}
          }, onError: (_) {});
        }
      } else if (!s.metadata.isFromCache && state.plan != null) {
        _setPlan(state.plan!.raw);
      }
    }, onError: (_) => _setSync(Sync.offline));
    _subLog();
  }

  void _subLog() {
    final plan = state.plan;
    if (_root == null || plan == null) return;
    _logSub?.cancel();
    final id = plan.id;
    _logSub = _root!.collection('fit').doc(id).snapshots(includeMetadataChanges: true).listen((s) {
      if (state.plan?.id != id) return;
      _setSync(s.metadata.isFromCache ? Sync.offline : s.metadata.hasPendingWrites ? Sync.saving : Sync.on);
      if (s.metadata.hasPendingWrites || _pending) return;
      if (s.exists) {
        final log = FitLog.fromJson(s.data());
        _cacheLog(id, log);
        state = state.copy(log: log);
      } else if (!s.metadata.isFromCache && _hasData(state.log)) {
        _save();
      }
    }, onError: (_) => _setSync(Sync.offline));
  }

  bool _hasData(FitLog l) => l.toJson().values.any((v) => v is Map && v.isNotEmpty);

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

  void _cacheLog(String id, FitLog l) => _sp?.setString('tarteeb.fit.$id', jsonEncode(l.toJson()));

  void _save() {
    final plan = state.plan!;
    _cacheLog(plan.id, state.log);
    _pending = true;
    _saveT?.cancel();
    _saveT = Timer(const Duration(milliseconds: 500), () {
      final ref = _root?.collection('fit').doc(plan.id);
      if (ref != null) {
        ref.set({...state.log.toJson(), 'at': DateTime.now().millisecondsSinceEpoch}).catchError((_) => toast('ما قدرت احفظ بالسحابة — محفوظ على هالجهاز'));
      }
      _pending = false;
    });
  }

  void _changed() {
    state = state.copy();
    _save();
  }

  // ---------- day selection ----------
  void select(String d) {
    if (d == state.sel) return;
    state = state.copy(sel: d, dir: d.compareTo(state.sel) > 0 ? 1 : -1);
  }

  void step(int by) {
    final dates = state.plan?.dates ?? const [];
    final i = dates.indexOf(state.sel) + by;
    if (i >= 0 && i < dates.length) select(dates[i]);
  }

  void refreshToday() {
    final t = todayStr();
    if (t != state.today && state.plan != null) {
      state = state.copy(today: t, sel: state.sel == _clamp(state.plan!, state.today) ? _clamp(state.plan!, t) : state.sel);
    }
  }

  // ---------- logging ----------
  void setWeight(String d, double? kg) {
    if (kg == null) {
      state.log.weights.remove(d);
    } else {
      state.log.weights[d] = double.parse(kg.toStringAsFixed(1));
    }
    _changed();
  }

  /// Body → Plan link: training full/short ticks MM-DD-hw, steps ≥ target ticks MM-DD-wk.
  String _planId(String d, String suffix) => '${d.substring(5)}-$suffix';

  void setTrain(String d, String? v) {
    final prev = state.log.train[d];
    if (v == null || v == prev) {
      state.log.train.remove(d);
      v = null;
    } else {
      state.log.train[d] = v;
    }
    _changed();
    ref.read(appProvider.notifier).linkDone(_planId(d, 'hw'), v == 'full' || v == 'short');
  }

  void setSteps(String d, int? n) {
    if (n == null || n <= 0) {
      state.log.steps.remove(d);
    } else {
      state.log.steps[d] = n;
    }
    _changed();
    if (n != null && n >= state.plan!.cfg(d).steps && state.plan!.cfg(d).steps > 0) {
      ref.read(appProvider.notifier).linkDone(_planId(d, 'wk'), true);
    }
  }

  void setMeal(String d, String slot, Object? v) {
    final m = state.log.meals.putIfAbsent(d, () => {});
    if (v == null) {
      m.remove(slot);
    } else {
      m[slot] = v;
    }
    if (m.isEmpty) state.log.meals.remove(d);
    _changed();
  }

  void toggleExtra(String d, String id) {
    final l = state.log.extras.putIfAbsent(d, () => []);
    if (!l.remove(id)) l.add(id);
    if (l.isEmpty) state.log.extras.remove(d);
    _changed();
  }

  void setWater(String d, double l) {
    if (l <= 0) {
      state.log.water.remove(d);
    } else {
      state.log.water[d] = l;
    }
    _changed();
  }

  void toggleClosed(String d) {
    if (state.log.closed.remove(d) == null) state.log.closed[d] = true;
    _changed();
  }

  // ---------- files ----------
  Future<void> importPlan() async {
    try {
      final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['json']);
      if (files.isEmpty) return;
      final p = jsonDecode(utf8.decode(await files.first.xFile.readAsBytes()));
      if (!validFit(p)) throw 0;
      _setPlan(Map<String, dynamic>.from(p));
      toast('انضافت خطة التمارين: ${state.plan!.dates.length} يوم');
    } catch (_) {
      toast('الملف مو خطة تمارين صالحة');
    }
  }

  Future<void> copyWeek() async {
    try {
      await Clipboard.setData(ClipboardData(text: c.weekSummary(state.sel)));
      toast('انسخ ملخص الأسبوع — الصقه لـClaude');
    } catch (_) {
      toast('ما قدرت انسخ');
    }
  }

  void signOut() {
    _cancel();
    _root = null;
    _uid = null;
  }
}
