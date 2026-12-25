import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import '../theme.dart';
import '../widgets.dart';

const _wdShort = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

List<int> habitDays(Map h) => List<int>.from((h['days'] as List?) ?? [1, 2, 3, 4, 5, 6, 7]);

/// Day-by-day logs per habit id.
Map<String, Set<String>> logsByHabit(Rows logs) {
  final m = <String, Set<String>>{};
  for (final l in logs) {
    (m[l['habit_id']] ??= <String>{}).add(l['day'] as String);
  }
  return m;
}

/// Consecutive scheduled days completed, ending today (or the last scheduled day if today is still open).
int habitStreak(Map h, Set<String> logs) {
  final days = habitDays(h);
  if (days.isEmpty) return 0;
  final n = DateTime.now();
  var d = DateTime(n.year, n.month, n.day);
  if (days.contains(d.weekday) && !logs.contains(ymd(d))) d = DateTime(d.year, d.month, d.day - 1);
  var s = 0;
  for (var i = 0; i < 400; i++) {
    if (!days.contains(d.weekday)) {
      d = DateTime(d.year, d.month, d.day - 1);
      continue;
    }
    if (!logs.contains(ymd(d))) break;
    s++;
    d = DateTime(d.year, d.month, d.day - 1);
  }
  return s;
}

Future<void> toggleHabitDay(WidgetRef ref, Map h, DateTime day, bool done) async {
  final k = ymd(day);
  if (done) {
    await sb.from('habit_logs').delete().eq('habit_id', h['id']).eq('day', k);
  } else {
    await sb.from('habit_logs').upsert({'habit_id': h['id'], 'day': k}, onConflict: 'habit_id,day');
  }
  ref.invalidate(habitLogsProvider);
}

Future<void> showHabitSheet(BuildContext context, WidgetRef ref, [Map<String, dynamic>? h]) {
  final name = TextEditingController(text: h?['name']);
  final days = h == null ? <int>{1, 2, 3, 4, 5, 6, 7} : habitDays(h).toSet();
  String? err;
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(c).bottom + 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(h == null ? 'NEW HABIT' : 'EDIT HABIT', style: appFont(16, color: Pal.accent)),
          const SizedBox(height: 16),
          TextField(controller: name, autofocus: h == null, decoration: const InputDecoration(labelText: 'HABIT (E.G. READ 20 PAGES)')),
          const SizedBox(height: 14),
          Text('REPEAT ON', style: appFont(9, color: Pal.text2)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, children: [
            for (var i = 1; i <= 7; i++)
              FilterChip(
                label: Text(_wdShort[i - 1]),
                selected: days.contains(i),
                onSelected: (v) => set(() => v ? days.add(i) : days.remove(i)),
              ),
          ]),
          if (err != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(err!, style: appFont(10, color: Pal.danger))),
          const SizedBox(height: 16),
          Row(children: [
            if (h != null)
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: OutlinedButton(
                  onPressed: () async {
                    if (await confirm(c, 'Delete "${h['name']}" and its history?') && c.mounted) {
                      await guard(c, () async {
                        await sb.from('habits').delete().eq('id', h['id']);
                        ref.invalidate(habitsProvider);
                        ref.invalidate(habitLogsProvider);
                      });
                      if (c.mounted) Navigator.pop(c);
                    }
                  },
                  child: const Icon(Icons.delete_outline),
                ),
              ),
            Expanded(
              child: FilledButton(
                onPressed: () async {
                  if (name.text.trim().isEmpty) return set(() => err = 'Enter a name.');
                  if (days.isEmpty) return set(() => err = 'Pick at least one day.');
                  final data = {'name': name.text.trim(), 'days': (days.toList()..sort())};
                  try {
                    if (h == null) {
                      await sb.from('habits').insert(data);
                    } else {
                      await sb.from('habits').update(data).eq('id', h['id']);
                    }
                    ref.invalidate(habitsProvider);
                    if (c.mounted) Navigator.pop(c);
                  } catch (e) {
                    set(() => err = 'Could not save: $e');
                  }
                },
                child: const Text('SAVE'),
              ),
            ),
          ]),
        ]),
      ),
    ),
  );
}

class HabitsPage extends ConsumerWidget {
  const HabitsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final habitsA = ref.watch(habitsProvider);
    final logsA = ref.watch(habitLogsProvider);
    if (habitsA.hasError) return ErrorView(error: habitsA.error, onRetry: () => ref.invalidate(habitsProvider));
    if (!habitsA.hasValue || !logsA.hasValue) return const Skeleton();
    final habits = habitsA.value!;
    final logs = logsByHabit(logsA.value!);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final todays = habits.where((h) => habitDays(h).contains(today.weekday)).toList();
    final doneToday = todays.where((h) => (logs[h['id']] ?? {}).contains(ymd(today))).length;

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showHabitSheet(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('HABIT'),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(habitsProvider);
          ref.invalidate(habitLogsProvider);
        },
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 100), children: [
          Text('HABITS', style: appFont(20, w: FontWeight.w800)),
          const SizedBox(height: 10),
          Panel(
            glow: todays.isNotEmpty && doneToday == todays.length,
            child: Row(children: [
              SizedBox(
                width: 64, height: 64,
                child: Stack(alignment: Alignment.center, children: [
                  SizedBox.expand(
                    child: CircularProgressIndicator(
                        value: todays.isEmpty ? 0 : doneToday / todays.length, strokeWidth: 6, strokeCap: StrokeCap.round),
                  ),
                  Text(todays.isEmpty ? '—' : '$doneToday/${todays.length}', style: appFont(12, w: FontWeight.w800)),
                ]),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(todays.isEmpty ? 'NO HABITS SCHEDULED TODAY' : (doneToday == todays.length ? 'ALL HABITS DONE TODAY' : 'HABITS DONE TODAY'),
                      style: appFont(11, w: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text('Tap the circle to check in. Tap a past dot to fix a day.', style: appFont(8, w: FontWeight.w400, color: Pal.text2)),
                ]),
              ),
            ]),
          ),
          if (habits.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 40),
              child: EmptyView('No habits yet', 'Build a daily routine: reading, revision, exercise…',
                  icon: Icons.repeat, action: 'Add habit', onAction: () => showHabitSheet(context, ref)),
            ),
          for (final h in habits)
            Builder(builder: (_) {
              final set = logs[h['id']] ?? <String>{};
              final days = habitDays(h);
              final sched = days.contains(today.weekday);
              final done = set.contains(ymd(today));
              final streak = habitStreak(h, set);
              return Panel(
                onTap: () => showHabitSheet(context, ref, h),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(h['name'].toString().toUpperCase(), style: appFont(12, w: FontWeight.w800)),
                        const SizedBox(height: 4),
                        Wrap(spacing: 6, children: [
                          Chip2('$streak day streak', streak > 0 ? Pal.accent : Pal.text2),
                          if (days.length < 7) Chip2(days.map((d) => _wdShort[d - 1]).join(' '), Pal.text2),
                        ]),
                      ]),
                    ),
                    IconButton(
                      tooltip: done ? 'Undo today' : 'Mark done today',
                      iconSize: 34,
                      color: done ? Pal.accent : Pal.text2,
                      icon: Icon(done ? Icons.check_circle : Icons.radio_button_unchecked),
                      onPressed: () => guard(context, () => toggleHabitDay(ref, h, today, done)),
                    ),
                  ]),
                  const SizedBox(height: 10),
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    for (var i = 6; i >= 0; i--)
                      Builder(builder: (_) {
                        final d = DateTime(today.year, today.month, today.day - i);
                        final on = set.contains(ymd(d));
                        final isSched = days.contains(d.weekday);
                        return InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => guard(context, () => toggleHabitDay(ref, h, d, on)),
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Column(children: [
                              Text(_wdShort[d.weekday - 1], style: appFont(8, w: FontWeight.w400, color: Pal.text2)),
                              const SizedBox(height: 4),
                              Container(
                                width: 22, height: 22,
                                decoration: BoxDecoration(
                                  color: on ? Pal.accent : Colors.transparent,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: on ? Pal.accent : (isSched ? Pal.text2 : Pal.border), width: isSched ? 1.5 : 1),
                                ),
                                child: on ? const Icon(Icons.check, size: 15, color: Pal.onAccent) : null,
                              ),
                            ]),
                          ),
                        );
                      }),
                  ]),
                  if (!sched) Padding(padding: const EdgeInsets.only(top: 4), child: Text('REST DAY TODAY', style: appFont(8, w: FontWeight.w400, color: Pal.text2))),
                ]),
              );
            }),
        ]),
      ),
    );
  }
}
