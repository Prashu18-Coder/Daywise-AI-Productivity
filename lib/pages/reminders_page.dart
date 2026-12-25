import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logic.dart';
import '../providers.dart';
import '../theme.dart';
import '../widgets.dart';

Future<void> showReminderSheet(BuildContext context, WidgetRef ref, [Map<String, dynamic>? r, DateTime? date]) {
  final title = TextEditingController(text: r?['title']);
  final note = TextEditingController(text: r?['note']);
  final base = r == null ? null : reminderTime(r);
  DateTime day = base ?? date ?? DateTime.now();
  TimeOfDay time = base != null
      ? TimeOfDay(hour: base.hour, minute: base.minute)
      : (date != null ? const TimeOfDay(hour: 9, minute: 0) : TimeOfDay.fromDateTime(DateTime.now().add(const Duration(hours: 1))));
  String rec = r?['recurrence'] ?? 'none';
  String? err;

  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(c).bottom + 20),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(r == null ? 'NEW REMINDER' : 'EDIT REMINDER', style: appFont(16, color: Pal.accent)),
            const SizedBox(height: 16),
            TextField(controller: title, autofocus: r == null, decoration: const InputDecoration(labelText: 'REMIND ME TO…')),
            const SizedBox(height: 12),
            TextField(controller: note, maxLines: 2, decoration: const InputDecoration(labelText: 'NOTE (OPTIONAL)')),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              TextButton.icon(
                icon: const Icon(Icons.event, size: 18),
                label: Text(ymd(day)),
                onPressed: () async {
                  final d = await showDatePicker(
                    context: c,
                    initialDate: day,
                    firstDate: DateTime.now().subtract(const Duration(days: 365)),
                    lastDate: DateTime.now().add(const Duration(days: 3650)),
                  );
                  if (d != null) set(() => day = d);
                },
              ),
              TextButton.icon(
                icon: const Icon(Icons.schedule, size: 18),
                label: Text(time.format(c)),
                onPressed: () async {
                  final v = await showTimePicker(context: c, initialTime: time);
                  if (v != null) set(() => time = v);
                },
              ),
            ]),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 4, children: [
              for (final x in recurrences)
                ChoiceChip(label: Text(recLabel(x)), selected: rec == x, onSelected: (_) => set(() => rec = x)),
            ]),
            if (err != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(err!, style: appFont(10, color: Pal.danger))),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () async {
                  if (title.text.trim().isEmpty) {
                    set(() => err = 'Enter what to be reminded about.');
                    return;
                  }
                  final at = DateTime(day.year, day.month, day.day, time.hour, time.minute);
                  final data = {
                    'title': title.text.trim(),
                    'note': note.text.trim().isEmpty ? null : note.text.trim(),
                    'remind_at': at.toUtc().toIso8601String(),
                    'recurrence': rec,
                    'done': false,
                  };
                  try {
                    if (r == null) {
                      await sb.from('reminders').insert(data);
                    } else {
                      await sb.from('reminders').update(data).eq('id', r['id']);
                    }
                    ref.invalidate(remindersProvider);
                    if (c.mounted) Navigator.pop(c);
                  } catch (e) {
                    set(() => err = 'Could not save: $e');
                  }
                },
                child: const Text('SAVE'),
              ),
            ),
          ]),
        ),
      ),
    ),
  );
}

class RemindersPage extends ConsumerWidget {
  const RemindersPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(remindersProvider);
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showReminderSheet(context, ref),
        icon: const Icon(Icons.add_alert_outlined),
        label: const Text('REMINDER'),
      ),
      body: async.when(
        loading: () => const Skeleton(),
        error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(remindersProvider)),
        data: (rows) {
          final open = rows.where((r) => r['done'] != true).toList();
          final done = rows.where((r) => r['done'] == true).toList().reversed.toList();
          final now = DateTime.now();
          Widget tile(Map<String, dynamic> r) {
            final at = reminderTime(r);
            final late = r['done'] != true && at.isBefore(now);
            return Dismissible(
              key: ValueKey(r['id']),
              direction: DismissDirection.endToStart,
              background: Container(
                margin: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(color: Pal.danger, borderRadius: BorderRadius.circular(16)),
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.only(right: 20),
                child: const Icon(Icons.delete, color: Pal.onAccent),
              ),
              confirmDismiss: (_) => confirm(context, 'Delete "${r['title']}"?'),
              onDismissed: (_) => guard(context, () async {
                await sb.from('reminders').delete().eq('id', r['id']);
                ref.invalidate(remindersProvider);
              }),
              child: Card(
                child: ListTile(
                  onTap: () => showReminderSheet(context, ref, r),
                  leading: Checkbox(
                    value: r['done'] == true,
                    onChanged: (v) => guard(context, () async {
                      await sb.from('reminders').update({'done': v == true}).eq('id', r['id']);
                      ref.invalidate(remindersProvider);
                    }),
                  ),
                  title: Text(r['title'].toString().toUpperCase(),
                      style: appFont(12, color: r['done'] == true ? Pal.text2 : Pal.text)
                          .copyWith(decoration: r['done'] == true ? TextDecoration.lineThrough : null)),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Wrap(spacing: 6, runSpacing: 4, children: [
                      Chip2(fmtDT(at), late ? Pal.danger : Pal.text2),
                      if (r['recurrence'] != 'none') Chip2(recLabel(r['recurrence']), Pal.accent),
                      if (late) const Chip2('missed', Pal.danger),
                    ]),
                  ),
                ),
              ),
            );
          }

          return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
            Text('REMINDERS', style: appFont(20, w: FontWeight.w800)),
            const SizedBox(height: 4),
            Text('Alerts appear while Daywise is open. Tasks can also carry a reminder.',
                style: appFont(9, w: FontWeight.w400, color: Pal.text2)),
            if (rows.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 60),
                child: EmptyView('No reminders yet', 'Add one for anything you must not forget.', icon: Icons.notifications_none),
              ),
            if (open.isNotEmpty) const SectionTitle('Upcoming'),
            for (final r in open) tile(r),
            if (done.isNotEmpty) const SectionTitle('Done'),
            for (final r in done.take(15)) tile(r),
          ]);
        },
      ),
    );
  }
}
