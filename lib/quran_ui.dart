// Quran tab ("القرآن"): new memorization, near and far review. Update 3, part 4.
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'fit_ui.dart' show FCard, shStyle;
import 'logic.dart';
import 'quran_logic.dart';
import 'quran_store.dart';
import 'store.dart';
import 'ui.dart';

// ---------- header ----------
class QuranHeaderDelegate extends SliverPersistentHeaderDelegate {
  final QState s;
  final User? user;
  QuranHeaderDelegate(this.s, this.user);
  @override
  double get minExtent => 86;
  @override
  double get maxExtent => 86;
  @override
  bool shouldRebuild(covariant QuranHeaderDelegate o) => o.s.rev != s.rev;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    final p = Pal.ctx(context), plan = s.plan!, c = s.calc;
    final n = c?.memAll.length ?? 0;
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
            tween: Tween(end: n / plan.pages),
            duration: ms(context, 700),
            curve: ease,
            builder: (_, v, _) => CustomPaint(
              painter: RingPainter(v, p.hair, Pal.ok),
              child: Center(child: Text('$n', style: numS(15, FontWeight.w800, p.ink))),
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(plan.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 22, height: 1.2, fontWeight: FontWeight.w700, color: p.ink)),
            const SizedBox(height: 2),
            Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(c == null ? 'لسا ما بلّشت' : '$n من ${plan.pages} صفحة', style: TextStyle(fontSize: 13, color: p.mut)),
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

// ---------- small pieces ----------
Widget _stepBtn(Pal p, String t, VoidCallback? on) => InkWell(
      borderRadius: BorderRadius.circular(99),
      onTap: on,
      child: Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: on == null ? p.hair.withValues(alpha: .4) : p.hair)),
        child: Text(t, style: numS(17, FontWeight.w700, on == null ? p.mut : p.ink)),
      ),
    );

Widget _stepper(Pal p, int v, int min, int max, ValueChanged<int> on) => Directionality(
      textDirection: TextDirection.ltr,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        _stepBtn(p, '−', v > min ? () => on(v - 1) : null),
        SizedBox(width: 44, child: Center(child: Text('$v', style: numS(20, FontWeight.w800, p.ink)))),
        _stepBtn(p, '+', v < max ? () => on(v + 1) : null),
      ]),
    );

/// A tick row (method steps, near review).
class _TickRow extends StatelessWidget {
  final String text;
  final bool on;
  final VoidCallback onTap;
  final bool big;
  const _TickRow(this.text, this.on, this.onTap, {this.big = false});
  @override
  Widget build(BuildContext context) {
    final p = Pal.ctx(context), d = ms(context, 220);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AnimatedContainer(
            duration: d,
            width: big ? 24 : 20,
            height: big ? 24 : 20,
            margin: const EdgeInsets.only(top: 2),
            decoration: BoxDecoration(shape: BoxShape.circle, color: on ? Pal.ok : Colors.transparent, border: Border.all(color: on ? Pal.ok : p.mut, width: 2)),
            child: on ? const Icon(Icons.check, size: 14, color: Colors.white) : null,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: AnimatedDefaultTextStyle(
              duration: d,
              style: TextStyle(fontFamily: 'Plex', fontSize: big ? 16 : 14, height: 1.55, color: on && !big ? p.mut : p.ink, fontWeight: big ? FontWeight.w600 : FontWeight.w400),
              child: Text(text),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Page links for a list of pages: one chip per page, opens the mushaf page outside the app.
Widget _pageLinks(BuildContext context, QPlan plan, List<int> pages) {
  final p = Pal.ctx(context);
  return Wrap(spacing: 6, runSpacing: 6, children: [
    for (final n in pages)
      ActionChip(
        backgroundColor: p.bg,
        side: BorderSide(color: p.hair),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(99)),
        label: Text('$n ↗', style: numS(13, FontWeight.w600, Pal.acc)),
        onPressed: () => openUrl(plan.url(n)),
      ),
  ]);
}

// ---------- the tab ----------
class QuranView extends ConsumerStatefulWidget {
  final QState s;
  const QuranView(this.s, {super.key});
  @override
  ConsumerState<QuranView> createState() => _QuranViewState();
}

class _QuranViewState extends ConsumerState<QuranView> {
  bool rulesOpen = false;

  @override
  Widget build(BuildContext context) {
    final s = widget.s, plan = s.plan!, p = Pal.ctx(context);
    final c = s.calc;
    if (c == null) return _Setup(plan: plan);
    final n = ref.read(quranProvider.notifier);
    final t = c.day(s.today);
    final mem = c.memAll.length;
    // Where I am now: the page after everything memorized (today's included), or the last one at the end.
    final lastPos = c.memAll.isEmpty ? -1 : c.memAll.map(c.pos).reduce((a, b) => a > b ? a : b);
    final cur = lastPos + 1 < c.seq.length ? c.seq[lastPos + 1] : c.seq.last;
    final pages = c.todayPages;
    final pend = c.pendingCheck;
    final yest = addD(s.today, -1);
    final h = TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: p.ink);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 4),
      // 1. progress
      FCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('$mem', style: numS(34, FontWeight.w800, p.ink)),
            const SizedBox(width: 6),
            Padding(padding: const EdgeInsets.only(bottom: 6), child: Text('من ${plan.pages} صفحة', style: TextStyle(fontSize: 15, color: p.mut))),
            const Spacer(),
            if (c.streak > 0)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: Pal.ok.withValues(alpha: .13), borderRadius: BorderRadius.circular(99)),
                child: Text('${c.streak} ${c.streak == 1 ? 'يوم' : 'أيام'} ورا بعض', style: const TextStyle(fontSize: 13, color: Pal.ok, fontWeight: FontWeight.w700)),
              ),
          ]),
          Text('هلق: ${plan.surahOf(cur)} · الجزء ${plan.juzOf(cur)} · صفحة $cur', style: TextStyle(fontSize: 14, color: p.mut)),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: Container(
              height: 5,
              color: p.hair,
              alignment: AlignmentDirectional.centerStart,
              child: FractionallySizedBox(widthFactor: (mem / plan.pages).clamp(0.0, 1.0), child: Container(color: Pal.ok)),
            ),
          ),
        ]),
      ),

      // 2. morning check
      if (pend != null)
        FCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(pend == yest ? 'سمّع حفظ أمس غيب' : 'سمّع حفظ ${fmt(pend)} غيب', style: h),
            Text('صفحة ${c.ranges(c.day(pend).fresh)} · ${plan.surahOf(c.day(pend).fresh.first)}', style: hint(p)),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (id, name, sub) in plan.rates)
                Material(
                  color: id == 'redo' ? Pal.late.withValues(alpha: .10) : id == 'perfect' ? Pal.ok.withValues(alpha: .12) : p.bg,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => n.rate(pend, id),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(name, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: id == 'redo' ? Pal.late : id == 'perfect' ? Pal.ok : p.ink)),
                        if (sub.isNotEmpty) Text(sub, style: TextStyle(fontSize: 12, color: p.mut)),
                      ]),
                    ),
                  ),
                ),
            ]),
          ]),
        ),
      if (c.offerUp)
        FCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('جاهز لصفحة زيادة؟', style: h),
            Text('يومين ورا بعض متقن. بتصير ${c.set.daily + 1} صفحات باليوم.', style: hint(p)),
            const SizedBox(height: 10),
            Wrap(spacing: 8, children: [
              ActBtn('+1 صفحة', pri: true, onTap: () => n.acceptUp(true)),
              ActBtn('لا، خليها ${c.set.daily}', onTap: () => n.acceptUp(false)),
            ]),
          ]),
        ),

      // 3. new memorization
      FCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(c.noNewToday && !c.doneToday ? 'الجمعة: بدون جديد' : 'الحفظ الجديد', style: h)),
            if (!c.noNewToday && !c.doneToday && !c.redoDay) _stepper(p, c.count, 0, plan.dMax, n.setCount),
          ]),
          const SizedBox(height: 4),
          if (c.noNewToday && !c.doneToday)
            Text(plan.friNote, style: TextStyle(fontSize: 15, color: p.ink, height: 1.6))
          else ...[
            if (c.redoDay && !c.doneToday)
              Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(plan.gate, style: const TextStyle(fontSize: 14, color: Pal.amber, fontWeight: FontWeight.w600, height: 1.5))),
            if (!c.doneToday && c.prevNewDay != null && c.day(c.prevNewDay!).rate != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: GestureDetector(
                  onTap: () => n.rate(c.prevNewDay!, c.day(c.prevNewDay!).rate!), // same rate again = cleared → the morning card returns
                  child: Text.rich(TextSpan(style: hint(p), children: [
                    TextSpan(text: 'تقييم ${c.prevNewDay == yest ? 'أمس' : fmtS(c.prevNewDay!)}: ${plan.rateName(c.day(c.prevNewDay!).rate)} · '),
                    const TextSpan(text: 'غيّر', style: TextStyle(color: Pal.acc, fontWeight: FontWeight.w600)),
                  ])),
                ),
              ),
            if (pages.isEmpty)
              Text(c.nextPage == null ? 'ما بقي صفحات بهالاتجاه. مبروك!' : 'اليوم بدون جديد (العدد 0).', style: hint(p))
            else ...[
              Text('صفحة ${c.ranges(pages)} · ${plan.surahOf(pages.first)}', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: c.doneToday ? Pal.ok : p.ink)),
              const SizedBox(height: 8),
              Text('افتح الصفحة', style: shStyle(p)),
              const SizedBox(height: 6),
              _pageLinks(context, plan, pages),
              if (!c.doneToday) ...[
                const SizedBox(height: 12),
                Text('الطريقة', style: shStyle(p)),
                for (var i = 0; i < plan.method.length; i++) _TickRow('${i + 1}. ${plan.method[i]}', t.steps.contains(i), () => n.toggleStep(i)),
              ],
              const SizedBox(height: 12),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: ActBtn(c.doneToday ? '✓ حفظتهم (اكبس لتلغي)' : '✓ حفظتهم', pri: !c.doneToday, onTap: () => n.memorized(pages)),
              ),
            ],
          ],
        ]),
      ),

      // 4. near review (Fridays: the whole week)
      () {
        final fri = c.noNewToday;
        final ps = fri ? c.weekPages : c.nearPages;
        return FCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(fri ? 'مراجعة حفظ الأسبوع' : 'المراجعة القريبة', style: h),
            if (ps.isEmpty)
              Text(fri ? 'ما في حفظ جديد هالأسبوع.' : 'لسا ما في حفظ قبل اليوم. بتبلّش بكرا.', style: hint(p))
            else ...[
              Text('صفحة ${c.ranges(ps)} · ${ps.length} ${ps.length > 10 ? 'صفحة' : 'صفحات'}', style: TextStyle(fontSize: 15, color: p.ink)),
              const SizedBox(height: 8),
              _pageLinks(context, plan, ps),
              const SizedBox(height: 6),
              _TickRow(fri ? 'راجعت حفظ الأسبوع' : 'ربطت القريب', t.near, n.toggleNear, big: true),
            ],
          ]),
        );
      }(),

      // 5. far review
      () {
        final far = c.farPages;
        if (far.isEmpty) return const SizedBox.shrink();
        final weakY = c.day(yest).weak.toSet();
        final done = far.where(t.far.contains).length;
        return FCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Text('المراجعة البعيدة', style: h)),
              Text('$done من ${far.length}', style: numS(14, FontWeight.w700, done == far.length ? Pal.ok : p.mut)),
            ]),
            Text('كل القديم بيندار كل ${c.farCycle} أيام · كبسة = خلصت · كبسة طويلة = ضعيفة', style: hint(p)),
            const SizedBox(height: 10),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final pg in far)
                GestureDetector(
                  onTap: () => n.toggleFar(pg),
                  onLongPress: () => n.toggleWeak(pg),
                  child: AnimatedContainer(
                    duration: ms(context, 200),
                    constraints: const BoxConstraints(minWidth: 52, minHeight: 40),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: t.far.contains(pg) ? Pal.ok.withValues(alpha: .16) : p.bg,
                      border: Border.all(color: t.weak.contains(pg) ? Pal.amber : t.far.contains(pg) ? Pal.ok : p.hair, width: t.weak.contains(pg) ? 2 : 1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text('$pg', style: numS(15, FontWeight.w700, t.far.contains(pg) ? Pal.ok : p.ink)),
                      if (weakY.contains(pg)) const Text('ضعيفة أمس', style: TextStyle(fontSize: 10, color: Pal.amber)),
                    ]),
                  ),
                ),
            ]),
            if (t.weak.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text('ضعيفة اليوم: ${c.inOrder(t.weak).join('، ')} · بترجع أول شي بكرا', style: const TextStyle(fontSize: 13, color: Pal.amber))),
          ]),
        );
      }(),

      // 6. rules
      Coll(
        title: 'القواعد',
        open: rulesOpen,
        onToggle: (v) => setState(() => rulesOpen = v),
        child: FCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [for (final r in [...plan.rules, plan.upRule]) if (r.isNotEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Text('• $r', style: TextStyle(fontSize: 14, color: p.ink, height: 1.6)))])),
      ),

      // 7. week summary
      Align(alignment: AlignmentDirectional.centerStart, child: ActBtn('نسخ ملخص الأسبوع لـClaude', onTap: n.copyWeek)),
    ]);
  }
}

// ---------- first open ----------
class _Setup extends ConsumerStatefulWidget {
  final QPlan plan;
  const _Setup({required this.plan});
  @override
  ConsumerState<_Setup> createState() => _SetupState();
}

class _SetupState extends ConsumerState<_Setup> {
  late QStart start = widget.plan.starts.first;
  late int daily = widget.plan.dDefault;

  @override
  Widget build(BuildContext context) {
    final p = Pal.ctx(context), plan = widget.plan;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: FCard(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('خطة الحفظ', style: h3(p)),
          Text('حفظ جديد من الصفر، منفصل عن التسميع بالجامع. ${plan.mushaf['name'] ?? ''}', style: hint(p)),
          const SizedBox(height: 14),
          Text('من وين بتبلّش؟', style: shStyle(p)),
          const SizedBox(height: 8),
          for (final s in plan.starts)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: p.bg,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: start.id == s.id ? Pal.acc : p.hair, width: start.id == s.id ? 2 : 1)),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => setState(() => start = s),
                  child: Padding(padding: const EdgeInsets.all(14), child: Text(s.t, style: TextStyle(fontSize: 15, color: p.ink, height: 1.5))),
                ),
              ),
            ),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(child: Text('كم صفحة باليوم؟', style: TextStyle(fontSize: 15, color: p.ink))),
            _stepper(p, daily, plan.dMin, plan.dMax, (v) => setState(() => daily = v)),
          ]),
          Padding(padding: const EdgeInsets.only(top: 4), child: Text(plan.upRule, style: hint(p))),
          const SizedBox(height: 16),
          Align(alignment: AlignmentDirectional.centerStart, child: ActBtn('بلّش', pri: true, onTap: () => ref.read(quranProvider.notifier).setup(start, daily))),
        ]),
      ),
    );
  }
}
