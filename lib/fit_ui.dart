import 'dart:math' as math;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'ai.dart';
import 'fit_logic.dart';
import 'fit_store.dart';
import 'logic.dart';
import 'store.dart';
import 'ui.dart';

String levDate(String d) {
  final x = pd(d);
  return '${x.day} ${LMON[x.month - 1]}';
}

// ---------- tab switch ----------
class TabSwitch extends StatelessWidget {
  final int tab;
  final ValueChanged<int> onChanged;
  const TabSwitch({super.key, required this.tab, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    final p = Pal.ctx(context);
    Widget seg(int i, String t) => Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onChanged(i),
            child: AnimatedContainer(
              duration: ms(context, 250),
              curve: ease,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: tab == i ? p.ink : Colors.transparent, borderRadius: BorderRadius.circular(99)),
              child: Text(t, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: tab == i ? p.bg : p.mut)),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(99)),
        child: Row(children: [seg(0, 'الخطة'), seg(1, 'الجسم'), seg(2, 'القرآن')]),
      ),
    );
  }
}

// ---------- header ----------
class FitHeaderDelegate extends SliverPersistentHeaderDelegate {
  final FitState s;
  final User? user;
  FitHeaderDelegate(this.s, this.user);
  @override
  double get minExtent => 86;
  @override
  double get maxExtent => 86;
  @override
  bool shouldRebuild(covariant FitHeaderDelegate o) => o.s.rev != s.rev;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    final p = Pal.ctx(context), plan = s.plan!, c = s.calc!;
    final inRange = s.today.compareTo(plan.start) >= 0 && s.today.compareTo(plan.end) <= 0;
    final sc = inRange ? c.score(s.today) : 0;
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
            tween: Tween(end: sc / 3),
            duration: ms(context, 700),
            curve: ease,
            builder: (_, v, _) => CustomPaint(
              painter: RingPainter(v, p.hair, Pal.ok),
              child: Center(child: Text(inRange ? '$sc/3' : '—', style: numS(15, FontWeight.w800, p.ink))),
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(bidi(plan.title), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 22, height: 1.2, fontWeight: FontWeight.w700, color: p.ink)),
            const SizedBox(height: 2),
            Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(inRange ? 'نقاط اليوم $sc من 3' : s.today.compareTo(plan.start) < 0 ? 'بتبلش ${levDate(plan.start)}' : 'خلصت الخطة',
                  style: TextStyle(fontSize: 13, color: p.mut)),
              Row(mainAxisSize: MainAxisSize.min, children: [Dot(syncC), const SizedBox(width: 5), Text(syncT, style: TextStyle(fontSize: 13, color: p.mut))]),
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

// ---------- strip ----------
class FitStrip extends ConsumerWidget {
  final FitState s;
  const FitStrip(this.s, {super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = s.calc!, plan = s.plan!;
    return MetroStrip(
      dates: plan.dates,
      sel: s.sel,
      today: s.today,
      data: (d) {
        final sc = d.compareTo(s.today) <= 0 || c.score(d) > 0 ? c.score(d) : 0;
        return (p: d.compareTo(s.today) > 0 ? 0.0 : sc / 3, full: sc == 3 && d.compareTo(s.today) <= 0, late: false, moon: false);
      },
      onTap: (d) => ref.read(fitProvider.notifier).select(d),
    );
  }
}

// ---------- shared bits ----------
class FCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  const FCard({super.key, required this.child, this.padding = const EdgeInsets.all(14)});
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 14),
        padding: padding,
        decoration: BoxDecoration(color: Pal.ctx(context).card, borderRadius: BorderRadius.circular(16)),
        child: child,
      );
}

TextStyle shStyle(Pal p) => TextStyle(fontSize: 13, color: p.mut, fontWeight: FontWeight.w600);

class StatPill extends StatelessWidget {
  final String label, value;
  final Color? color;
  const StatPill(this.label, this.value, {super.key, this.color});
  @override
  Widget build(BuildContext context) {
    final p = Pal.ctx(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: p.bg, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.hair)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(label, style: TextStyle(fontSize: 12, color: p.mut)),
        Text(value, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: color ?? p.ink)),
      ]),
    );
  }
}

/// Three equal arcs with gaps: training, steps, kcal.
class SegRingPainter extends CustomPainter {
  final List<bool> parts;
  final Color on, off;
  SegRingPainter(this.parts, this.on, this.off);
  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromCircle(center: size.center(Offset.zero), radius: size.width / 2 - 4);
    final pt = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;
    const gap = .35;
    for (var i = 0; i < 3; i++) {
      canvas.drawArc(r, -math.pi / 2 + i * 2 * math.pi / 3 + gap / 2, 2 * math.pi / 3 - gap, false, pt..color = parts[i] ? on : off);
    }
  }

  @override
  bool shouldRepaint(SegRingPainter o) => o.parts.toString() != parts.toString() || o.on != on || o.off != off;
}

// ---------- the day ----------
class FitDayView extends ConsumerStatefulWidget {
  final FitState s;
  const FitDayView(this.s, {super.key});
  @override
  ConsumerState<FitDayView> createState() => _FitDayViewState();
}

class _FitDayViewState extends ConsumerState<FitDayView> with SingleTickerProviderStateMixin {
  late final slide = AnimationController(vsync: this, duration: const Duration(milliseconds: 320), value: 1);
  late String sel = widget.s.sel;
  int dir = 1;
  bool weekOpen = false, plateOpen = false, rulesOpen = false;
  final stepsCtl = TextEditingController();
  String? stepsFor;

  @override
  void didUpdateWidget(FitDayView old) {
    super.didUpdateWidget(old);
    if (widget.s.sel != sel) {
      sel = widget.s.sel;
      dir = widget.s.dir == 0 ? 1 : widget.s.dir;
      if (!noAnim(context)) slide.forward(from: 0);
    }
  }

  @override
  void dispose() {
    slide.dispose();
    stepsCtl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s, plan = s.plan!, d = s.sel;
    final n = ref.read(fitProvider.notifier);
    if (stepsFor != d) {
      stepsFor = d;
      stepsCtl.text = s.log.steps[d]?.toString() ?? '';
    }
    final body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (s.today.compareTo(plan.start) < 0) _preStart(context, s),
      if (s.today.compareTo(plan.end) > 0) _final(context, s),
      _todayCard(context, s, d),
      _weightCard(context, s, d),
      _trainingCard(context, s, d, n),
      _mealsCard(context, s, d, n),
      _weekCard(context, s, d, n),
    ]);
    return AnimatedBuilder(
      animation: slide,
      builder: (_, child) {
        final v = ease.transform(slide.value);
        return Opacity(opacity: v, child: Transform.translate(offset: Offset(dir * -18 * (1 - v), 0), child: child));
      },
      child: Padding(padding: const EdgeInsets.only(top: 4), child: body),
    );
  }

  // ----- 4.0 before start / after end -----
  Widget _preStart(BuildContext context, FitState s) {
    final p = Pal.ctx(context), plan = s.plan!;
    final left = pd(plan.start).difference(pd(s.today)).inDays;
    return FCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('بتبلش ${plan.title} بـ${levDate(plan.start)}', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: p.ink)),
        const SizedBox(height: 4),
        Text('باقي $left يوم. تحت في معاينة لليوم الأول، وفيك تسجّل وزنك من هلق.', style: hint(p)),
        const SizedBox(height: 10),
        ActBtn(s.log.weights[s.today] == null ? 'سجّل وزن اليوم' : 'وزن اليوم: ${kg(s.log.weights[s.today]!)}', onTap: () => showWeightSheet(context, s.today)),
      ]),
    );
  }

  Widget _final(BuildContext context, FitState s) {
    final p = Pal.ctx(context), plan = s.plan!, c = s.calc!;
    final last = c.avg7(plan.end) ?? (s.log.weights.isEmpty ? null : s.log.weights[(s.log.weights.keys.toList()..sort()).last]);
    final first = c.firstWeighDate == null ? plan.wStart : s.log.weights[c.firstWeighDate]!;
    final tDays = plan.dates.where((d) => plan.cfg(d).training).toList();
    final done = tDays.where((d) => s.log.train[d] == 'full' || s.log.train[d] == 'short').length;
    return FCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('خلصت ${plan.title} 🎉', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: p.ink)),
        const SizedBox(height: 6),
        Text('الوزن: ${kg(first)} ← ${last == null ? '—' : kg(last)} كغ${last == null ? '' : ' (${kg(last - first)})'}', style: TextStyle(color: p.ink)),
        Text('الهدف ${kg(plan.goal)} · الطموح ${kg(plan.stretch)}', style: hint(p)),
        Text('التمارين: $done من ${tDays.length}', style: TextStyle(color: p.ink)),
      ]),
    );
  }

  // ----- 4.2 today card -----
  Widget _todayCard(BuildContext context, FitState s, String d) {
    final p = Pal.ctx(context), plan = s.plan!, c = s.calc!, t = plan.targets(d);
    final k = c.kcal(d), pr = c.protein(d), st = s.log.steps[d] ?? 0, cfg = plan.cfg(d);
    final future = d.compareTo(s.today) > 0; // no score for days that haven't happened yet
    final parts = future ? [false, false, false] : [c.trainOk(d), c.stepsOk(d), c.kcalOk(d)];
    return FCard(
      child: Row(children: [
        SizedBox(
          width: 64,
          height: 64,
          child: CustomPaint(
            painter: SegRingPainter(parts, Pal.ok, p.hair),
            child: Center(child: Text(future ? '—' : '${c.score(d)}/3', style: numS(15, FontWeight.w800, p.ink))),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(d == s.today ? 'اليوم · ${fmt(d)}' : fmt(d), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: p.ink)),
            ]),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              StatPill('السعرات', '≈ $k / ${t.lo}–${t.hi}', color: s.log.closed[d] == true ? (c.kcalOk(d) ? Pal.ok : Pal.amber) : null),
              StatPill('البروتين', '≈ $pr / ${t.protein} غ', color: pr >= t.protein ? Pal.ok : null),
              StatPill('الخطوات', '$st / ${cfg.steps}', color: cfg.steps > 0 && st >= cfg.steps ? Pal.ok : null),
            ]),
          ]),
        ),
      ]),
    );
  }

  // ----- 4.3 weight -----
  Widget _weightCard(BuildContext context, FitState s, String d) {
    final p = Pal.ctx(context), plan = s.plan!, c = s.calc!;
    final ref0 = d.compareTo(s.today) > 0 ? s.today : d;
    final avg = c.avg7(ref0), exp = c.expected(ref0);
    final diff = avg == null ? null : avg - exp;
    return FCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('الوزن', style: shStyle(p)),
        const SizedBox(height: 4),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(avg == null ? '—' : kg(avg), style: numS(34, FontWeight.w800, p.ink)),
          const SizedBox(width: 6),
          Padding(padding: const EdgeInsets.only(bottom: 6), child: Text('كغ · متوسط 7 أيام', style: TextStyle(fontSize: 13, color: p.mut))),
          const Spacer(),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('المتوقع ${kg(exp)}', style: TextStyle(fontSize: 13, color: p.mut)),
            if (diff != null)
              Text('${diff > 0 ? '+' : ''}${kg(diff)}', style: numS(15, FontWeight.w700, diff <= 0 ? Pal.ok : Pal.amber)),
          ]),
        ]),
        const SizedBox(height: 10),
        SizedBox(height: 150, child: CustomPaint(painter: WeightChart(plan, c, p), size: Size.infinite)),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          ActBtn(
              s.log.weights[d] != null ? 'وزن ${d == s.today ? 'اليوم' : 'هاليوم'}: ${kg(s.log.weights[d]!)}' : d == s.today ? 'سجّل وزن اليوم' : 'سجّل وزن هاليوم',
              pri: s.log.weights[d] == null,
              onTap: () => showWeightSheet(context, d)),
        ]),
        if (plan.wRule.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(plan.wRule, style: TextStyle(fontSize: 13, color: p.mut))),
        if (c.plateau(ref0))
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('الوزن ما نزل أسبوعين ورا بعض: نقّص نص رغيف أو زيد ألفين خطوة', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Pal.amber)),
          ),
      ]),
    );
  }

  // ----- 4.4 training -----
  Widget _trainingCard(BuildContext context, FitState s, String d, FitNotifier n) {
    final p = Pal.ctx(context), plan = s.plan!, c = s.calc!, cfg = plan.cfg(d);
    final L = plan.letter(d), tr = s.log.train[d];
    final status = switch (tr) { 'full' => ('خلصت ✓', Pal.ok), 'short' => ('النسخة القصيرة ✓', Pal.ok), 'skip' => ('ما تمرنت', Pal.late), _ => (null, p.mut) };
    return FCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('التمرين والحركة', style: shStyle(p)),
        const SizedBox(height: 8),
        if (cfg.training)
          Material(
            color: p.bg,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => showTrainingSheet(context, d),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  Container(
                    width: 42,
                    height: 42,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: tr == 'full' || tr == 'short' ? Pal.ok : p.card, borderRadius: BorderRadius.circular(12)),
                    child: Text(L == 'B' ? 'ب' : 'أ', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: tr == 'full' || tr == 'short' ? Colors.white : p.ink)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${plan.workoutName[L] ?? 'تمرين'}${cfg.min > 0 ? ' · ${cfg.min} دقيقة' : ''}${cfg.opt ? ' · اختياري' : ''}',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: p.ink)),
                      Text(status.$1 ?? 'اكبس لتشوف التمارين', style: TextStyle(fontSize: 13, color: status.$2, fontWeight: status.$1 != null ? FontWeight.w600 : FontWeight.w400)),
                    ]),
                  ),
                  Text('‹', style: TextStyle(color: p.mut, fontSize: 20)),
                ]),
              ),
            ),
          )
        else
          Text(
            cfg.w == 'off' ? (cfg.note.isEmpty ? 'راحة كاملة' : 'راحة كاملة · ${cfg.note}') : cfg.note.isNotEmpty ? cfg.note : 'يوم راحة من التمرين، مشي عادي',
            style: TextStyle(fontSize: 15, color: p.ink),
          ),
        if (c.missedYesterday(d) && d.compareTo(s.today) <= 0)
          const Padding(
            padding: EdgeInsets.only(top: 10),
            child: Text('ممنوع تفوّت يومين ورا بعض، اليوم ولو النسخة القصيرة', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Pal.late)),
          ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: Text(cfg.steps > 0 ? 'الخطوات · الهدف ${cfg.steps}' : 'الخطوات', style: TextStyle(fontSize: 15, color: p.ink)),
          ),
          SizedBox(
            width: 120,
            child: TextField(
              controller: stepsCtl,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              textAlign: TextAlign.center,
              style: numS(16, FontWeight.w700, p.ink),
              decoration: InputDecoration(
                isDense: true,
                hintText: '0',
                filled: true,
                fillColor: p.bg,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.hair)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.hair)),
              ),
              onChanged: (v) => n.setSteps(d, int.tryParse(v)),
            ),
          ),
        ]),
      ]),
    );
  }

  // ----- 4.5 meals -----
  Widget _mealsCard(BuildContext context, FitState s, String d, FitNotifier n) {
    final p = Pal.ctx(context), plan = s.plan!, c = s.calc!, t = plan.targets(d);
    final slots = plan.meals(d);
    final ex = s.log.extras[d] ?? const <String>[];
    final water = s.log.water[d] ?? 0;
    final glasses = (t.water / .25).ceil(), filled = (water / .25).round();
    final closed = s.log.closed[d] == true;
    final k = c.kcal(d), pr = c.protein(d);
    final (vText, vColor) = k < t.minKcal
        ? ('≈ $k سعرة — تحت ${t.minKcal}. لا تنزل تحت ${t.minKcal}', Pal.late)
        : k < t.lo
            ? ('≈ $k سعرة — أقل من الهدف بشوي', Pal.amber)
            : k > t.hi
                ? ('≈ $k سعرة — فوق الهدف', Pal.amber)
                : ('≈ $k سعرة — ضمن الهدف ✓', Pal.ok);
    return FCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('الأكل', style: shStyle(p)),
        const SizedBox(height: 6),
        for (var i = 0; i < slots.length; i++)
          Builder(builder: (_) {
            final o = c.chosen(d, slots[i]);
            return InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () { showMealSheet(context, d, i); },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    width: 10,
                    height: 10,
                    margin: const EdgeInsets.only(top: 7),
                    decoration: BoxDecoration(shape: BoxShape.circle, color: o != null ? Pal.ok : Colors.transparent, border: Border.all(color: o != null ? Pal.ok : p.mut, width: 2)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${slots[i].name}${slots[i].time.isNotEmpty ? ' · ${slots[i].time}' : ''}', style: TextStyle(fontSize: 13, color: p.mut)),
                      Text(o == null ? 'اختار' : bidi(o.t),
                          style: TextStyle(fontSize: 15, color: o == null ? Pal.acc : p.ink, fontWeight: o == null ? FontWeight.w600 : FontWeight.w400)),
                    ]),
                  ),
                  if (o != null) Text('≈ ${o.kcal}', style: numS(13, FontWeight.w600, p.mut)),
                ]),
              ),
            );
          }),
        Divider(color: p.hair, height: 20),
        Text('خارج الخطة', style: shStyle(p)),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final x in plan.extras)
            GestureDetector(
              onTap: () => n.toggleExtra(d, x.id),
              child: AnimatedContainer(
                duration: ms(context, 200),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: ex.contains(x.id) ? Pal.amber.withValues(alpha: .16) : p.bg,
                  border: Border.all(color: ex.contains(x.id) ? Pal.amber : p.hair),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text('${x.t} +${x.kcal}', style: TextStyle(fontSize: 13, color: ex.contains(x.id) ? Pal.amber : p.ink, fontWeight: FontWeight.w500)),
              ),
            ),
        ]),
        Divider(color: p.hair, height: 24),
        Row(children: [
          Text('المي', style: shStyle(p)),
          const Spacer(),
          Text('${water.toStringAsFixed(water % 1 == 0 ? 0 : 2)} / ${t.water.toStringAsFixed(t.water % 1 == 0 ? 0 : 1)} ل', style: numS(13, FontWeight.w600, p.mut)),
        ]),
        const SizedBox(height: 8),
        Wrap(spacing: 4, runSpacing: 6, children: [
          for (var i = 0; i < glasses; i++)
            GestureDetector(
              onTap: () => n.setWater(d, (filled == i + 1 ? i : i + 1) * .25),
              child: AnimatedContainer(
                duration: ms(context, 200),
                width: 22,
                height: 30,
                decoration: BoxDecoration(
                  color: i < filled ? Pal.acc.withValues(alpha: .85) : Colors.transparent,
                  border: Border.all(color: i < filled ? Pal.acc : p.mut, width: 1.5),
                  borderRadius: const BorderRadius.vertical(bottom: Radius.circular(6), top: Radius.circular(2)),
                ),
              ),
            ),
        ]),
        const SizedBox(height: 16),
        Align(alignment: AlignmentDirectional.centerStart, child: ActBtn(closed ? 'مسكّر ✓ — رجّع فتحه' : 'سكّرت اليوم', pri: !closed, onTap: () => n.toggleClosed(d))),
        if (closed) ...[
          const SizedBox(height: 8),
          Text(vText, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: vColor)),
          if (pr < t.protein)
            Text(
              'البروتين ≈ $pr من ${t.protein} غ. بكرا جرّب: ${c.topProtein(addD(d, 1)).map((o) => '${o.t} (≈ ${o.p} غ)').join('، أو ')}',
              style: TextStyle(fontSize: 13, color: p.mut, height: 1.5),
            ),
        ],
        if (plan.plate.isNotEmpty) ...[
          const SizedBox(height: 6),
          Coll(
            title: 'قواعد الصحن',
            open: plateOpen,
            onToggle: (v) => setState(() => plateOpen = v),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final l in plan.plate) Padding(padding: const EdgeInsets.only(bottom: 6), child: Text('• $l', style: TextStyle(fontSize: 14, color: p.ink, height: 1.5))),
            ]),
          ),
        ],
      ]),
    );
  }

  // ----- 4.6 week -----
  Widget _weekCard(BuildContext context, FitState s, String d, FitNotifier n) {
    final p = Pal.ctx(context), plan = s.plan!, c = s.calc!;
    final w = c.weekOf(d);
    final (a, b0) = c.weekRange(w);
    final b = b0.compareTo(plan.end) > 0 ? plan.end : b0;
    final days = [for (var x = a; x.compareTo(b) <= 0; x = addD(x, 1)) x];
    final tDays = days.where((x) => plan.cfg(x).training).toList();
    final done = tDays.where((x) => s.log.train[x] == 'full' || s.log.train[x] == 'short').length;
    final st = [for (final x in days) if (s.log.steps[x] != null) s.log.steps[x]!];
    final closed = days.where((x) => s.log.closed[x] == true).toList();
    int avg(List<int> xs) => xs.isEmpty ? 0 : (xs.reduce((p, q) => p + q) / xs.length).round();
    final wa = c.weekAvg(w), wp = w > 0 ? c.weekAvg(w - 1) : null;
    final line = TextStyle(fontSize: 15, color: p.ink, height: 1.7);
    return FCard(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
      child: Coll(
        title: 'ملخص الأسبوع ${w + 1} · ${fmtS(a)} – ${fmtS(b)}',
        open: weekOpen,
        onToggle: (v) => setState(() => weekOpen = v),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('التمارين: $done من ${tDays.length}', style: line),
          Text('متوسط الخطوات: ${st.isEmpty ? '—' : avg(st)}', style: line),
          Text(
              closed.isEmpty
                  ? 'ما في أيام مسكّرة لسا'
                  : 'بالأيام المسكّرة (${closed.length}): السعرات ≈ ${avg([for (final x in closed) c.kcal(x)])} · البروتين ≈ ${avg([for (final x in closed) c.protein(x)])} غ',
              style: line),
          Text('تغيّر الوزن: ${wa != null && wp != null ? '${wa - wp >= 0 ? '+' : ''}${kg(wa - wp)} كغ' : '—'}', style: line),
          const SizedBox(height: 10),
          Align(alignment: AlignmentDirectional.centerStart, child: ActBtn('نسخ ملخص الأسبوع لـClaude', pri: true, onTap: n.copyWeek)),
          const SizedBox(height: 8),
          if (plan.rules.isNotEmpty)
            Coll(
              title: 'القواعد',
              open: rulesOpen,
              onToggle: (v) => setState(() => rulesOpen = v),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (final r in plan.rules) Padding(padding: const EdgeInsets.only(bottom: 6), child: Text('• $r', style: TextStyle(fontSize: 14, color: p.ink, height: 1.5))),
              ]),
            ),
          if (plan.source.startsWith('https://')) Align(alignment: AlignmentDirectional.centerStart, child: LinkText('المصدر', plan.source)),
        ]),
      ),
    );
  }
}

// ---------- weight chart ----------
class WeightChart extends CustomPainter {
  final FitPlan plan;
  final FitCalc c;
  final Pal p;
  WeightChart(this.plan, this.c, this.p);

  @override
  void paint(Canvas canvas, Size size) {
    final start = pd(plan.start), span = pd(plan.end).difference(start).inDays.toDouble().clamp(1, 9999);
    final weekly = c.weekly();
    final expPts = <String>{plan.start, for (final k in plan.curve) if (k.$1.compareTo(plan.start) > 0 && k.$1.compareTo(plan.end) < 0) k.$1, plan.end}.toList()..sort();
    final ys = [plan.stretch, plan.goal, for (final d in expPts) c.expected(d), for (final w in weekly) w.$2];
    final lo = ys.reduce(math.min) - .6, hi = ys.reduce(math.max) + .6;
    const padL = 4.0, padR = 30.0;
    double x(String d) => padL + (pd(d).difference(start).inDays / span) * (size.width - padL - padR);
    double y(double v) => size.height - (v - lo) / (hi - lo) * size.height;
    // In RTL the plan reads right to left: mirror x.
    double rx(String d) => size.width - x(d);

    void hline(double v, Color col, String label) {
      canvas.drawLine(Offset(padR - 4, y(v)), Offset(size.width, y(v)), Paint()..color = col..strokeWidth = 1);
      final tp = TextPainter(text: TextSpan(text: kg(v), style: TextStyle(fontSize: 10, color: col, fontFamily: 'Figtree')), textDirection: TextDirection.ltr)..layout();
      tp.paint(canvas, Offset(padR - 8 - tp.width, y(v) - tp.height / 2));
    }

    hline(plan.goal, Pal.ok, 'goal');
    hline(plan.stretch, Pal.ok.withValues(alpha: .35), 'stretch');

    // today marker
    final t = c.today;
    if (t.compareTo(plan.start) >= 0 && t.compareTo(plan.end) <= 0) {
      canvas.drawLine(Offset(rx(t), 0), Offset(rx(t), size.height), Paint()..color = p.hair..strokeWidth = 1);
    }

    // expected curve, dashed
    final ep = Path();
    for (var i = 0; i < expPts.length; i++) {
      final o = Offset(rx(expPts[i]), y(c.expected(expPts[i])));
      i == 0 ? ep.moveTo(o.dx, o.dy) : ep.lineTo(o.dx, o.dy);
    }
    final dash = Paint()
      ..color = p.mut
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final m in ep.computeMetrics()) {
      for (double s = 0; s < m.length; s += 8) {
        canvas.drawPath(m.extractPath(s, s + 4), dash);
      }
    }

    // weekly averages, solid with dots
    if (weekly.isNotEmpty) {
      final wp = Path();
      for (var i = 0; i < weekly.length; i++) {
        final o = Offset(rx(weekly[i].$1), y(weekly[i].$2));
        i == 0 ? wp.moveTo(o.dx, o.dy) : wp.lineTo(o.dx, o.dy);
      }
      canvas.drawPath(wp, Paint()..color = p.ink..style = PaintingStyle.stroke..strokeWidth = 2.2..strokeJoin = StrokeJoin.round);
      for (final w in weekly) {
        canvas.drawCircle(Offset(rx(w.$1), y(w.$2)), 3.5, Paint()..color = p.ink);
      }
    }
  }

  @override
  bool shouldRepaint(WeightChart o) => true;
}

// ---------- sheets ----------
void showWeightSheet(BuildContext context, String d) {
  final container = ProviderScope.containerOf(context, listen: false);
  final s = container.read(fitProvider);
  final w = s.log.weights;
  final lastKey = (w.keys.where((k) => k.compareTo(d) <= 0).toList()..sort()).lastOrNull;
  var v = w[d] ?? (lastKey != null ? w[lastKey]! : s.plan!.wStart);
  openSheet(context, (ctx) {
    final p = Pal.ctx(ctx);
    return StatefulBuilder(builder: (ctx, set) {
      Widget b(String t, double dv) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: ActBtn(ltr(t), onTap: () => set(() => v = double.parse((v + dv).clamp(30, 250).toStringAsFixed(1)))),
          );
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(d == s.today ? 'وزن اليوم' : 'وزن ${fmt(d)}', style: h3(p)),
        Text('الصبح قبل الأكل', style: hint(p)),
        const SizedBox(height: 18),
        Center(child: Text(kg(v), style: numS(48, FontWeight.w800, p.ink))),
        const SizedBox(height: 14),
        Directionality(
          textDirection: TextDirection.ltr,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [b('−1', -1), b('−0.1', -.1), b('+0.1', .1), b('+1', 1)]),
        ),
        const SizedBox(height: 18),
        Wrap(spacing: 8, runSpacing: 8, children: [
          ActBtn('حفظ', pri: true, onTap: () {
            container.read(fitProvider.notifier).setWeight(d, v);
            Navigator.of(ctx).pop();
            toast('انحفظ الوزن: ${kg(v)}');
          }),
          if (w[d] != null)
            ActBtn('امسح وزن هاليوم', onTap: () {
              container.read(fitProvider.notifier).setWeight(d, null);
              Navigator.of(ctx).pop();
            }),
        ]),
      ]);
    });
  });
}

void showTrainingSheet(BuildContext context, String d) {
  final container = ProviderScope.containerOf(context, listen: false);
  openSheet(
    context,
    (ctx) => Consumer(builder: (ctx, ref, _) {
      final s = ref.watch(fitProvider), plan = s.plan!, p = Pal.ctx(ctx);
      final L = plan.letter(d) ?? 'A', ses = plan.session, gym = plan.gymFirst(d);
      final sets = ses['sets'], coreSets = ses['coreSets'] ?? sets;
      final line = TextStyle(fontSize: 14, color: p.ink, height: 1.6);
      final all = plan.workouts[L] ?? const <Ex>[];
      final main = all.where((e) => !e.core).toList(), core = all.where((e) => e.core).toList();
      final same = RegExp(r'^\s*نفس التمرين\s*$');
      Widget exCard(Ex e, dynamic n) {
        final hasGym = e.gym.isNotEmpty && !same.hasMatch(e.gym);
        final titleS = TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: p.ink);
        final tag = Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          decoration: BoxDecoration(color: p.bg, borderRadius: BorderRadius.circular(6)),
          child: Text(gym && hasGym ? e.gym : e.en, textDirection: TextDirection.ltr, style: TextStyle(fontFamily: 'monospace', fontFamilyFallback: const ['Consolas', 'Courier New'], fontSize: 13, color: p.ink)),
        );
        return Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(14)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              if (gym && hasGym) Text('بالنادي', style: titleS) else Text(e.ar, style: titleS),
              tag,
            ]),
            Text('${bidi(e.reps)} × $n مجموعات', style: TextStyle(fontSize: 14, color: p.ink, fontWeight: FontWeight.w600)),
            if (hasGym)
              Text(gym ? 'بالبيت: ${e.ar} (${e.en})' : 'بالنادي: ${bidi(e.gym)}', style: TextStyle(fontSize: 13, color: p.mut)),
            if (e.why.isNotEmpty) Text(e.why, style: TextStyle(fontSize: 13, color: p.mut)),
            if (e.video.startsWith('https://')) LinkText('فيديو', e.video),
          ]),
        );
      }

      return SelectionArea(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${plan.workoutName[L] ?? 'تمرين'} · ${fmt(d)}', style: h3(p)),
          if (gym && '${ses['gym'] ?? ''}'.isNotEmpty)
            Padding(padding: const EdgeInsets.only(top: 4), child: Text('${ses['gym']}', style: const TextStyle(fontSize: 14, color: Pal.amber, fontWeight: FontWeight.w600, height: 1.5))),
          const SizedBox(height: 8),
          if ('${ses['warm'] ?? ''}'.isNotEmpty) Text('${ses['warm']}', style: line),
          const SizedBox(height: 10),
          for (final e in main) exCard(e, sets),
          if (core.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('البطن', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: p.ink)),
            if ('${ses['core'] ?? ''}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2, bottom: 8), child: Text('${ses['core']}', style: hint(p))),
            for (final e in core) exCard(e, coreSets),
          ],
          for (final k in ['rest', 'stop', 'finish', 'short'])
            if ('${ses[k] ?? ''}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text('• ${ses[k]}', style: line)),
          if ('${ses['progress'] ?? ''}'.isNotEmpty)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Pal.ok.withValues(alpha: .10), borderRadius: BorderRadius.circular(14)),
              child: Text('${ses['progress']}', style: TextStyle(fontSize: 14, color: p.ink, height: 1.6)),
            ),
        ]),
      );
    }),
    actions: (ctx) => Consumer(builder: (ctx, ref, _) {
      final tr = ref.watch(fitProvider).log.train[d];
      final n = container.read(fitProvider.notifier);
      void go(String v) {
        n.setTrain(d, v);
        Navigator.of(ctx).pop();
      }

      return Wrap(spacing: 8, runSpacing: 8, children: [
        ActBtn(tr == 'full' ? '✓ خلصت (اكبس لتلغي)' : '✓ خلصت', pri: tr != 'full', onTap: () => go('full')),
        ActBtn(tr == 'short' ? 'النسخة القصيرة ✓' : 'النسخة القصيرة', onTap: () => go('short')),
        ActBtn(tr == 'skip' ? 'ما تمرنت ✓' : 'ما تمرنت', onTap: () => go('skip')),
      ]);
    }),
  );
}

/// Meal slot sheet. A choice closes it and opens the next empty slot (fast end-of-day fill).
/// "أكلت شي تاني": type what you ate → pick from the built-in food list, or "احسبلي" (AI) → lines with a quantity stepper.
Future<void> showMealSheet(BuildContext context, String d, int i) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final s0 = container.read(fitProvider), plan = s0.plan!, slots = plan.meals(d);
  if (i < 0 || i >= slots.length) return;
  final slot = slots[i];
  final cur = s0.log.meals[d]?[slot.id];
  final old = cur is String ? parseCustom(cur) : null; // "custom:<t>|<kcal>|<p>"
  final cm = cur is Map ? CustomMeal.of(cur) : null;
  final isCustom = cm != null || old != null;
  final tCtl = TextEditingController(text: cm?.text ?? old?.t ?? '');
  final lines = <MealLine>[
    ...?cm?.lines,
    if (old != null && (old.kcal > 0 || old.p > 0)) MealLine(old.t, '', 1, old.kcal.toDouble(), old.p.toDouble()),
  ];
  var showCustom = isCustom, tapped = false, busy = false, saved = cur != null;
  String? aiMsg;
  final r = await openSheet<String>(context, (ctx) {
    final p = Pal.ctx(ctx);
    return StatefulBuilder(builder: (ctx, set) {
      Widget card(Opt o) {
        final on = cur == o.id;
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Material(
            color: p.card,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: on ? Pal.acc : Colors.transparent, width: 2)),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () {
                container.read(fitProvider.notifier).setMeal(d, slot.id, o.id);
                Navigator.of(ctx).pop('next');
              },
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  Expanded(child: Text(bidi(o.t), style: TextStyle(fontSize: 15, color: p.ink, height: 1.5))),
                  const SizedBox(width: 10),
                  Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text('≈ ${o.kcal}', style: numS(14, FontWeight.w700, p.ink)),
                    Text('≈ ${o.p} غ', style: numS(12, FontWeight.w500, p.mut)),
                  ]),
                ]),
              ),
            ),
          ),
        );
      }

      void save({bool est = true}) {
        final text = tCtl.text.trim();
        final ls = lines.where((l) => l.q > 0).toList();
        if (text.isEmpty && ls.isEmpty) return;
        container.read(fitProvider.notifier).setMeal(d, slot.id, CustomMeal(ls, text, est: est && ls.isNotEmpty).toJson());
        saved = true;
      }

      Future<void> estimate() async {
        final text = tCtl.text.trim();
        if (text.isEmpty || busy) return;
        set(() {
          busy = true;
          aiMsg = null;
        });
        try {
          final got = await estimateFood(text);
          if (!ctx.mounted) return;
          set(() => lines.addAll(got));
        } catch (e) {
          debugPrint('tarteeb.ai: $e');
          if (lines.isEmpty) save(est: false); // keep the text, flagged est:false
          if (!ctx.mounted) return;
          set(() => aiMsg = 'ما قدرت احسب هلق');
        }
        set(() => busy = false);
      }

      Widget stepBtn(String t, VoidCallback on) => InkWell(
            borderRadius: BorderRadius.circular(99),
            onTap: on,
            child: Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: p.hair)),
              child: Text(t, style: numS(16, FontWeight.w700, p.ink)),
            ),
          );

      Widget lineRow(int j) {
        final l = lines[j];
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(bidi(l.t), style: TextStyle(fontSize: 14, color: p.ink, fontWeight: FontWeight.w600)),
                Text('${l.unit.isEmpty ? '' : '${bidi(l.unit)} · '}≈ ${l.totK.round()} سعرة · ${l.totP.round()} غ', style: TextStyle(fontSize: 12, color: p.mut)),
              ]),
            ),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Row(children: [
                stepBtn('−', () => set(() {
                      l.q = l.q - .5;
                      if (l.q <= 0) lines.removeAt(j);
                    })),
                SizedBox(width: 38, child: Center(child: Text(qty(l.q), style: numS(15, FontWeight.w700, p.ink)))),
                stepBtn('+', () => set(() => l.q = l.q + .5)),
              ]),
            ),
          ]),
        );
      }

      InputDecoration dec(String h) => InputDecoration(
            isDense: true,
            hintText: h,
            filled: true,
            fillColor: p.bg,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
          );

      final matches = showCustom ? searchFoods(plan.foods, tCtl.text) : const <Food>[];
      final totK = lines.fold<double>(0, (a, l) => a + l.totK).round(), totP = lines.fold<double>(0, (a, l) => a + l.totP).round();

      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(slot.name, style: h3(p)),
        if (slot.time.isNotEmpty) Text(slot.time, style: hint(p)),
        const SizedBox(height: 12),
        for (final o in slot.opts) card(o),
        Material(
          color: p.card,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: isCustom ? Pal.acc : Colors.transparent, width: 2)),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: showCustom
                ? null
                : () => set(() {
                      showCustom = true;
                      tapped = true;
                    }),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('أكلت شي تاني', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.ink)),
                if (showCustom) ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: tCtl,
                    autofocus: !isCustom || tapped,
                    textInputAction: TextInputAction.search,
                    decoration: dec('شو أكلت؟ مثلاً: سندويشة شاورما ونص كاسة لبن'),
                    onChanged: (_) => set(() {}),
                  ),
                  if (matches.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final f in matches)
                        ActionChip(
                          backgroundColor: p.bg,
                          side: BorderSide(color: p.hair),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(99)),
                          label: Text('+ ${f.t} · ${f.unit} · ${f.kcal.round()}', style: TextStyle(fontSize: 13, color: p.ink)),
                          onPressed: () => set(() {
                            final same = lines.where((l) => l.t == f.t && l.unit == f.unit).firstOrNull;
                            if (same != null) {
                              same.q += 1;
                            } else {
                              lines.add(MealLine.food(f));
                            }
                          }),
                        ),
                    ]),
                  ],
                  if (lines.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    for (var j = 0; j < lines.length; j++) lineRow(j),
                    Text('المجموع ≈ $totK سعرة · $totP غ بروتين', style: numS(14, FontWeight.w700, p.ink)),
                  ],
                  if (aiMsg != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(aiMsg!, style: const TextStyle(fontSize: 14, color: Pal.amber, fontWeight: FontWeight.w600))),
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    ActBtn('ضيف', pri: true, onTap: () {
                      if (tCtl.text.trim().isEmpty && lines.isEmpty) return;
                      save();
                      Navigator.of(ctx).pop('next');
                    }),
                    ActBtn(busy ? 'عم احسب…' : 'احسبلي ✨', onTap: estimate),
                  ]),
                ],
              ]),
            ),
          ),
        ),
        if (saved)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: ActBtn('شيل الاختيار', onTap: () {
                container.read(fitProvider.notifier).setMeal(d, slot.id, null);
                Navigator.of(ctx).pop();
              }),
            ),
          ),
      ]);
    });
  });
  tCtl.dispose();
  if (r != 'next' || !context.mounted) return;
  final s = container.read(fitProvider);
  for (var j = i + 1; j < slots.length; j++) {
    if (s.log.meals[d]?[slots[j].id] == null) {
      showMealSheet(context, d, j);
      return;
    }
  }
}
