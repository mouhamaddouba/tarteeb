// Plan tab: my own items on any day (fixed items and tasks), and the group cards. Update 3, part 3.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'logic.dart';
import 'store.dart';
import 'ui.dart';

String _newId() => 'c${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';

/// "HH:mm" → "9:30" style.
String timeLabel(String hm) {
  final p = hm.split(':');
  final h = int.tryParse(p[0]) ?? 0, m = p.length > 1 ? p[1] : '00';
  return '$h:$m';
}

int _byTime(CItem a, CItem b) => a.time == null && b.time == null
    ? 0
    : a.time == null
        ? 1
        : b.time == null
            ? -1
            : a.time!.compareTo(b.time!);

/// Fixed items with a time come first, by time.
List<CItem> sortFixed(Iterable<CItem> xs) => ssort(xs, _byTime);

// ---------- add / edit ----------
void showCustomSheet(BuildContext context, String d, {CItem? item}) {
  final container = ProviderScope.containerOf(context, listen: false);
  final prog = container.read(appProvider).prog;
  final tCtl = TextEditingController(text: item?.t ?? ''), nCtl = TextEditingController(text: item?.note ?? '');
  final gCtl = TextEditingController();
  final gFocus = FocusNode();
  var kind = item?.kind ?? 'fixed';
  String? group = item?.group, time = item?.time;
  var newGroup = false, showNote = item?.note != null;
  final groups = prog.recentGroups().take(10).toList();
  if (group != null && !groups.contains(group)) groups.insert(0, group);

  void save(BuildContext ctx) {
    final t = tCtl.text.trim();
    if (t.isEmpty) return;
    final g = newGroup ? gCtl.text.trim() : group;
    container.read(appProvider.notifier).saveCustom(
          d,
          CItem(id: item?.id ?? _newId(), t: t, kind: kind, group: g == null || g.isEmpty ? null : g, time: time, note: nCtl.text.trim().isEmpty ? null : nCtl.text.trim()),
        );
    Navigator.of(ctx).pop();
    if (item == null) toast(kind == 'task' ? 'انضافت المهمة' : 'انضاف لـ${fmtS(d)}');
  }

  openSheet(
    context,
    (ctx) {
      final p = Pal.ctx(ctx);
      return StatefulBuilder(builder: (ctx, set) {
        InputDecoration dec(String h) => InputDecoration(
              isDense: true,
              hintText: h,
              filled: true,
              fillColor: p.card,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
            );
        Widget seg(String v, String label) => Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => set(() => kind = v),
                child: AnimatedContainer(
                  duration: ms(ctx, 200),
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: kind == v ? p.ink : Colors.transparent, borderRadius: BorderRadius.circular(99)),
                  child: Text(label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kind == v ? p.bg : p.mut)),
                ),
              ),
            );
        Widget chip(String label, bool on, VoidCallback onTap) => GestureDetector(
              onTap: onTap,
              child: AnimatedContainer(
                duration: ms(ctx, 200),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: on ? p.ink : Colors.transparent,
                  border: Border.all(color: on ? p.ink : p.hair),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(bidi(label), style: TextStyle(fontSize: 13, color: on ? p.bg : p.ink, fontWeight: FontWeight.w500)),
              ),
            );
        Widget stepBtn(String t, VoidCallback on) => InkWell(
              borderRadius: BorderRadius.circular(99),
              onTap: on,
              child: Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: p.hair)),
                child: Text(t, style: numS(16, FontWeight.w700, p.ink)),
              ),
            );
        void bump(int mins) {
          final cur = time ?? '09:00';
          final hm = cur.split(':');
          var total = (int.parse(hm[0]) * 60 + int.parse(hm[1]) + mins) % (24 * 60);
          if (total < 0) total += 24 * 60;
          set(() => time = '${pad(total ~/ 60)}:${pad(total % 60)}');
        }

        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(item == null ? 'ضيف لـ${fmt(d)}' : 'تعديل', style: h3(p)),
          const SizedBox(height: 12),
          TextField(
            controller: tCtl,
            autofocus: item == null,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => save(ctx),
            decoration: dec('شو؟ مثلاً: زيارة لبيت عمي، موعد دكتور، مهمة من الشغل'),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(99)),
            child: Row(children: [seg('fixed', 'ثابت'), seg('task', 'مهمة')]),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(kind == 'task' ? 'مهمة إلها مربع ✓، وما بتنحسب بتقدّم الخطة' : 'شي ثابت بالنهار، بيطلع مع الثوابت وما بيتأخر', style: hint(p)),
          ),
          const SizedBox(height: 14),
          // time
          Row(children: [
            Text('الوقت', style: TextStyle(fontSize: 14, color: p.mut, fontWeight: FontWeight.w600)),
            const Spacer(),
            if (time == null)
              chip('+ حط وقت', false, () => set(() => time = '09:00'))
            else ...[
              Directionality(
                textDirection: TextDirection.ltr,
                child: Row(children: [
                  stepBtn('−', () => bump(-15)),
                  GestureDetector(
                    onTap: () => bump(60),
                    child: SizedBox(width: 72, child: Center(child: Text(timeLabel(time!), style: numS(18, FontWeight.w800, p.ink)))),
                  ),
                  stepBtn('+', () => bump(15)),
                ]),
              ),
              const SizedBox(width: 8),
              GestureDetector(onTap: () => set(() => time = null), child: Text('✕', style: TextStyle(fontSize: 16, color: p.mut))),
            ],
          ]),
          if (time != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text('± ربع ساعة · كبسة عالوقت = ساعة زيادة', style: hint(p))),
          const SizedBox(height: 14),
          // group
          Text('المجموعة', style: TextStyle(fontSize: 14, color: p.mut, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            chip('بدون', group == null && !newGroup, () => set(() {
                  group = null;
                  newGroup = false;
                })),
            for (final g in groups)
              chip(g, group == g && !newGroup, () => set(() {
                    group = g;
                    newGroup = false;
                  })),
            chip('+ مجموعة جديدة', newGroup, () {
              set(() => newGroup = true);
              WidgetsBinding.instance.addPostFrameCallback((_) => gFocus.requestFocus());
            }),
          ]),
          if (newGroup)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: TextField(controller: gCtl, focusNode: gFocus, decoration: dec('اسم المجموعة، مثلاً: الشغل أو Duininus')),
            ),
          const SizedBox(height: 12),
          if (showNote)
            TextField(controller: nCtl, minLines: 1, maxLines: 4, decoration: dec('ملاحظة'))
          else
            Align(alignment: AlignmentDirectional.centerStart, child: chip('+ ملاحظة', false, () => set(() => showNote = true))),
        ]);
      });
    },
    actions: (ctx) => Align(alignment: AlignmentDirectional.centerStart, child: ActBtn('حفظ', pri: true, onTap: () => save(ctx))),
  ).whenComplete(() {
    tCtl.dispose();
    nCtl.dispose();
    gCtl.dispose();
    gFocus.dispose();
  });
}

// ---------- ⋯ / long-press ----------
void showCustomActions(BuildContext context, String d, CItem x) {
  final container = ProviderScope.containerOf(context, listen: false);
  final n = container.read(appProvider.notifier);
  final today = container.read(appProvider).today;
  openSheet(context, (ctx) {
    final p = Pal.ctx(ctx);
    Widget row(String title, VoidCallback onTap, {Color? color}) => InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 4),
            child: Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: color ?? p.ink)),
          ),
        );
    var moving = false;
    return StatefulBuilder(builder: (ctx, set) {
      final base = today.compareTo(d) > 0 ? d : today;
      final days = [for (var i = 0; i < 21; i++) addD(base, i)]..remove(d);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(bidi(x.t), style: h3(p)),
        Text([x.isTask ? 'مهمة' : 'ثابت', if (x.time != null) timeLabel(x.time!), if (x.group != null) x.group!, fmtS(d)].join(' · '), style: hint(p)),
        if (x.note != null) Padding(padding: const EdgeInsets.only(top: 8), child: SelectableText(x.note!, style: TextStyle(fontSize: 15, color: p.ink, height: 1.6))),
        const SizedBox(height: 8),
        row('تعديل', () {
          Navigator.of(ctx).pop();
          showCustomSheet(context, d, item: x);
        }),
        row('نقل ليوم تاني', () => set(() => moving = !moving)),
        if (moving)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Wrap(spacing: 6, runSpacing: 6, children: [
              for (final day in days)
                ActionChip(
                  backgroundColor: p.bg,
                  side: BorderSide(color: p.hair),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(99)),
                  label: Text(day == today ? 'اليوم' : day == addD(today, 1) ? 'بكرا' : '${WDS[jsDay(pd(day))]} ${pd(day).day}', style: TextStyle(fontSize: 13, color: p.ink)),
                  onPressed: () {
                    n.moveCustom(d, day, x.id);
                    Navigator.of(ctx).pop();
                  },
                ),
            ]),
          ),
        row('حذف', () {
          n.deleteCustom(d, x.id);
          Navigator.of(ctx).pop();
          toast('انحذفت');
        }, color: Pal.late),
      ]);
    });
  });
}

// ---------- rows and chips ----------
class CustomTaskCard extends ConsumerWidget {
  final String d;
  final CItem x;
  final bool done;
  const CustomTaskCard({super.key, required this.d, required this.x, required this.done});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = Pal.ctx(context);
    final meta = [if (x.time != null) timeLabel(x.time!), if (x.note != null) x.note!.split('\n').first];
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => showCustomActions(context, d, x),
      onLongPress: () => showCustomActions(context, d, x),
      child: Container(
        padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 6, 12),
        decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(16)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 1), child: Check(id: x.id, done: done, color: p.ink, onTap: () => ref.read(appProvider.notifier).toggleCustom(x.id))),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              AnimatedDefaultTextStyle(
                duration: ms(context, 300),
                style: TextStyle(
                  fontFamily: 'Plex',
                  fontSize: 16,
                  height: 1.55,
                  color: done ? p.mut : p.ink,
                  decoration: done ? TextDecoration.lineThrough : TextDecoration.none,
                  decorationColor: p.mut.withValues(alpha: .6),
                ),
                child: Text(bidi(x.t)),
              ),
              if (meta.isNotEmpty) Text(meta.join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: p.mut)),
            ]),
          ),
          _More(onTap: () => showCustomActions(context, d, x)),
        ]),
      ),
    );
  }
}

class _More extends StatelessWidget {
  final VoidCallback onTap;
  const _More({required this.onTap});
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(99),
        onTap: onTap,
        child: SizedBox(width: 36, height: 32, child: Center(child: Text('⋯', style: TextStyle(fontSize: 20, color: Pal.ctx(context).mut, height: 1)))),
      );
}

/// A fixed item of mine: tap = done, long-press = edit / move / delete.
class CustomChip extends ConsumerWidget {
  final String d;
  final CItem x;
  final bool done;
  const CustomChip({super.key, required this.d, required this.x, required this.done});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = Pal.ctx(context);
    final dur = ms(context, 250);
    return GestureDetector(
      onTap: () => ref.read(appProvider.notifier).toggleCustom(x.id),
      onLongPress: () => showCustomActions(context, d, x),
      child: AnimatedContainer(
        duration: dur,
        constraints: const BoxConstraints(minHeight: 40),
        padding: const EdgeInsetsDirectional.fromSTEB(12, 6, 6, 6),
        decoration: BoxDecoration(color: done ? p.card : Colors.transparent, border: Border.all(color: p.hair), borderRadius: BorderRadius.circular(99)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          AnimatedContainer(
            duration: dur,
            width: 16,
            height: 16,
            decoration: BoxDecoration(shape: BoxShape.circle, color: done ? Pal.ok : Colors.transparent, border: Border.all(color: done ? Pal.ok : p.mut, width: 2)),
          ),
          const SizedBox(width: 8),
          if (x.time != null) ...[
            Text(timeLabel(x.time!), style: numS(13, FontWeight.w700, done ? p.mut : p.ink)),
            const SizedBox(width: 6),
          ],
          Flexible(child: AnimatedDefaultTextStyle(duration: dur, style: TextStyle(fontFamily: 'Plex', fontSize: 14, color: done ? p.mut : p.ink), child: Text(bidi(x.t)))),
          GestureDetector(
            onTap: () => showCustomActions(context, d, x),
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: Text('⋯', style: TextStyle(fontSize: 16, color: p.mut, height: 1))),
          ),
        ]),
      ),
    );
  }
}

/// One card for items with the same group: name, "2 من 3", chevron; tap to collapse (remembered).
class GroupCard extends ConsumerWidget {
  final String keyName, title;
  final int done, total;
  final Widget child;
  const GroupCard({super.key, required this.keyName, required this.title, required this.done, required this.total, required this.child});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = Pal.ctx(context);
    final n = ref.read(appProvider.notifier);
    final open = !n.collapsed.contains(keyName);
    final all = total > 0 && done == total;
    return Container(
      decoration: BoxDecoration(border: Border.all(color: p.hair), borderRadius: BorderRadius.circular(18)),
      padding: const EdgeInsets.fromLTRB(10, 2, 10, 2),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => n.toggleGroup(keyName),
          child: Container(
            constraints: const BoxConstraints(minHeight: 46),
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(children: [
              Expanded(child: Text(bidi(title), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.ink))),
              Text('$done من $total', style: numS(13, FontWeight.w600, all ? Pal.ok : p.mut)),
              const SizedBox(width: 8),
              AnimatedRotation(
                turns: open ? -.25 : 0,
                duration: ms(context, 250),
                child: Text('‹', style: TextStyle(fontSize: 18, color: p.mut, fontWeight: FontWeight.w600)),
              ),
            ]),
          ),
        ),
        ClipRect(
          child: AnimatedSize(
            duration: ms(context, 260),
            curve: ease,
            alignment: Alignment.topCenter,
            child: open ? Padding(padding: const EdgeInsets.only(bottom: 10), child: child) : const SizedBox(width: double.infinity),
          ),
        ),
      ]),
    );
  }
}
