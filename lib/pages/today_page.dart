// ignore_for_file: use_build_context_synchronously

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ai_service.dart';
import '../focus_controller.dart';
import '../logic.dart';
import '../progress_meter.dart';
import '../providers.dart';
import '../task_sheet.dart';
import 'exams_page.dart';
import 'focus_page.dart';
import 'habits_page.dart';
import 'reminders_page.dart';
import '../theme.dart';
import '../widgets.dart';

/// Focus minutes a day needs to count for the streak.
const streakMinutes = 30;

const _dn = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];

class TodayPage extends ConsumerStatefulWidget {
  const TodayPage({super.key});
  @override
  ConsumerState<TodayPage> createState() => _TodayState();
}

class _TodayState extends ConsumerState<TodayPage> {
  int? _minsSel;
  String? _taskId, _ai, _aiErr;
  bool _aiBusy = false;

  void _go(int tab, {int? filter}) {
    ref.read(tabProvider.notifier).state = tab;
    if (filter != null) ref.read(taskFilterProvider.notifier).state = filter;
  }

  Future<void> _insight() async {
    setState(() { _aiBusy = true; _aiErr = null; });
    try {
      final r = await askAi('Using only my recorded data, give exactly 3 short recommendations for today. '
          'For each: the recommendation, the reason (cite recorded facts), and the next action.');
      _ai = r;
    } catch (e) {
      _aiErr = e.toString();
    }
    if (mounted) setState(() => _aiBusy = false);
  }

  void _openFocus() => openPage(context, const FocusPage(), title: 'Focus');
  void _openExams() => openPage(context, const ExamsPage(), title: 'Exams');

  @override
  Widget build(BuildContext context) {
    final tasksA = ref.watch(tasksProvider);
    final sessA = ref.watch(sessionsProvider);
    final examsA = ref.watch(examsProvider);
    final focus = ref.watch(focusProvider);
    final settings = ref.watch(settingsProvider).valueOrNull ?? defaultSettings;
    final remsAll = ref.watch(remindersProvider).valueOrNull ?? <Map<String, dynamic>>[];
    final habits = ref.watch(habitsProvider).valueOrNull ?? <Map<String, dynamic>>[];
    final habitLogs = logsByHabit(ref.watch(habitLogsProvider).valueOrNull ?? <Map<String, dynamic>>[]);
    final mins = _minsSel ?? (settings['default_focus_min'] as int);
    void refresh() {
      ref.invalidate(tasksProvider);
      ref.invalidate(sessionsProvider);
      ref.invalidate(examsProvider);
      ref.invalidate(habitsProvider);
      ref.invalidate(habitLogsProvider);
    }

    if (tasksA.hasError || sessA.hasError) return ErrorView(error: tasksA.error ?? sessA.error, onRetry: refresh);
    if (!tasksA.hasValue || !sessA.hasValue) return const Skeleton();

    final user = sb.auth.currentUser;
    final name = (settings['display_name'] ?? user?.userMetadata?['name'] ?? user?.userMetadata?['full_name'] ?? user?.email?.split('@').first ?? '').toString();
    final tasks = tasksA.value!;
    final sessions = sessA.value!.where((s) => s['kind'] == 'focus').toList();
    final now = DateTime.now();
    final today = ymd(now);
    DateTime dayAgo(int i) => DateTime(now.year, now.month, now.day - i, 12);

    // Focus minutes per local day. Every stored session is a completed one.
    final byDay = <String, int>{};
    for (final s in sessions) {
      final k = ymd(DateTime.parse(s['started_at']).toLocal());
      byDay[k] = (byDay[k] ?? 0) + (s['minutes'] as int);
    }
    int minsOn(DateTime d) => byDay[ymd(d)] ?? 0;
    bool active(DateTime d) => minsOn(d) >= streakMinutes;
    var streak = 0;
    var i0 = active(dayAgo(0)) ? 0 : 1;
    while (i0 < 100 && active(dayAgo(i0))) { streak++; i0++; }
    var longest = 0, run = 0;
    for (var i = 89; i >= 0; i--) {
      if (active(dayAgo(i))) { run++; if (run > longest) longest = run; } else { run = 0; }
    }

    // 10 points for every streak day in the loaded history (last 100 days).
    final points = 10 * [for (var i = 0; i < 100; i++) dayAgo(i)].where(active).length;

    bool isOpen(Map t) => t['status'] == 'not_started' || t['status'] == 'in_progress';
    final dueToday = tasks.where((t) => t['due_date'] == today && t['status'] != 'cancelled').toList();
    final doneToday = dueToday.where((t) => t['status'] == 'completed').length;
    final openDueToday = dueToday.where(isOpen).length;
    final overdue = tasks.where(isOverdue).length;
    final open = tasks.where(isOpen).toList()
      ..sort((a, b) => '${a['due_date'] ?? '9999'}${a['due_time'] ?? ''}'.compareTo('${b['due_date'] ?? '9999'}${b['due_time'] ?? ''}'));
    final sched = dueToday.where((t) => t['due_time'] != null).toList()
      ..sort((a, b) => a['due_time'].toString().compareTo(b['due_time'].toString()));
    final todayMins = minsOn(now);
    final hello = now.hour < 12 ? 'GOOD MORNING' : now.hour < 17 ? 'GOOD AFTERNOON' : 'GOOD EVENING';
    final motto = overdue > 0
        ? 'CLEAR ONE OVERDUE TASK TO RESET YOUR DAY.'
        : todayMins == 0 ? 'ONE FOCUS SESSION. MOMENTUM FOLLOWS.' : 'MAKE EVERY DAY COUNT.';

    final week = [for (var i = 6; i >= 0; i--) dayAgo(i)];
    final wm = week.map(minsOn).toList();
    final wTotal = wm.fold<int>(0, (a, b) => a + b);
    final prevTotal = [for (var i = 7; i < 14; i++) minsOn(dayAgo(i))].fold<int>(0, (a, b) => a + b);
    final maxM = wm.fold<int>(0, (a, b) => b > a ? b : a);
    final best = maxM == 0 ? '—' : _dn[week[wm.indexOf(maxM)].weekday - 1];

    Map<String, dynamic>? exam;
    var left = 0, tt = 0, td = 0;
    for (final e in examsA.valueOrNull ?? []) {
      if (e['exam_date'] == null) continue;
      final l = DateTime.parse(e['exam_date']).difference(DateTime(now.year, now.month, now.day)).inDays;
      if (l >= 0) {
        exam = e;
        left = l;
        for (final s in e['subjects'] as List) {
          for (final t in s['topics'] as List) { tt++; if (t['completed'] == true) td++; }
        }
        break;
      }
    }

    String mmss(int s) => '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';

    Widget tile(IconData icon, String label, String value, VoidCallback onTap) => Panel(
          onTap: onTap,
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(color: Pal.accent.withValues(alpha: .12), borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, color: Pal.accent, size: 18),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(value, style: appFont(16, w: FontWeight.w800)),
                Text(label, style: appFont(8, w: FontWeight.w500, color: Pal.text2), overflow: TextOverflow.ellipsis),
              ]),
            ),
          ]),
        );

    // ---------- Quick focus ----------
    Widget focusCard() {
      if (focus.active) {
        final p = focus.totalSec == 0 ? 0.0 : (1 - focus.left / focus.totalSec).clamp(0.0, 1.0);
        return Panel(
          glow: true,
          child: Column(children: [
            Row(children: [
              SizedBox(
                width: 76, height: 76,
                child: CircularProgressIndicator(value: p, strokeWidth: 7, strokeCap: StrokeCap.round),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(focus.isBreak ? 'BREAK' : (focus.paused ? 'PAUSED' : 'FOCUS SESSION'), style: appFont(10, color: Pal.text2)),
                  Text(mmss(focus.left), style: appFont(30, w: FontWeight.w800, color: Pal.accent)),
                ]),
              ),
            ]),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                child: focus.paused
                    ? GlowButton('Resume', Icons.play_arrow, () => ref.read(focusProvider.notifier).resume())
                    : OutlinedButton.icon(
                        onPressed: () => ref.read(focusProvider.notifier).pause(),
                        icon: const Icon(Icons.pause),
                        label: const Text('PAUSE')),
              ),
              const SizedBox(width: 10),
              OutlinedButton(
                onPressed: () async {
                  if (await confirm(context, 'Stop? Early stops are not recorded.', 'Stop') && mounted) {
                    ref.read(focusProvider.notifier).stop();
                  }
                },
                child: const Icon(Icons.stop),
              ),
            ]),
          ]),
        );
      }
      Widget opt(String label, int m, bool sel, VoidCallback onTap) => Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onTap,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: sel ? Pal.accent.withValues(alpha: .14) : Pal.elev,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: sel ? Pal.accent : Pal.border),
                ),
                child: Column(children: [
                  Text(m == 0 ? '—' : '$m', style: appFont(18, w: FontWeight.w800, color: sel ? Pal.accent : Pal.text)),
                  Text(label, style: appFont(8, w: FontWeight.w500, color: Pal.text2)),
                ]),
              ),
            ),
          );
      final custom = mins != 25 && mins != 50;
      return Panel(
        glow: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('READY TO FOCUS?', style: appFont(15, w: FontWeight.w800)),
          const SizedBox(height: 12),
          Row(children: [
            opt('POMODORO', 25, mins == 25, () => setState(() => _minsSel = 25)),
            const SizedBox(width: 8),
            opt('DEEP WORK', 50, mins == 50, () => setState(() => _minsSel = 50)),
            const SizedBox(width: 8),
            opt('CUSTOM', custom ? mins : 0, custom, () async {
              final v = await askText(context, 'Minutes (1-240)');
              final m = int.tryParse(v ?? '');
              if (m != null && m >= 1 && m <= 240) setState(() => _minsSel = m);
            }),
          ]),
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            isExpanded: true,
            // ignore: deprecated_member_use
            value: open.any((t) => t['id'] == _taskId) ? _taskId : null,
            decoration: const InputDecoration(labelText: 'TASK (OPTIONAL)'),
            items: [
              const DropdownMenuItem(value: null, child: Text('NO TASK')),
              for (final t in open) DropdownMenuItem(value: t['id'] as String, child: Text(t['title'], overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) => setState(() => _taskId = v),
          ),
          if (focus.offerBreak) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Pal.blue.withValues(alpha: .12), borderRadius: BorderRadius.circular(12)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(focus.saveFailed ? 'SESSION DONE, BUT SAVING FAILED.' : 'SESSION COMPLETE. TAKE A BREAK?',
                    style: appFont(10, color: focus.saveFailed ? Pal.danger : Pal.blue)),
                Row(children: [
                  TextButton(onPressed: () => ref.read(focusProvider.notifier).start(5, isBreak: true), child: const Text('5 MIN BREAK')),
                  TextButton(onPressed: () => ref.read(focusProvider.notifier).dismissOffer(), child: const Text('DISMISS')),
                ]),
              ]),
            ),
          ],
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: GlowButton('Start focus', Icons.play_arrow,
                () => ref.read(focusProvider.notifier).start(mins, taskId: _taskId)),
          ),
        ]),
      );
    }

    // ---------- Heatmap ----------
    Widget heatmap() {
      final mon = dayAgo(now.weekday - 1);
      final start = DateTime(mon.year, mon.month, mon.day - 77, 12);
      Color cell(int m) => m == 0 ? Pal.border.withValues(alpha: .6) : Pal.accent.withValues(alpha: m < 25 ? .28 : m < 60 ? .5 : m < 120 ? .75 : 1);
      return LayoutBuilder(builder: (_, c) {
        final size = ((c.maxWidth - 11 * 4) / 12).clamp(8.0, 22.0);
        return Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          for (var w = 0; w < 12; w++)
            Column(children: [
              for (var d = 0; d < 7; d++)
                Builder(builder: (_) {
                  final day = DateTime(start.year, start.month, start.day + w * 7 + d, 12);
                  final future = day.isAfter(now);
                  return Tooltip(
                    message: '${ymd(day)}: ${minsOn(day)} min',
                    child: Container(
                      width: size, height: size, margin: const EdgeInsets.only(bottom: 4),
                      decoration: BoxDecoration(color: future ? Colors.transparent : cell(minsOn(day)), borderRadius: BorderRadius.circular(3)),
                    ),
                  );
                }),
            ]),
        ]);
      });
    }

    // ---------- Daily goal ----------
    Widget goalCard() {
      final fg = settings['daily_focus_goal'] as int, tg = settings['daily_task_goal'] as int;
      final doneT = tasks
          .where((t) => t['status'] == 'completed' && t['updated_at'] != null && ymd(DateTime.parse(t['updated_at']).toLocal()) == today)
          .length;
      final sched = habits.where((h) => habitDays(h).contains(now.weekday)).toList();
      final hDone = sched.where((h) => (habitLogs[h['id']] ?? <String>{}).contains(today)).length;
      final fp = (todayMins / fg).clamp(0.0, 1.0), tp = (doneT / tg).clamp(0.0, 1.0);
      final reached = fp >= 1 && tp >= 1;
      Widget bar(String label, String value, double p) => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(label, style: appFont(9, color: Pal.text2))),
                Text(value, style: appFont(11, w: FontWeight.w800, color: p >= 1 ? Pal.accent : Pal.text)),
              ]),
              const SizedBox(height: 6),
              LinearProgressIndicator(value: p, minHeight: 7, borderRadius: BorderRadius.circular(4)),
            ]),
          );
      return Panel(
        glow: reached,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(reached ? 'GOAL REACHED. WELL DONE.' : 'TODAY\'S TARGETS', style: appFont(12, w: FontWeight.w800, color: reached ? Pal.accent : Pal.text))),
            if (reached) const Icon(Icons.emoji_events_outlined, color: Pal.accent),
          ]),
          const SizedBox(height: 12),
          bar('FOCUS', '${todayMins}M / ${fg}M', fp),
          bar('TASKS COMPLETED', '$doneT / $tg', tp),
          if (sched.isNotEmpty) bar('HABITS', '$hDone / ${sched.length}', hDone / sched.length),
        ]),
      );
    }

    // ---------- Daily progress meter ----------
    double scoreOn(DateTime d) {
      final k = ymd(d);
      // Only habits that already existed on that day count against it.
      final due = habits
          .where((h) =>
              habitDays(h).contains(d.weekday) &&
              (h['created_at'] == null || ymd(DateTime.parse(h['created_at']).toLocal()).compareTo(k) <= 0))
          .toList();
      return dayScore(
        focusMin: minsOn(d),
        focusGoal: settings['daily_focus_goal'] as int,
        tasksDone: tasks
            .where((t) =>
                t['status'] == 'completed' &&
                t['updated_at'] != null &&
                ymd(DateTime.parse(t['updated_at']).toLocal()) == k)
            .length,
        taskGoal: settings['daily_task_goal'] as int,
        habitsDone: due.where((h) => (habitLogs[h['id']] ?? <String>{}).contains(k)).length,
        habitsDue: due.length,
      );
    }

    // ---------- Reminders ----------
    final remsUp = remsAll.where((r) => r['done'] != true).toList()
      ..sort((a, b) => a['remind_at'].toString().compareTo(b['remind_at'].toString()));

    final insightLocal = overdue > 0
        ? 'You have $overdue overdue task${overdue == 1 ? '' : 's'}. Finish the oldest one first.'
        : todayMins == 0
            ? 'No focus session recorded today. Try a 25-minute session.'
            : 'You have focused $todayMins min today. Keep the streak going.';

    return RefreshIndicator(
      onRefresh: () async => refresh(),
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 100), children: [
        Row(children: [
          Image.asset('assets/icon/icon.png', height: 30),
          const SizedBox(width: 10),
          Text('DAYWISE', style: appFont(16, w: FontWeight.w800, color: Pal.accent)),
          const Spacer(),
          const LiveClock(),
        ]),
        const SizedBox(height: 8),
        Panel(
          color: Pal.blue,
          padding: const EdgeInsets.all(18),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('$hello${name.isEmpty ? '' : ',\n${name.toUpperCase()}'}', style: appFont(17, w: FontWeight.w800, color: Colors.white)),
                const SizedBox(height: 8),
                Text(motto, style: appFont(9, w: FontWeight.w500, color: Colors.white70)),
              ]),
            ),
            SizedBox(
              width: 88, height: 88,
              child: Stack(alignment: Alignment.center, children: [
                SizedBox.expand(
                  child: CircularProgressIndicator(
                    value: dueToday.isEmpty ? 0 : doneToday / dueToday.length, strokeWidth: 7, strokeCap: StrokeCap.round, color: Colors.white, backgroundColor: Colors.white24),
                ),
                Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(dueToday.isEmpty ? '—' : '$doneToday/${dueToday.length}', style: appFont(15, w: FontWeight.w800, color: Colors.white)),
                  Text('TASKS', style: appFont(8, w: FontWeight.w500, color: Colors.white70)),
                ]),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        focusCard(),
        const SectionTitle('Daily progress'),
        ProgressMeter(
          scores: week.map(scoreOn).toList(),
          labels: [for (final d in week) _dn[d.weekday - 1][0]],
        ),
        const SectionTitle('Daily goal'),
        goalCard(),
        const SectionTitle('Today at a glance'),
        LayoutBuilder(builder: (_, c) {
          final cols = c.maxWidth > 700 ? 4 : 2;
          final w = (c.maxWidth - (cols - 1) * 10) / cols;
          return Wrap(spacing: 10, runSpacing: 10, children: [
            SizedBox(width: w, child: tile(Icons.today, 'DUE TODAY', '$openDueToday', () => _go(1, filter: 1))),
            SizedBox(width: w, child: tile(Icons.warning_amber_rounded, 'OVERDUE', '$overdue', () => _go(1, filter: 3))),
            SizedBox(width: w, child: tile(Icons.timer_outlined, 'FOCUS TODAY', '${todayMins}M', _openFocus)),
            SizedBox(width: w, child: tile(Icons.local_fire_department_outlined, 'STUDY STREAK', '$streak D', _openFocus)),
          ]);
        }),
        const SectionTitle('Today\'s schedule'),
        Panel(
          child: sched.isEmpty
              ? EmptyView('Plan your first study session', 'Add a task with a time to see it here.',
                  icon: Icons.schedule, action: 'Add schedule', onAction: () => showTaskSheet(context, ref))
              : Column(children: [
                  for (final t in sched)
                    Builder(builder: (_) {
                      final h = int.parse((t['due_time'] as String).substring(0, 2)), m = int.parse((t['due_time'] as String).substring(3, 5));
                      final st = DateTime(now.year, now.month, now.day, h, m);
                      final en = st.add(Duration(minutes: (t['duration_min'] as int?) ?? 60));
                      final isNow = !now.isBefore(st) && now.isBefore(en) && t['status'] != 'completed';
                      return InkWell(
                        onTap: () => showTaskSheet(context, ref, t),
                        onLongPress: () async {
                          if (await confirm(context, 'Delete "${t['title']}"?') && mounted) {
                            await guard(context, () async {
                              await sb.from('tasks').delete().eq('id', t['id']);
                              ref.invalidate(tasksProvider);
                            });
                          }
                        },
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: isNow ? Pal.accent.withValues(alpha: .08) : null,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: isNow ? Pal.accent : Colors.transparent),
                          ),
                          child: Row(children: [
                            SizedBox(width: 72, child: Text(fmtTime(t['due_time']), style: appFont(9, color: isNow ? Pal.accent : Pal.text2))),
                            Container(width: 3, height: 34, color: prioColor(t['priority'])),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(t['title'].toString().toUpperCase(), overflow: TextOverflow.ellipsis,
                                    style: appFont(11, color: t['status'] == 'completed' ? Pal.text2 : Pal.text)
                                        .copyWith(decoration: t['status'] == 'completed' ? TextDecoration.lineThrough : null)),
                                const SizedBox(height: 4),
                                Wrap(spacing: 6, children: [
                                  Chip2('${(t['duration_min'] as int?) ?? 60} min', Pal.text2),
                                  Chip2(t['priority'], prioColor(t['priority'])),
                                  if (isNow) const Chip2('now', Pal.accent),
                                ]),
                              ]),
                            ),
                            Checkbox(
                              value: t['status'] == 'completed',
                              onChanged: (v) => guard(context, () => setTaskDone(ref, t, v == true)),
                            ),
                          ]),
                        ),
                      );
                    }),
                  Text('Tap to edit · long-press to delete', style: appFont(8, w: FontWeight.w400, color: Pal.text2)),
                ]),
        ),
        SectionTitle('Reminders', trailing: TextButton(onPressed: () => openPage(context, const RemindersPage(), title: 'Reminders'), child: const Text('VIEW ALL'))),
        if (remsUp.isEmpty)
          Panel(
            child: EmptyView('No reminders', 'Add something you must not forget.',
                icon: Icons.notifications_none, action: 'Add reminder', onAction: () => showReminderSheet(context, ref)),
          )
        else
          for (final r in remsUp.take(3))
            Panel(
              onTap: () => showReminderSheet(context, ref, r),
              padding: const EdgeInsets.all(14),
              child: Row(children: [
                Icon(Icons.notifications_none, color: reminderTime(r).isBefore(now) ? Pal.danger : Pal.blue),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(r['title'].toString().toUpperCase(), overflow: TextOverflow.ellipsis, style: appFont(11)),
                    const SizedBox(height: 3),
                    Text(fmtDT(reminderTime(r)), style: appFont(9, color: reminderTime(r).isBefore(now) ? Pal.danger : Pal.text2)),
                  ]),
                ),
                if (r['recurrence'] != 'none') Chip2(recLabel(r['recurrence']), Pal.accent),
              ]),
            ),
        const SectionTitle('AI productivity insights'),
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('RECORDED: ${open.length} OPEN · $overdue OVERDUE · ${todayMins}M FOCUS TODAY', style: appFont(9, color: Pal.blue)),
            const SizedBox(height: 8),
            Text(_ai ?? insightLocal, style: appFont(11, w: FontWeight.w400).copyWith(height: 1.5)),
            if (_aiErr != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_aiErr!, style: appFont(9, color: Pal.danger))),
            const SizedBox(height: 10),
            if (_aiBusy)
              const LinearProgressIndicator()
            else
              OutlinedButton.icon(
                onPressed: _insight,
                icon: const Icon(Icons.auto_awesome, size: 18),
                label: Text(_ai == null ? 'GENERATE AI INSIGHT' : 'REFRESH'),
              ),
          ]),
        ),
        SectionTitle('Upcoming tasks', trailing: TextButton(onPressed: () => _go(1, filter: 0), child: const Text('VIEW ALL'))),
        if (open.isEmpty)
          Panel(child: EmptyView('Your day is clear', 'Add your first task.', icon: Icons.task_alt, action: 'Add task', onAction: () => showTaskSheet(context, ref)))
        else
          for (final t in open.take(3))
            Panel(
              onTap: () => showTaskSheet(context, ref, t),
              padding: const EdgeInsets.fromLTRB(8, 8, 14, 8),
              child: Row(children: [
                Checkbox(
                  value: false,
                  onChanged: (_) => guard(context, () => setTaskDone(ref, t, true)),
                ),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t['title'].toString().toUpperCase(), overflow: TextOverflow.ellipsis, style: appFont(11)),
                    const SizedBox(height: 4),
                    Wrap(spacing: 6, runSpacing: 4, children: [
                      Chip2(t['priority'], prioColor(t['priority'])),
                      if (t['category'] != null) Chip2(t['category'], Pal.text2),
                      if (t['due_date'] != null) Chip2(t['due_date'], isOverdue(t) ? Pal.danger : Pal.text2),
                      if ((t['recurrence'] ?? 'none') != 'none') Chip2(recLabel(t['recurrence']), Pal.accent),
                      if (isOverdue(t)) const Chip2('overdue', Pal.danger),
                    ]),
                  ]),
                ),
              ]),
            ),
        const SectionTitle('Weekly focus'),
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (wTotal == 0)
              EmptyView('Start your first focus session', 'Your 7-day chart appears after your first session.', icon: Icons.bar_chart)
            else ...[
              Row(children: [
                Expanded(child: _kv('TOTAL', '${wTotal}M')),
                Expanded(child: _kv('AVG / DAY', '${(wTotal / 7).round()}M')),
                Expanded(child: _kv('BEST DAY', best)),
                Expanded(child: _kv('VS LAST WK', prevTotal == 0 ? 'N/A' : '${wTotal >= prevTotal ? '+' : ''}${(100 * (wTotal - prevTotal) / prevTotal).round()}%')),
              ]),
              const SizedBox(height: 16),
              SizedBox(
                height: 110,
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  for (var i = 0; i < 7; i++)
                    Expanded(
                      child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                        Text(wm[i] > 0 ? '${wm[i]}' : '', style: appFont(8, w: FontWeight.w400, color: Pal.text2)),
                        const SizedBox(height: 2),
                        Container(
                          height: wm[i] == 0 ? 3 : 66 * wm[i] / maxM,
                          margin: const EdgeInsets.symmetric(horizontal: 7),
                          decoration: BoxDecoration(
                            color: wm[i] == 0 ? Pal.border : Pal.accent.withValues(alpha: i == 6 ? 1 : .55),
                            borderRadius: BorderRadius.circular(4),
                            boxShadow: i == 6 && wm[i] > 0 ? [BoxShadow(color: Pal.accent.withValues(alpha: .4), blurRadius: 10)] : null,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(_dn[week[i].weekday - 1][0], style: appFont(9, w: FontWeight.w400, color: Pal.text2)),
                      ]),
                    ),
                ]),
              ),
            ],
          ]),
        ),
        const SectionTitle('Study streak'),
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Pal.blue, borderRadius: BorderRadius.circular(14)),
              child: Row(children: [
                const Icon(Icons.star_rounded, color: Colors.white, size: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('$points POINTS', style: appFont(18, w: FontWeight.w800, color: Colors.white)),
                    Text(
                        todayMins >= streakMinutes
                            ? '+10 EARNED TODAY'
                            : '${streakMinutes - todayMins} MORE MIN TODAY FOR +10',
                        style: appFont(9, color: Colors.white70)),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: _kv('CURRENT', '$streak D')),
              Expanded(child: _kv('LONGEST (90D)', '$longest D')),
              Expanded(child: _kv('THIS WEEK', '${week.where(active).length}/7')),
            ]),
            const SizedBox(height: 14),
            heatmap(),
            const SizedBox(height: 6),
            Text('STREAK DAY = 30+ MIN COMPLETED FOCUS = 10 POINTS · LAST 100 DAYS', style: appFont(8, w: FontWeight.w400, color: Pal.text2)),
          ]),
        ),
        const SectionTitle('Next exam'),
        if (exam == null)
          Panel(
            onTap: _openExams,
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              const Icon(Icons.add_circle_outline, color: Pal.accent),
              const SizedBox(width: 12),
              Expanded(child: Text('ADD AN EXAM TO TRACK YOUR PREPARATION.', style: appFont(10, w: FontWeight.w500))),
            ]),
          )
        else
          Panel(
            onTap: _openExams,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(exam['name'].toString().toUpperCase(), style: appFont(14, w: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(exam['exam_date'], style: appFont(9, color: Pal.text2)),
              const SizedBox(height: 10),
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text('$left', style: appFont(34, w: FontWeight.w800, color: Pal.accent)),
                const SizedBox(width: 8),
                Padding(padding: const EdgeInsets.only(bottom: 6), child: Text('DAYS REMAINING', style: appFont(9, color: Pal.text2))),
              ]),
              if (tt > 0) ...[
                const SizedBox(height: 10),
                LinearProgressIndicator(value: td / tt, minHeight: 6, borderRadius: BorderRadius.circular(3)),
                const SizedBox(height: 6),
                Text('PREPARATION: ${(100 * td / tt).round()}% · $td/$tt TOPICS', style: appFont(9, color: Pal.text2)),
              ] else
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('ADD TOPICS TO SEE PREPARATION.', style: appFont(9, w: FontWeight.w400, color: Pal.text2)),
                ),
            ]),
          ),
      ]),
    );
  }

  Widget _kv(String k, String v) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(v, style: appFont(15, w: FontWeight.w800)),
        const SizedBox(height: 2),
        Text(k, style: appFont(8, w: FontWeight.w500, color: Pal.text2)),
      ]);
}
