import 'dart:async';
import 'dart:math' as math;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'fit_store.dart';
import 'custom_ui.dart';
import 'fit_ui.dart';
import 'logic.dart';
import 'quran_store.dart';
import 'quran_ui.dart';
import 'store.dart';

// ---------- look ----------
class Pal {
  final Color bg, card, ink, mut, hair;
  const Pal(this.bg, this.card, this.ink, this.mut, this.hair);
  static const acc = Color(0xFF0A5CFF), ok = Color(0xFF00A05A), late = Color(0xFFE6261F), amber = Color(0xFFD97706);
  static const light = Pal(Color(0xFFFFFFFF), Color(0xFFF4F5F7), Color(0xFF121418), Color(0xFF6B7079), Color(0xFFE4E6EA));
  static const dark = Pal(Color(0xFF0E1116), Color(0xFF161A21), Color(0xFFECEEF1), Color(0xFF9AA1AB), Color(0xFF262B34));
  static Pal of(Brightness b) => b == Brightness.dark ? dark : light;
  static Pal ctx(BuildContext c) => of(Theme.of(c).brightness);
}

const ease = Cubic(0.2, 0.8, 0.2, 1);
bool noAnim(BuildContext c) => MediaQuery.disableAnimationsOf(c);
Duration ms(BuildContext c, int v) => noAnim(c) ? Duration.zero : Duration(milliseconds: v);

TextStyle numS(double size, FontWeight w, Color c) => TextStyle(
      fontFamily: 'Figtree',
      fontFamilyFallback: const ['Plex'],
      fontSize: size,
      fontWeight: w,
      fontVariations: [FontVariation('wght', w.value.toDouble())],
      fontFeatures: const [FontFeature.tabularFigures()],
      color: c,
      height: 1.2,
    );

Color col(String c) {
  if (!RegExp(r'^#[0-9a-f]{3,8}$', caseSensitive: false).hasMatch(c)) return const Color(0xFF888888);
  var h = c.substring(1);
  if (h.length == 3 || h.length == 4) h = h.split('').map((x) => '$x$x').join();
  if (h.length == 6) h = 'ff$h';
  if (h.length == 8 && c.length == 9) h = h.substring(6) + h.substring(0, 6); // #rrggbbaa → aarrggbb
  return Color(int.tryParse(h, radix: 16) ?? 0xFF888888);
}

String ltr(String s) => '\u200E$s\u200E';

Future<void> openUrl(String u) => launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication);

// ---------- home ----------
class Home extends ConsumerStatefulWidget {
  final User? user; // null = local preview, no cloud
  const Home({super.key, required this.user});
  @override
  ConsumerState<Home> createState() => _HomeState();
}

class _HomeState extends ConsumerState<Home> {
  late final AppLifecycleListener _life;
  final _focus = FocusNode();

  int tab = 0; // 0 = plan, 1 = body, 2 = quran; remembered locally

  @override
  void initState() {
    super.initState();
    ref.read(appProvider.notifier).boot(widget.user);
    ref.read(fitProvider.notifier).boot(widget.user);
    ref.read(quranProvider.notifier).boot(widget.user);
    SharedPreferences.getInstance().then((sp) {
      if (mounted) setState(() => tab = sp.getInt('tarteeb.tab') ?? 0);
    });
    _life = AppLifecycleListener(onResume: () {
      ref.read(appProvider.notifier).refreshToday();
      ref.read(fitProvider.notifier).refreshToday();
      ref.read(quranProvider.notifier).refreshToday();
    });
  }

  void setTab(int t) {
    setState(() => tab = t);
    SharedPreferences.getInstance().then((sp) => sp.setInt('tarteeb.tab', t));
  }

  @override
  void dispose() {
    _life.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appProvider);
    final n = ref.read(appProvider.notifier);
    final fs = ref.watch(fitProvider);
    final fn = ref.read(fitProvider.notifier);
    final qs = ref.watch(quranProvider);
    return Scaffold(
      body: Stack(children: [
        SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: CallbackShortcuts(
                bindings: {
                  const SingleActivator(LogicalKeyboardKey.arrowLeft): () => tab == 0 ? n.step(1) : fn.step(1),
                  const SingleActivator(LogicalKeyboardKey.arrowRight): () => tab == 0 ? n.step(-1) : fn.step(-1),
                },
                child: Focus(
                  focusNode: _focus,
                  autofocus: true,
                  child: s.plan == null || (tab == 1 && fs.plan == null) || (tab == 2 && qs.plan == null)
                      ? const Center(child: CircularProgressIndicator())
                      : tab == 2
                          ? CustomScrollView(key: const PageStorageKey('quran'), slivers: [
                              SliverPersistentHeader(pinned: true, delegate: QuranHeaderDelegate(qs, widget.user)),
                              SliverToBoxAdapter(child: TabSwitch(tab: tab, onChanged: setTab)),
                              SliverPadding(
                                padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                                sliver: SliverToBoxAdapter(child: QuranView(qs)),
                              ),
                            ])
                          : tab == 0
                          ? CustomScrollView(key: const PageStorageKey('plan'), slivers: [
                              SliverPersistentHeader(pinned: true, delegate: _HeaderDelegate(s, widget.user)),
                              SliverToBoxAdapter(child: TabSwitch(tab: tab, onChanged: setTab)),
                              SliverToBoxAdapter(child: Strip(s)),
                              SliverPadding(
                                padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                                sliver: SliverToBoxAdapter(child: DayView(s)),
                              ),
                            ])
                          : CustomScrollView(key: const PageStorageKey('body'), slivers: [
                              SliverPersistentHeader(pinned: true, delegate: FitHeaderDelegate(fs, widget.user)),
                              SliverToBoxAdapter(child: TabSwitch(tab: tab, onChanged: setTab)),
                              SliverToBoxAdapter(child: FitStrip(fs)),
                              SliverPadding(
                                padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                                sliver: SliverToBoxAdapter(child: FitDayView(fs)),
                              ),
                            ]),
                ),
              ),
            ),
          ),
        ),
        const ToastLayer(),
      ]),
    );
  }
}

// ---------- header ----------
class _HeaderDelegate extends SliverPersistentHeaderDelegate {
  final AppState s;
  final User? user;
  _HeaderDelegate(this.s, this.user);
  @override
  double get minExtent => 86;
  @override
  double get maxExtent => 86;
  @override
  bool shouldRebuild(covariant _HeaderDelegate o) => o.s.rev != s.rev;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    final p = Pal.ctx(context);
    final c = s.calc!;
    final r = c.tasks.where(Calc.real).toList();
    final dn = r.where(c.isDone).length;
    final pr = r.isEmpty ? 0.0 : dn / r.length;
    final late = c.lateList().length;
    final (syncC, syncT) = switch (s.sync) {
      Sync.on => (Pal.ok, 'متزامن'),
      Sync.saving => (Pal.acc, 'عم يحفظ…'),
      Sync.offline => (p.mut, 'ما في اتصال'),
      Sync.local => (p.mut, 'محلي'),
    };
    return Container(
      color: p.bg,
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
      child: Row(children: [
        SizedBox(
          width: 58,
          height: 58,
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: pr),
            duration: ms(context, 700),
            curve: ease,
            builder: (_, v, _) => CustomPaint(
              painter: RingPainter(v, p.hair, Pal.acc),
              child: Center(child: Text('${(pr * 100).round()}%', style: numS(15, FontWeight.w800, p.ink))),
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(bidi(s.plan!.title.isEmpty ? 'خطتي' : s.plan!.title),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 22, height: 1.2, fontWeight: FontWeight.w700, color: p.ink)),
            const SizedBox(height: 2),
            Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text('$dn من ${r.length}', style: TextStyle(fontSize: 13, color: p.mut)),
              if (late > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
                  decoration: BoxDecoration(color: Pal.late.withValues(alpha: .14), borderRadius: BorderRadius.circular(99)),
                  child: Text('متأخر $late', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Pal.late)),
                ),
              Row(mainAxisSize: MainAxisSize.min, children: [
                Dot(syncC),
                const SizedBox(width: 5),
                Text(syncT, style: TextStyle(fontSize: 13, color: p.mut)),
              ]),
            ]),
          ]),
        ),
        Material(
          color: p.card,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => showMenuSheet(context, user),
            child: SizedBox(width: 44, height: 44, child: Icon(Icons.more_horiz, size: 22, color: p.ink, semanticLabel: 'القائمة')),
          ),
        ),
      ]),
    );
  }
}

class Dot extends StatelessWidget {
  final Color c;
  final double size;
  const Dot(this.c, {super.key, this.size = 7});
  @override
  Widget build(BuildContext context) => Container(width: size, height: size, decoration: BoxDecoration(color: c, shape: BoxShape.circle));
}

class RingPainter extends CustomPainter {
  final double v;
  final Color track, fg;
  RingPainter(this.v, this.track, this.fg);
  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromCircle(center: size.center(Offset.zero), radius: 25 * size.width / 58);
    final pt = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6;
    canvas.drawArc(r, 0, math.pi * 2, false, pt..color = track);
    if (v > 0) canvas.drawArc(r, -math.pi / 2, math.pi * 2 * v, false, pt..color = fg..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(RingPainter o) => o.v != v || o.fg != fg || o.track != track;
}

// ---------- metro strip ----------
const _ext = 52.0; // 46 px station + 6 px gap
const _lead = 16.0;

/// The plan tab's strip: progress per day and a red dot on days with late tasks.
class Strip extends ConsumerWidget {
  final AppState s;
  const Strip(this.s, {super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = s.calc!, plan = s.plan!;
    final lateDays = c.lateList().map(c.eff).toSet();
    final perDay = <String, (int, int)>{};
    for (final t in plan.tasks) {
      if (!Calc.real(t)) continue;
      final e = c.eff(t);
      final v = perDay[e] ?? (0, 0);
      perDay[e] = (v.$1 + (c.isDone(t) ? 1 : 0), v.$2 + 1);
    }
    return MetroStrip(
      dates: plan.dates,
      sel: s.sel,
      today: s.today,
      data: (d) {
        final (dn, n) = perDay[d] ?? (0, 0);
        return (p: n == 0 ? 0.0 : dn / n, full: n > 0 && dn == n, late: lateDays.contains(d), moon: false);
      },
      onTap: (d) => ref.read(appProvider.notifier).select(d),
    );
  }
}

typedef StationData = ({double p, bool full, bool late, bool moon});

/// The metro day strip, shared by both tabs: snaps, and auto-centers on the selected day.
class MetroStrip extends StatefulWidget {
  final List<String> dates;
  final String sel, today;
  final StationData Function(String) data;
  final ValueChanged<String> onTap;
  const MetroStrip({super.key, required this.dates, required this.sel, required this.today, required this.data, required this.onTap});
  @override
  State<MetroStrip> createState() => _MetroStripState();
}

class _MetroStripState extends State<MetroStrip> {
  final ctrl = ScrollController();
  String? centered;

  @override
  void dispose() {
    ctrl.dispose();
    super.dispose();
  }

  void center(bool smooth) {
    if (!ctrl.hasClients) return;
    final i = widget.dates.indexOf(widget.sel);
    if (i < 0) return;
    final pos = ctrl.position;
    final t = (_lead + i * _ext + _ext / 2 - pos.viewportDimension / 2).clamp(0.0, pos.maxScrollExtent);
    if (smooth && !noAnim(context)) {
      ctrl.animateTo(t, duration: const Duration(milliseconds: 420), curve: ease);
    } else {
      ctrl.jumpTo(t);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (centered != widget.sel) {
      final smooth = centered != null;
      centered = widget.sel;
      WidgetsBinding.instance.addPostFrameCallback((_) => center(smooth));
    }
    final dates = widget.dates;
    return SizedBox(
      height: 86,
      child: ListView.builder(
        controller: ctrl,
        scrollDirection: Axis.horizontal,
        physics: const SnapPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: _lead),
        itemExtent: _ext,
        itemCount: dates.length,
        itemBuilder: (_, i) {
          final d = dates[i], x = widget.data(d);
          return Station(
            d: d,
            p: x.p,
            full: x.full,
            sel: d == widget.sel,
            today: d == widget.today,
            first: i == 0,
            last: i == dates.length - 1,
            late: x.late,
            moon: x.moon,
            onTap: () => widget.onTap(d),
          );
        },
      ),
    );
  }
}

class Station extends StatelessWidget {
  final String d;
  final double p;
  final bool full, sel, today, first, last, late, moon;
  final VoidCallback onTap;
  const Station({super.key, required this.d, required this.p, required this.full, required this.sel, required this.today, required this.first, required this.last, required this.late, this.moon = false, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final pal = Pal.ctx(context);
    final dt = pd(d);
    final m1 = dt.day == 1 || first;
    final lab = today ? 'اليوم' : m1 ? MON[dt.month - 1] : WDS[jsDay(dt)];
    final labC = today ? Pal.acc : m1 ? pal.ink : pal.mut;
    final ringC = full ? Pal.ok : pal.ink;
    const top = 12.0, labH = 11.0, gap = 6.0, cs = 34.0;
    const cy = top + labH + gap + cs / 2;
    return Semantics(
      button: true,
      selected: sel,
      label: fmt(d),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Stack(clipBehavior: Clip.none, children: [
          // the line
          PositionedDirectional(
            top: cy - 2,
            start: first ? _ext / 2 : 0,
            end: last ? _ext / 2 : 0,
            child: Container(height: 4, color: pal.hair),
          ),
          Positioned.fill(
            child: Column(children: [
              const SizedBox(height: top),
              SizedBox(
                height: labH,
                child: Text(lab,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.visible,
                    style: TextStyle(fontSize: 11, height: 1, color: labC, fontWeight: today || m1 ? FontWeight.w700 : FontWeight.w400)),
              ),
              const SizedBox(height: gap),
              AnimatedScale(
                scale: sel ? 1.18 : 1,
                duration: ms(context, 350),
                curve: ease,
                child: SizedBox(
                  width: cs,
                  height: cs,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: p),
                    duration: ms(context, 600),
                    curve: ease,
                    builder: (_, v, _) => CustomPaint(
                      painter: ConicPainter(v, ringC, pal.hair, sel ? (full ? Pal.ok : pal.ink) : null, pal.bg),
                      child: Center(child: Text('${dt.day}', style: numS(13, FontWeight.w700, sel ? pal.bg : pal.ink))),
                    ),
                  ),
                ),
              ),
            ]),
          ),
          if (late)
            const PositionedDirectional(top: top - 2, end: 5, child: Dot(Pal.late, size: 8)),
          if (moon)
            PositionedDirectional(top: top + labH + gap - 4, start: 3, child: CustomPaint(size: const Size(10, 10), painter: CrescentPainter(Pal.amber, pal.bg))),
        ]),
      ),
    );
  }
}

/// Small crescent: a disk with an offset disk of the background colour cut out.
class CrescentPainter extends CustomPainter {
  final Color c, bg;
  CrescentPainter(this.c, this.bg);
  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2, ctr = size.center(Offset.zero);
    final moon = Path()..addOval(Rect.fromCircle(center: ctr, radius: r));
    final cut = Path()..addOval(Rect.fromCircle(center: ctr.translate(r * .55, -r * .25), radius: r * .85));
    canvas.drawPath(Path.combine(PathOperation.difference, moon, cut), Paint()..color = c);
  }

  @override
  bool shouldRepaint(CrescentPainter o) => o.c != c || o.bg != bg;
}

class ConicPainter extends CustomPainter {
  final double p;
  final Color fg, track, bg;
  final Color? fill;
  ConicPainter(this.p, this.fg, this.track, this.fill, this.bg);
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero), r = size.width / 2;
    if (fill != null) {
      canvas.drawCircle(c, r, Paint()..color = fill!);
      return;
    }
    canvas.drawCircle(c, r, Paint()..color = track);
    if (p > 0) canvas.drawArc(Rect.fromCircle(center: c, radius: r), -math.pi / 2, math.pi * 2 * p, true, Paint()..color = fg);
    canvas.drawCircle(c, r - 4, Paint()..color = bg);
  }

  @override
  bool shouldRepaint(ConicPainter o) => o.p != p || o.fg != fg || o.fill != fill || o.bg != bg || o.track != track;
}

class SnapPhysics extends ScrollPhysics {
  const SnapPhysics({super.parent});
  @override
  SnapPhysics applyTo(ScrollPhysics? ancestor) => SnapPhysics(parent: buildParent(ancestor));

  @override
  Simulation? createBallisticSimulation(ScrollMetrics position, double velocity) {
    if (position.outOfRange) return super.createBallisticSimulation(position, velocity);
    final tol = toleranceFor(position);
    final proj = position.pixels + velocity * 0.3;
    final vp = position.viewportDimension;
    final idx = ((proj + vp / 2 - _lead - _ext / 2) / _ext).round();
    final t = (_lead + idx * _ext + _ext / 2 - vp / 2).clamp(position.minScrollExtent, position.maxScrollExtent);
    if ((t - position.pixels).abs() < tol.distance && velocity.abs() < tol.velocity) return null;
    return ScrollSpringSimulation(spring, position.pixels, t, velocity, tolerance: tol);
  }

  @override
  bool get allowImplicitScrolling => false;
}

// ---------- FLIP reorder ----------
class Flip {
  static final key = GlobalKey();
  static final pos = <String, double>{};
  static final live = <String, int>{};
  static DateTime quietUntil = DateTime(0);
}

class FlipItem extends StatefulWidget {
  final String id;
  final Widget child;
  const FlipItem({super.key, required this.id, required this.child});
  @override
  State<FlipItem> createState() => _FlipItemState();
}

class _FlipItemState extends State<FlipItem> with TickerProviderStateMixin {
  late final move = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));
  late final fade = AnimationController(vsync: this, duration: const Duration(milliseconds: 250), value: 1);
  double dy = 0;
  late String id = widget.id;

  @override
  void initState() {
    super.initState();
    Flip.live[id] = (Flip.live[id] ?? 0) + 1;
  }

  @override
  void dispose() {
    move.dispose();
    fade.dispose();
    final i = id;
    Flip.live[i] = (Flip.live[i] ?? 1) - 1;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if ((Flip.live[i] ?? 0) <= 0) {
        Flip.live.remove(i);
        Flip.pos.remove(i);
      }
    });
    super.dispose();
  }

  double get visual => dy * (1 - ease.transform(move.value));

  void measure() {
    if (!mounted) return;
    final box = context.findRenderObject() as RenderBox?;
    final root = Flip.key.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || root == null || !box.attached || !root.attached) return;
    final y = box.localToGlobal(Offset.zero, ancestor: root).dy;
    final prev = Flip.pos[id];
    Flip.pos[id] = y;
    if (noAnim(context) || DateTime.now().isBefore(Flip.quietUntil)) return;
    if (prev == null) {
      fade.forward(from: 0);
    } else if ((prev - y).abs() > 1) {
      dy = prev + visual - y;
      move.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    SchedulerBinding.instance.addPostFrameCallback((_) => measure());
    return AnimatedBuilder(
      animation: Listenable.merge([move, fade]),
      builder: (_, child) => Transform.translate(offset: Offset(0, visual), child: Opacity(opacity: fade.value, child: child)),
      child: widget.child,
    );
  }
}

// ---------- the day ----------
class DayView extends ConsumerStatefulWidget {
  final AppState s;
  const DayView(this.s, {super.key});
  @override
  ConsumerState<DayView> createState() => _DayViewState();
}

class _DayViewState extends ConsumerState<DayView> with SingleTickerProviderStateMixin {
  late final slide = AnimationController(vsync: this, duration: const Duration(milliseconds: 320), value: 1);
  late String sel = widget.s.sel;
  int dir = 0;
  bool? sugOpen;

  @override
  void didUpdateWidget(DayView old) {
    super.didUpdateWidget(old);
    if (widget.s.sel != sel) {
      sel = widget.s.sel;
      dir = widget.s.dir == 0 ? 1 : widget.s.dir;
      sugOpen = null;
      Flip.pos.clear();
      Flip.quietUntil = DateTime.now().add(const Duration(milliseconds: 150));
      if (!noAnim(context)) slide.forward(from: 0);
    }
  }

  @override
  void dispose() {
    slide.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s, c = s.calc!, plan = s.plan!, p = Pal.ctx(context);
    final n = ref.read(appProvider.notifier);
    final d = s.sel, today = s.today;
    final all = plan.tasks.where((t) => c.eff(t) == d).toList();
    final r = all.where(Calc.real).toList(), fx = all.where((t) => t.f).toList();
    final todo = ssort(r.where((t) => !c.isDone(t)), (Task a, Task b) {
      final h = (a.h ? 1 : 0) - (b.h ? 1 : 0);
      return h != 0 ? h : (a.p != 0 ? a.p : 9) - (b.p != 0 ? b.p : 9);
    });
    final dn = r.where(c.isDone).toList();
    final late = d == today ? ssort(c.lateList(), (Task a, Task b) => sc(c.eff(a), c.eff(b))) : <Task>[];
    final pr = r.isEmpty ? 0.0 : dn.length / r.length;
    final full = r.isNotEmpty && todo.isEmpty;
    final ld = c.loadOf(d), cp = c.capOf(d);
    final sug = d == today ? c.suggestions() : <Task>[];
    final note = plan.noteOf(d);
    final shS = TextStyle(fontSize: 13, color: p.mut, fontWeight: FontWeight.w600);

    // My own items (part 3): never counted in dn/r, never late. A group named like a plan
    // category also holds that day's plan tasks of the category (they keep their behaviour).
    final mine = s.prog.customOf(d);
    final myTasks = mine.where((x) => x.isTask).toList(), myFixed = mine.where((x) => !x.isTask).toList();
    final tGroups = {for (final x in myTasks) ?x.group}.toList(), fGroups = {for (final x in myFixed) ?x.group}.toList();
    bool inG(Task t, List<String> gs) => gs.contains(plan.catOf(t.c).$1);
    bool cDone(CItem x) => s.prog.done.containsKey(x.id);
    List<CItem> undoneFirst(Iterable<CItem> xs) => ssort(xs, (CItem a, CItem b) => (cDone(a) ? 1 : 0) - (cDone(b) ? 1 : 0));
    final todoU = todo.where((t) => !inG(t, tGroups)).toList(), dnU = dn.where((t) => !inG(t, tGroups)).toList();
    final fxU = fx.where((t) => !inG(t, fGroups)).toList();
    final myLoose = undoneFirst(myTasks.where((x) => x.group == null));
    Widget gap(List<Widget> ws) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < ws.length; i++) Padding(padding: EdgeInsets.only(top: i == 0 ? 0 : 8), child: ws[i]),
        ]);
    Widget taskGroup(String g) {
      final pt = ssort(r.where((t) => plan.catOf(t.c).$1 == g), (Task a, Task b) => (c.isDone(a) ? 1 : 0) - (c.isDone(b) ? 1 : 0));
      final ct = undoneFirst(myTasks.where((x) => x.group == g));
      return GroupCard(
        key: ValueKey('gt$g'),
        keyName: 'tasks:$g',
        title: g,
        done: pt.where(c.isDone).length + ct.where(cDone).length,
        total: pt.length + ct.length,
        child: gap([
          for (final t in pt) TaskCard(t: t, mode: '', s: s),
          for (final x in ct) CustomTaskCard(d: d, x: x, done: cDone(x)),
        ]),
      );
    }

    List<Widget> chips(Iterable<Task> pf, Iterable<CItem> cf) {
      final sorted = sortFixed(cf);
      return [
        for (final x in sorted.where((x) => x.time != null)) CustomChip(d: d, x: x, done: cDone(x)),
        for (final t in pf) FixedChip(t: t, done: c.isDone(t)),
        for (final x in sorted.where((x) => x.time == null)) CustomChip(d: d, x: x, done: cDone(x)),
      ];
    }

    Widget fixedGroup(String g) {
      final pf = fx.where((t) => plan.catOf(t.c).$1 == g).toList(), cf = myFixed.where((x) => x.group == g).toList();
      return GroupCard(
        key: ValueKey('gf$g'),
        keyName: 'fixed:$g',
        title: g,
        done: pf.where(c.isDone).length + cf.where(cDone).length,
        total: pf.length + cf.length,
        child: Wrap(spacing: 8, runSpacing: 8, children: chips(pf, cf)),
      );
    }

    Widget list(List<Task> ts, [String mode = '']) => Column(children: [
          for (var i = 0; i < ts.length; i++)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
              child: FlipItem(key: ValueKey('f${ts[i].id}'), id: ts[i].id, child: TaskCard(t: ts[i], mode: mode, s: s)),
            ),
        ]);

    final body = Column(key: Flip.key, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Expanded(
            child: Wrap(spacing: 10, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(fmt(d), style: TextStyle(fontSize: 26, height: 1.15, fontWeight: FontWeight.w700, color: p.ink)),
              if (note.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
                  decoration: BoxDecoration(border: Border.all(color: p.hair), borderRadius: BorderRadius.circular(99)),
                  child: Text(bidi(note), style: TextStyle(fontSize: 13, color: p.mut)),
                ),
            ]),
          ),
          Text('${dn.length}/${r.length}', style: numS(15, FontWeight.w700, p.mut)),
          const SizedBox(width: 6),
          Tooltip(
            message: 'ضيف شي لهاليوم',
            child: Material(
              color: p.card,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => showCustomSheet(context, d),
                child: SizedBox(width: 40, height: 40, child: Center(child: Text('+', style: TextStyle(fontSize: 22, height: 1, color: p.ink, fontWeight: FontWeight.w600)))),
              ),
            ),
          ),
        ]),
      ),
      Text.rich(
        TextSpan(style: TextStyle(fontSize: 13, color: p.mut), children: [
          TextSpan(text: '${d == today ? 'اليوم' : 'هاليوم'}: شغل مركّز ≈ '),
          TextSpan(text: jsNum((ld / 6).round() / 10), style: numS(13, FontWeight.w500, p.mut)),
          const TextSpan(text: ' ساعة من '),
          TextSpan(text: jsNum((cp / 6).round() / 10), style: numS(13, FontWeight.w500, p.mut)),
          const TextSpan(text: ' متاحة'),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 18),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(9),
          child: Container(
            height: 6,
            color: p.hair,
            alignment: AlignmentDirectional.centerStart,
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: pr),
              duration: ms(context, 600),
              curve: ease,
              builder: (_, v, _) => FractionallySizedBox(
                widthFactor: v.clamp(0, 1),
                child: Container(decoration: BoxDecoration(color: full ? Pal.ok : p.ink, borderRadius: BorderRadius.circular(9))),
              ),
            ),
          ),
        ),
      ),
      if (full) Cheer(key: ValueKey('cheer$d')),
      if (late.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 0, 2, 8),
              child: Row(children: [
                const Dot(Pal.late),
                const SizedBox(width: 8),
                Expanded(child: Text('متأخر من أيام سابقة (${late.length})', style: shS.copyWith(color: Pal.late))),
                Pill(
                  'رتّب المتأخر',
                  bg: Pal.late,
                  fg: Colors.white,
                  onTap: () => showRebalance(context),
                ),
              ]),
            ),
            list(late, 'late'),
          ]),
        ),
      if (tGroups.isNotEmpty || todoU.isNotEmpty || myLoose.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: gap([
            for (final g in tGroups) taskGroup(g),
            if (todoU.isNotEmpty) list(todoU),
            for (final x in myLoose) CustomTaskCard(key: ValueKey('ct${x.id}'), d: d, x: x, done: cDone(x)),
          ]),
        )
      else if (r.isEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: EmptyBox('ما في مهام بهاليوم', 'استمتع بوقتك، أو شوف الأيام الجاية'),
        ),
      if (sug.isNotEmpty)
        Coll(
          title: 'عندك وقت زيادة؟ مهام جاية (${sug.length})',
          open: sugOpen ?? full,
          onToggle: (v) => setState(() => sugOpen = v),
          child: list(sug, 'pull'),
        ),
      if (dnU.isNotEmpty)
        Coll(
          title: 'خلصت (${dnU.length})',
          open: s.openDone,
          onToggle: n.setOpenDone,
          child: list(dnU),
        ),
      if (fx.isNotEmpty || myFixed.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 0, 2, 8),
              child: Text(fx.isEmpty ? 'الثوابت' : 'الثوابت · ${fx.where(c.isDone).length}/${fx.length}', style: shS),
            ),
            gap([
              for (final g in fGroups) fixedGroup(g),
              if (fxU.isNotEmpty || myFixed.any((x) => x.group == null))
                Wrap(spacing: 8, runSpacing: 8, children: chips(fxU, myFixed.where((x) => x.group == null))),
            ]),
          ]),
        ),
    ]);

    return AnimatedBuilder(
      animation: slide,
      builder: (_, child) {
        final v = ease.transform(slide.value);
        return Opacity(opacity: v, child: Transform.translate(offset: Offset(dir * -18 * (1 - v), 0), child: child));
      },
      child: body,
    );
  }
}

class Pill extends StatelessWidget {
  final String text;
  final Color bg, fg;
  final VoidCallback onTap;
  const Pill(this.text, {super.key, required this.bg, required this.fg, required this.onTap});
  @override
  Widget build(BuildContext context) => Material(
        color: bg,
        borderRadius: BorderRadius.circular(99),
        child: InkWell(
          borderRadius: BorderRadius.circular(99),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 36),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.center,
            child: Text(text, style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 13)),
          ),
        ),
      );
}

class EmptyBox extends StatelessWidget {
  final String title, sub;
  const EmptyBox(this.title, this.sub, {super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.ctx(context);
    return CustomPaint(
      painter: DashedRRect(p.hair),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 28),
        child: Column(children: [
          Text(title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: p.ink)),
          const SizedBox(height: 6),
          Text(sub, textAlign: TextAlign.center, style: TextStyle(color: p.mut)),
        ]),
      ),
    );
  }
}

class DashedRRect extends CustomPainter {
  final Color c;
  DashedRRect(this.c);
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(18)));
    final paint = Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final m in path.computeMetrics()) {
      for (double d = 0; d < m.length; d += 9) {
        canvas.drawPath(m.extractPath(d, d + 5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(DashedRRect o) => o.c != c;
}

class Cheer extends StatelessWidget {
  const Cheer({super.key});
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: ms(context, 500),
        curve: ease,
        builder: (_, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 8 * (1 - v)), child: child)),
        child: Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(color: Pal.ok.withValues(alpha: .12), borderRadius: BorderRadius.circular(16)),
          child: const Text('✓ خلّصت كل مهام هاليوم. يعطيك العافية', style: TextStyle(color: Pal.ok, fontWeight: FontWeight.w600)),
        ),
      );
}

class Coll extends StatelessWidget {
  final String title;
  final bool open;
  final ValueChanged<bool> onToggle;
  final Widget child;
  const Coll({super.key, required this.title, required this.open, required this.onToggle, required this.child});
  @override
  Widget build(BuildContext context) {
    final p = Pal.ctx(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onToggle(!open),
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.fromLTRB(2, 0, 2, 8),
            alignment: AlignmentDirectional.centerStart,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(title, style: TextStyle(fontSize: 13, color: p.mut, fontWeight: FontWeight.w600)),
              const SizedBox(width: 6),
              AnimatedRotation(
                turns: open ? -.25 : 0,
                duration: ms(context, 250),
                child: Text('‹', style: TextStyle(fontSize: 15, color: p.mut, fontWeight: FontWeight.w600)),
              ),
            ]),
          ),
        ),
        if (open) child,
      ]),
    );
  }
}

class FixedChip extends ConsumerWidget {
  final Task t;
  final bool done;
  const FixedChip({super.key, required this.t, required this.done});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = Pal.ctx(context);
    final d = ms(context, 250);
    return Semantics(
      button: true,
      toggled: done,
      child: GestureDetector(
        onTap: () => ref.read(appProvider.notifier).act('tog', t.id),
        child: AnimatedContainer(
          duration: d,
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsetsDirectional.fromSTEB(12, 6, 14, 6),
          decoration: BoxDecoration(color: done ? p.card : Colors.transparent, border: Border.all(color: p.hair), borderRadius: BorderRadius.circular(99)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            AnimatedContainer(
              duration: d,
              width: 16,
              height: 16,
              decoration: BoxDecoration(shape: BoxShape.circle, color: done ? Pal.ok : Colors.transparent, border: Border.all(color: done ? Pal.ok : p.mut, width: 2)),
            ),
            const SizedBox(width: 8),
            Flexible(child: AnimatedDefaultTextStyle(duration: d, style: TextStyle(fontFamily: 'Plex', fontSize: 14, color: done ? p.mut : p.ink), child: Text(bidi(t.t)))),
          ]),
        ),
      ),
    );
  }
}

// ---------- task card ----------
class TaskCard extends ConsumerWidget {
  final Task t;
  final String mode; // '', 'late', 'pull'
  final AppState s;
  const TaskCard({super.key, required this.t, required this.mode, required this.s});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = Pal.ctx(context), c = s.calc!, plan = s.plan!;
    final n = ref.read(appProvider.notifier);
    final (cn, cc) = plan.catOf(t.c);
    final lk = plan.linkOf(t);
    final mv = s.prog.moved[t.id];
    final done = c.isDone(t);
    final sub = mode == 'late'
        ? 'من ${fmtS(c.eff(t))}'
        : mode == 'pull'
            ? 'مخططة ${fmtS(c.eff(t))}'
            : mv != null
                ? 'مؤجلة من ${fmtS(t.d)}'
                : '';
    final metaS = TextStyle(fontSize: 13, color: p.mut);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => showDetail(context, t.id),
      child: Container(
        padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 14, 12),
        decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(16)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 1), child: Check(id: t.id, done: done, color: col(cc), onTap: () => n.act('tog', t.id))),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: AnimatedDefaultTextStyle(
                    duration: ms(context, 300),
                    style: TextStyle(
                      fontFamily: 'Plex',
                      fontSize: 16,
                      height: 1.55,
                      color: done ? p.mut : p.ink,
                      decoration: done ? TextDecoration.lineThrough : TextDecoration.none,
                      decorationColor: p.mut.withValues(alpha: .6),
                    ),
                    child: Text(bidi(t.t)),
                  ),
                ),
                const SizedBox(width: 12),
                Padding(padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2), child: Text('‹', style: TextStyle(color: p.mut, fontSize: 20, height: 1))),
              ]),
              const SizedBox(height: 4),
              Wrap(spacing: 10, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Dot(col(cc)),
                  const SizedBox(width: 5),
                  Text(bidi(cn), style: TextStyle(fontSize: 13, color: p.ink, fontWeight: FontWeight.w500)),
                ]),
                if (t.p != 0 && t.p < 3 && !t.h)
                  Text(PRI[t.p]!, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: t.p == 1 ? Pal.late : Pal.amber)),
                if (t.h)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(border: Border.all(color: p.hair), borderRadius: BorderRadius.circular(99)),
                    child: Text('يومي', style: TextStyle(fontSize: 12, color: p.mut)),
                  ),
                if (t.m != 0) Text.rich(TextSpan(children: [TextSpan(text: '≈ ${t.m} ', style: numS(13, FontWeight.w500, p.mut)), TextSpan(text: 'د', style: metaS)])),
                if (sub.isNotEmpty) Text(sub, style: metaS),
                if (lk != null) LinkText(lk.$1, lk.$2),
              ]),
              if (mode == 'pull')
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Material(
                    color: p.bg,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: p.hair)),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => n.act('today', t.id),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        child: Text('اعملها اليوم', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.ink)),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class LinkText extends StatelessWidget {
  final String label, url;
  const LinkText(this.label, this.url, {super.key});
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () => openUrl(url),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(ltr('$label ↗'), style: const TextStyle(fontSize: 13, color: Pal.acc, fontWeight: FontWeight.w600)),
        ),
      );
}

/// The round check: draws in, then pops.
class Check extends StatefulWidget {
  final String id;
  final bool done;
  final Color color;
  final VoidCallback onTap;
  const Check({super.key, required this.id, required this.done, required this.color, required this.onTap});
  @override
  State<Check> createState() => _CheckState();
}

class _CheckState extends State<Check> with TickerProviderStateMixin {
  late final draw = AnimationController(vsync: this, duration: const Duration(milliseconds: 350));
  late final pop = AnimationController(vsync: this, duration: const Duration(milliseconds: 450));
  bool down = false;

  bool get justTicked => popId == widget.id && DateTime.now().difference(popAt).inMilliseconds < 900;

  @override
  void initState() {
    super.initState();
    if (widget.done && justTicked) {
      popId = null;
      WidgetsBinding.instance.addPostFrameCallback((_) => _tick());
    } else {
      draw.value = widget.done ? 1 : 0;
    }
  }

  void _tick() {
    if (!mounted) return;
    if (noAnim(context)) {
      draw.value = 1;
      return;
    }
    draw.forward(from: 0);
    pop.forward(from: 0);
  }

  @override
  void didUpdateWidget(Check old) {
    super.didUpdateWidget(old);
    if (old.done != widget.done) {
      if (widget.done) {
        popId = null;
        _tick();
      } else {
        draw.value = 0;
      }
    }
  }

  @override
  void dispose() {
    draw.dispose();
    pop.dispose();
    super.dispose();
  }

  double _popScale(double v) {
    // keyframes: 40% → 1.25, 100% → 1
    if (v <= 0 || v >= 1) return 1;
    return v < .4 ? 1 + .25 * ease.transform(v / .4) : 1.25 - .25 * ease.transform((v - .4) / .6);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      toggled: widget.done,
      label: 'تم',
      child: GestureDetector(
        onTapDown: (_) => setState(() => down = true),
        onTapCancel: () => setState(() => down = false),
        onTapUp: (_) => setState(() => down = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: down ? .88 : 1,
          duration: ms(context, 200),
          curve: ease,
          child: AnimatedBuilder(
            animation: Listenable.merge([draw, pop]),
            builder: (_, _) => Transform.scale(
              scale: _popScale(pop.value),
              child: AnimatedContainer(
                duration: ms(context, 250),
                curve: ease,
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.done ? widget.color : Colors.transparent,
                  border: Border.all(color: widget.color, width: 2.5),
                ),
                child: CustomPaint(painter: TickPainter(ease.transform(draw.value))),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class TickPainter extends CustomPainter {
  final double v;
  TickPainter(this.v);
  @override
  void paint(Canvas canvas, Size size) {
    if (v <= 0) return;
    final s = 16 / 24, o = (size.width - 16) / 2;
    final path = Path()
      ..moveTo(o + 5 * s, o + 12.5 * s)
      ..lineTo(o + 9.5 * s, o + 17 * s)
      ..lineTo(o + 19 * s, o + 7.5 * s);
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final m in path.computeMetrics()) {
      canvas.drawPath(m.extractPath(0, m.length * v), paint);
    }
  }

  @override
  bool shouldRepaint(TickPainter o) => o.v != v;
}

// ---------- sheets ----------
Future<T?> openSheet<T>(BuildContext context, WidgetBuilder body, {WidgetBuilder? actions}) {
  final p = Pal.ctx(context);
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: p.bg,
    barrierColor: Colors.black.withValues(alpha: .35),
    constraints: const BoxConstraints(maxWidth: 640),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (ctx) {
      // Rule 1: the sheet sits above the keyboard, its body scrolls, and the
      // focused field is scrolled into view (EditableText does that once the
      // scroll view has the reduced height).
      final mq = MediaQuery.of(ctx);
      final kb = MediaQuery.viewInsetsOf(ctx).bottom;
      final maxH = math.min(mq.size.height * .88, mq.size.height - kb - mq.padding.top - 12);
      return Padding(
        padding: EdgeInsets.only(bottom: kb),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: math.max(maxH, 160)),
          child: Padding(
            padding: EdgeInsets.fromLTRB(18, 10, 18, kb > 0 ? 12 : 22 + mq.padding.bottom),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Center(child: Container(width: 40, height: 5, margin: const EdgeInsets.only(bottom: 12), decoration: BoxDecoration(color: p.hair, borderRadius: BorderRadius.circular(9)))),
              Flexible(
                child: SingleChildScrollView(
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
                  child: body(ctx),
                ),
              ),
              if (actions != null) Padding(padding: const EdgeInsets.only(top: 12), child: actions(ctx)),
            ]),
          ),
        ),
      );
    },
  );
}

TextStyle h3(Pal p) => TextStyle(fontSize: 20, height: 1.4, fontWeight: FontWeight.w700, color: p.ink);
TextStyle hint(Pal p) => TextStyle(fontSize: 14, color: p.mut, height: 1.5);

class ActBtn extends StatelessWidget {
  final String text;
  final bool pri;
  final VoidCallback onTap;
  const ActBtn(this.text, {super.key, this.pri = false, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final p = Pal.ctx(context);
    return Material(
      color: pri ? p.ink : Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: pri ? p.ink : p.hair)),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Text(text, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: pri ? p.bg : p.ink)),
        ),
      ),
    );
  }
}

class ChipBox extends StatelessWidget {
  final Widget child;
  const ChipBox(this.child, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(color: Pal.ctx(context).card, borderRadius: BorderRadius.circular(99)),
        child: DefaultTextStyle.merge(style: const TextStyle(fontSize: 13), child: child),
      );
}

void showDetail(BuildContext context, String id) {
  openSheet(
    context,
    (ctx) => Consumer(builder: (ctx, ref, _) {
      final s = ref.watch(appProvider), c = s.calc!, plan = s.plan!, p = Pal.ctx(ctx);
      final t = plan.byId[id];
      if (t == null) return const SizedBox();
      final (cn, cc) = plan.catOf(t.c);
      final lk = plan.linkOf(t), e = c.eff(t), mv = s.prog.moved[t.id];
      final tr = t.k.isNotEmpty ? plan.track[t.k] : null;
      final det = '${plan.det[t.dk] ?? ''}';
      // SelectionArea: long-press (Android) or drag (web) to select and copy any part.
      return SelectionArea(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(bidi(t.t), style: h3(p)),
        const SizedBox(height: 6),
        Text('${fmt(e)}${mv != null ? ' · مؤجلة من ${fmtS(t.d)}' : ''} · رقم المهمة ${ltr(t.id)}', style: hint(p)),
        const SizedBox(height: 14),
        Wrap(spacing: 6, runSpacing: 6, children: [
          ChipBox(Row(mainAxisSize: MainAxisSize.min, children: [Dot(col(cc)), const SizedBox(width: 6), Text(bidi(cn))])),
          if (t.p != 0 && !t.f && !t.h && PRI[t.p] != null) ChipBox(Text(PRI[t.p]!)),
          if (t.h) const ChipBox(Text('عادة يومية')),
          if (t.f) const ChipBox(Text('ثابت')),
          if (t.m != 0) ChipBox(Text('≈ ${t.m} دقيقة')),
          if (tr != null) ChipBox(Text('${tr.indexOf(t) + 1} من ${tr.length} · خلص ${tr.where(c.isDone).length}')),
          if (t.due.isNotEmpty) ChipBox(Text('قبل ${fmtS(t.due)}')),
        ]),
        const SizedBox(height: 12),
        if (lk != null) LinkText(lk.$1, lk.$2),
        if (det.isNotEmpty) MdView(det) else Text('ما في تفاصيل إضافية لهالمهمة.', style: hint(p)),
      ]));
    }),
    actions: (ctx) => Consumer(builder: (ctx, ref, _) {
      final s = ref.watch(appProvider), c = s.calc!;
      final n = ref.read(appProvider.notifier);
      final t = s.plan!.byId[id];
      if (t == null) return const SizedBox();
      final done = c.isDone(t), e = c.eff(t), mv = s.prog.moved[t.id];
      void go(String a) {
        Navigator.of(ctx).pop();
        n.act(a, id);
      }

      return Wrap(spacing: 8, runSpacing: 8, children: [
        ActBtn(done ? 'رجّعها مو منجزة' : '✓ تم', pri: true, onTap: () => n.act('tog', id)),
        if (!t.f && !done && e != s.today) ActBtn('اعملها اليوم', onTap: () => go('today')),
        if (!t.f && !done) ActBtn('أجّلها لبكرا', onTap: () => go('tmr')),
        if (mv != null) ActBtn('رجّعها لموعدها', onTap: () => go('back')),
        ActBtn('نسخ لـClaude', onTap: () => n.copyTask(t)),
        ActBtn('نسخ النص', onTap: () {
          final plan = s.plan!;
          n.copyText(detailPlainText(t.t, '${plan.det[t.dk] ?? ''}', plan.linkOf(t)?.$2), 'انسخ النص');
        }),
      ]);
    }),
  );
}

class MdView extends StatelessWidget {
  final String src;
  const MdView(this.src, {super.key});

  InlineSpan _inl(List<MdInline> xs, Pal p) => TextSpan(children: [
        for (final x in xs)
          if (x.href != null)
            WidgetSpan(
              alignment: PlaceholderAlignment.baseline,
              baseline: TextBaseline.alphabetic,
              child: GestureDetector(
                onTap: () => openUrl(x.href!),
                child: Text(ltr(bidi(x.text)), style: const TextStyle(fontSize: 15, height: 1.75, color: Pal.acc, fontWeight: FontWeight.w600)),
              ),
            )
          else if (x.code)
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(6)),
                child: Text(x.text, textDirection: TextDirection.ltr, style: TextStyle(fontFamily: 'monospace', fontFamilyFallback: const ['Consolas', 'Courier New'], fontSize: 13, color: p.ink)),
              ),
            )
          else
            TextSpan(text: bidi(x.text), style: x.bold ? const TextStyle(fontWeight: FontWeight.w700) : null),
      ]);

  @override
  Widget build(BuildContext context) {
    final p = Pal.ctx(context);
    final base = TextStyle(fontSize: 15, height: 1.75, color: p.ink);
    final out = <Widget>[];
    for (final b in md(src)) {
      switch (b.kind) {
        case MdKind.h:
          out.add(Padding(padding: const EdgeInsets.only(top: 16, bottom: 6), child: Text.rich(_inl(b.items[0], p), style: base.copyWith(fontWeight: FontWeight.w700))));
        case MdKind.p:
          out.add(Padding(padding: const EdgeInsets.only(bottom: 8), child: Text.rich(_inl(b.items[0], p), style: base)));
        case MdKind.ul:
        case MdKind.ol:
          out.add(Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (var i = 0; i < b.items.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(width: 22, child: Text(b.kind == MdKind.ul ? '•' : '${i + 1}.', style: base, textAlign: TextAlign.center)),
                    Expanded(child: Text.rich(_inl(b.items[i], p), style: base)),
                  ]),
                ),
            ]),
          ));
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: out);
  }
}

void showRebalance(BuildContext context) {
  final container = ProviderScope.containerOf(context, listen: false);
  final s = container.read(appProvider), c = s.calc!, plan = s.plan!;
  final mv = c.rebalance();
  final end = plan.dates.last;
  final lateIds = c.lateList().map((t) => t.id).toSet();
  final groups = <String, List<RMove>>{};
  for (final m in mv) {
    groups.putIfAbsent(m.t.k.isNotEmpty ? m.t.k : m.t.id, () => []).add(m);
  }
  String when(String d) => d.compareTo(end) > 0 ? 'بعد نهاية الخطة' : fmtS(d);
  openSheet(
    context,
    (ctx) {
      final p = Pal.ctx(ctx);
      final small = TextStyle(fontSize: 14, color: p.mut, height: 1.5);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('ترتيب المتأخر', style: h3(p)),
        const SizedBox(height: 6),
        Text('التوزيع حسب وقت كل يوم وترتيب كل مسار ومواعيده: المسارات المتسلسلة بتتأخر خطوة بدون ما يتكسر ترتيبها، ويلي إلها موعد بتنضغط قبل الموعد. المهام اليومية ما بتتراكم.',
            style: hint(p)),
        const SizedBox(height: 14),
        if (mv.isEmpty) Text('ما في شي بدو ترتيب.', style: hint(p)),
        for (final g in groups.values)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(14)),
            child: Builder(builder: (_) {
              final f = g.first;
              final b = TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.ink);
              if (f.t.k.isEmpty) {
                return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(bidi(f.t.t), style: b),
                  Text('${fmtS(f.from)} ← ${when(f.to)} · ${f.why}', style: small),
                ]);
              }
              final lt = g.where((m) => lateIds.contains(m.t.id)).toList();
              final warn = g.where((m) => m.warn).length;
              final cn = plan.catOf(f.t.c).$1;
              final last = g.reduce((a, b) => b.to.compareTo(a.to) > 0 ? b : a);
              return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(bidi('$cn: ${lt.length} متأخرة، و${g.length - lt.length} من الجاي بيتعدل موعدها'), style: b),
                if (lt.isNotEmpty) Text(lt.map((m) => '${bidi(m.t.t)} ← ${when(m.to)}').join('\n'), style: small),
                Text('${f.why} · آخر مهمة بالمسار: ${when(last.to)}', style: small),
                if (warn > 0) Text('$warn مهمة بعد موعدها المطلوب، فكّر تعطي هالمسار وقت زيادة', style: small.copyWith(color: Pal.late)),
              ]);
            }),
          ),
      ]);
    },
    actions: (ctx) => Wrap(spacing: 8, runSpacing: 8, children: [
      if (mv.isNotEmpty)
        ActBtn('طبّق التوزيع', pri: true, onTap: () {
          Navigator.of(ctx).pop();
          container.read(appProvider.notifier).applyRebalance(mv);
        }),
      ActBtn('إلغاء', onTap: () => Navigator.of(ctx).pop()),
    ]),
  );
}

void showMenuSheet(BuildContext context, User? user) {
  final container = ProviderScope.containerOf(context, listen: false);
  final n = container.read(appProvider.notifier);
  final s = container.read(appProvider);
  final plan = s.plan;
  openSheet(context, (ctx) {
    final p = Pal.ctx(ctx);
    Widget opt(String ic, String title, String sub, Future<void> Function() f) => InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            Navigator.of(ctx).pop();
            f();
          },
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(12)),
                child: Text(ic, style: TextStyle(fontWeight: FontWeight.w800, color: p.ink, fontSize: 16)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: TextStyle(fontSize: 16, color: p.ink)),
                  Text(sub, style: TextStyle(fontSize: 13, color: p.mut, height: 1.4)),
                ]),
              ),
            ]),
          ),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('الخطة والملفات', style: h3(p)),
      const SizedBox(height: 6),
      Text(plan != null ? bidi('${plan.title.isEmpty ? plan.id : plan.title} · ${plan.tasks.length} مهمة · ${plan.dates.length} يوم') : 'ما في خطة بعد', style: hint(p)),
      const SizedBox(height: 14),
      opt('↓', 'استيراد ملف خطة', 'ملف JSON بيبعتلك ياه Claude. بيستبدل الخطة وبيحافظ على يلي علّمته', n.importPlan),
      opt('⇣', 'استيراد تقدّم', 'ملف التصدير من نسخة الـHTML أو من هون. بيدمج يلي خلص ويلي تأجّل', n.importProgress),
      opt('♥', 'استيراد خطة التمارين', 'ملف JSON لخطة الجسم. إذا نفس الرقم، بيحافظ على كل يلي سجّلته', container.read(fitProvider.notifier).importPlan),
      opt('↑', 'تصدير تقدّمي', 'ملف فيه يلي خلص ويلي تأجّل، لتبعته لـClaude', n.exportProgress),
      opt('⧉', 'نسخ ملخص المتأخر', 'نص جاهز تلصقه بمحادثة جديدة لنخطط المرحلة الجاية', n.copyLateSummary),
      opt('⎋', 'تسجيل الخروج', ltr(user?.email ?? ''), n.signOut),
    ]);
  });
}

// ---------- toast ----------
class ToastLayer extends StatefulWidget {
  const ToastLayer({super.key});
  @override
  State<ToastLayer> createState() => _ToastLayerState();
}

class _ToastLayerState extends State<ToastLayer> {
  String msg = '';
  bool on = false;
  Timer? t;

  @override
  void initState() {
    super.initState();
    toastBus.addListener(_show);
  }

  void _show() {
    t?.cancel();
    setState(() {
      msg = toastBus.value.$1;
      on = true;
    });
    t = Timer(const Duration(milliseconds: 2600), () {
      if (mounted) setState(() => on = false);
    });
  }

  @override
  void dispose() {
    toastBus.removeListener(_show);
    t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.ctx(context);
    final d = ms(context, 300);
    return Positioned(
      left: 16,
      right: 16,
      bottom: 24 + MediaQuery.paddingOf(context).bottom,
      child: IgnorePointer(
        child: Center(
          child: AnimatedSlide(
            offset: on ? Offset.zero : const Offset(0, .3),
            duration: d,
            curve: ease,
            child: AnimatedOpacity(
              opacity: on ? 1 : 0,
              duration: d,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 420),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(color: p.ink, borderRadius: BorderRadius.circular(14)),
                child: Text(bidi(msg), textAlign: TextAlign.center, style: TextStyle(color: p.bg, fontSize: 15)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
