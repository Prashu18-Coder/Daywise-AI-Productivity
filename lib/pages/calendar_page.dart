import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logic.dart';
import '../providers.dart';
import '../task_sheet.dart';
import '../theme.dart';
import '../widgets.dart';
import 'reminders_page.dart';

const _months = ['JANUARY', 'FEBRUARY', 'MARCH', 'APRIL', 'MAY', 'JUNE', 'JULY', 'AUGUST', 'SEPTEMBER', 'OCTOBER', 'NOVEMBER', 'DECEMBER'];
const _wd = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

class CalendarPage extends ConsumerStatefulWidget {
  const CalendarPage({super.key});
  @override
  ConsumerState<CalendarPage> createState() => _CalendarState();
}

class _CalendarState extends ConsumerState<CalendarPage> {
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  late DateTime _sel = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);

  @override
  Widget build(BuildContext context) {
    final tasks = ref.watch(tasksProvider).valueOrNull ?? <Map<String, dynamic>>[];
    final rems = (ref.watch(remindersProvider).valueOrNull ?? <Map<String, dynamic>>[]).where((r) => r['done'] != true).toList();
    final exams = ref.watch(examsProvider).valueOrNull ?? <Map<String, dynamic>>[];

    final byDayTasks = <String, List<Map<String, dynamic>>>{};
    for (final t in tasks) {
      if (t['due_date'] == null || t['status'] == 'cancelled') continue;
      (byDayTasks[t['due_date']] ??= []).add(t);
    }
    final byDayRems = <String, List<Map<String, dynamic>>>{};
    for (final r in rems) {
      (byDayRems[ymd(reminderTime(r))] ??= []).add(r);
    }
    final byDayExams = <String, List<Map<String, dynamic>>>{};
    for (final e in exams) {
      if (e['exam_date'] != null) (byDayExams[e['exam_date']] ??= []).add(e);
    }

    final first = DateTime(_month.year, _month.month, 1);
    final lead = first.weekday - 1;
    final dim = DateTime(_month.year, _month.month + 1, 0).day;
    final cells = ((lead + dim + 6) ~/ 7) * 7;
    final today = DateTime.now();
    final todayK = ymd(DateTime(today.year, today.month, today.day));
    final selK = ymd(_sel);

    Widget dot(Color c) => Container(width: 5, height: 5, margin: const EdgeInsets.symmetric(horizontal: 1.5), decoration: BoxDecoration(color: c, shape: BoxShape.circle));

    Widget cell(int i) {
      final dn = i - lead + 1;
      if (dn < 1 || dn > dim) return const SizedBox.shrink();
      final day = DateTime(_month.year, _month.month, dn);
      final k = ymd(day);
      final isSel = k == selK, isToday = k == todayK;
      final hasT = byDayTasks.containsKey(k), hasR = byDayRems.containsKey(k), hasE = byDayExams.containsKey(k);
      return InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() => _sel = day),
        child: Container(
          margin: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: isSel ? Pal.accent : (isToday ? Pal.accent.withValues(alpha: .12) : null),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: isToday && !isSel ? Pal.accent : Colors.transparent),
          ),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('$dn', style: appFont(12, w: FontWeight.w700, color: isSel ? Pal.onAccent : Pal.text)),
            const SizedBox(height: 3),
            SizedBox(
              height: 6,
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                if (hasT) dot(isSel ? Pal.onAccent : Pal.accent),
                if (hasR) dot(isSel ? Pal.onAccent : Pal.blue),
                if (hasE) dot(Pal.danger),
              ]),
            ),
          ]),
        ),
      );
    }

    final dayTasks = [...?byDayTasks[selK]]..sort((a, b) => '${a['due_time'] ?? ''}'.compareTo('${b['due_time'] ?? ''}'));
    final dayRems = [...?byDayRems[selK]];
    final dayExams = [...?byDayExams[selK]];
    final empty = dayTasks.isEmpty && dayRems.isEmpty && dayExams.isEmpty;

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(tasksProvider);
        ref.invalidate(remindersProvider);
        ref.invalidate(examsProvider);
      },
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 100), children: [
        Row(children: [
          Expanded(child: Text('CALENDAR', style: appFont(20, w: FontWeight.w800))),
          TextButton(
            onPressed: () => setState(() {
              _month = DateTime(today.year, today.month);
              _sel = DateTime(today.year, today.month, today.day);
            }),
            child: const Text('TODAY'),
          ),
        ]),
        Panel(
          padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
          child: Column(children: [
            Row(children: [
              IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => setState(() => _month = DateTime(_month.year, _month.month - 1))),
              Expanded(child: Text('${_months[_month.month - 1]} ${_month.year}', textAlign: TextAlign.center, style: appFont(13, w: FontWeight.w800))),
              IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => setState(() => _month = DateTime(_month.year, _month.month + 1))),
            ]),
            Row(children: [
              for (final d in _wd) Expanded(child: Center(child: Text(d, style: appFont(9, color: Pal.text2)))),
            ]),
            const SizedBox(height: 4),
            GridView.count(
              crossAxisCount: 7,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 1.05,
              children: [for (var i = 0; i < cells; i++) cell(i)],
            ),
            const SizedBox(height: 6),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              dot(Pal.accent), Text(' TASKS   ', style: appFont(8, w: FontWeight.w400, color: Pal.text2)),
              dot(Pal.blue), Text(' REMINDERS   ', style: appFont(8, w: FontWeight.w400, color: Pal.text2)),
              dot(Pal.danger), Text(' EXAMS', style: appFont(8, w: FontWeight.w400, color: Pal.text2)),
            ]),
          ]),
        ),
        SectionTitle('${_sel.day} ${_months[_sel.month - 1]} ${_sel.year}'),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.add, size: 16),
              label: const Text('TASK'),
              onPressed: () => showTaskSheet(context, ref, null, _sel),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.add_alert_outlined, size: 16),
              label: const Text('REMINDER'),
              onPressed: () => showReminderSheet(context, ref, null, _sel),
            ),
          ),
        ]),
        const SizedBox(height: 6),
        if (empty)
          const Panel(child: EmptyView('Nothing planned', 'Add a task or reminder for this day.', icon: Icons.event_available_outlined)),
        for (final e in dayExams)
          Panel(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              const Icon(Icons.school_outlined, color: Pal.danger),
              const SizedBox(width: 12),
              Expanded(child: Text('EXAM · ${e['name']}'.toUpperCase(), style: appFont(11))),
            ]),
          ),
        for (final r in dayRems)
          Panel(
            onTap: () => showReminderSheet(context, ref, r),
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              const Icon(Icons.notifications_none, color: Pal.blue),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(r['title'].toString().toUpperCase(), style: appFont(11)),
                  const SizedBox(height: 3),
                  Text(fmtDT(reminderTime(r)).substring(11), style: appFont(9, color: Pal.text2)),
                ]),
              ),
              if (r['recurrence'] != 'none') Chip2(recLabel(r['recurrence']), Pal.accent),
            ]),
          ),
        for (final t in dayTasks)
          Panel(
            onTap: () => showTaskSheet(context, ref, t),
            padding: const EdgeInsets.fromLTRB(6, 8, 14, 8),
            child: Row(children: [
              Checkbox(
                value: t['status'] == 'completed',
                onChanged: (v) => guard(context, () => setTaskDone(ref, t, v == true)),
              ),
              Container(width: 3, height: 30, color: prioColor(t['priority'])),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t['title'].toString().toUpperCase(),
                      style: appFont(11, color: t['status'] == 'completed' ? Pal.text2 : Pal.text)
                          .copyWith(decoration: t['status'] == 'completed' ? TextDecoration.lineThrough : null)),
                  const SizedBox(height: 4),
                  Wrap(spacing: 6, runSpacing: 4, children: [
                    if (t['due_time'] != null) Chip2(fmtTime(t['due_time']), Pal.text2),
                    Chip2(t['priority'], prioColor(t['priority'])),
                    if ((t['recurrence'] ?? 'none') != 'none') Chip2(recLabel(t['recurrence']), Pal.accent),
                    if (isOverdue(t)) const Chip2('overdue', Pal.danger),
                  ]),
                ]),
              ),
            ]),
          ),
      ]),
    );
  }
}
