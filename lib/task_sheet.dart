import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'logic.dart';
import 'providers.dart';
import 'theme.dart';
import 'widgets.dart';

Future<void> showTaskSheet(BuildContext context, WidgetRef ref, [Map<String, dynamic>? t, DateTime? presetDate]) {
  final title = TextEditingController(text: t?['title']);
  final notes = TextEditingController(text: t?['notes']);
  final cat = TextEditingController(text: t?['category']);
  final dur = TextEditingController(text: t?['duration_min']?.toString() ?? '');
  String prio = t?['priority'] ?? 'medium';
  DateTime? due = t == null ? presetDate : (t['due_date'] == null ? null : DateTime.parse(t['due_date']));
  String rec = t?['recurrence'] ?? 'none';
  int? remind = t?['remind_before_min'];
  TimeOfDay? time = t?['due_time'] == null
      ? null
      : TimeOfDay(hour: int.parse((t!['due_time'] as String).substring(0, 2)), minute: int.parse((t['due_time'] as String).substring(3, 5)));
  String? err;
  final prios = ['low', 'medium', 'high', if (prio == 'urgent') 'urgent'];

  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(c).bottom + 20),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t == null ? 'NEW TASK' : 'EDIT TASK', style: appFont(16, color: Pal.accent)),
            const SizedBox(height: 16),
            TextField(controller: title, autofocus: t == null, decoration: const InputDecoration(labelText: 'TITLE')),
            const SizedBox(height: 12),
            TextField(controller: notes, maxLines: 2, decoration: const InputDecoration(labelText: 'DESCRIPTION (OPTIONAL)')),
            const SizedBox(height: 14),
            Wrap(spacing: 8, children: [
              for (final p in prios)
                ChoiceChip(label: Text(p.toUpperCase()), selected: prio == p, onSelected: (_) => set(() => prio = p)),
            ]),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              TextButton.icon(
                icon: const Icon(Icons.event, size: 18),
                label: Text(due == null ? 'NO DATE' : ymd(due!)),
                onPressed: () async {
                  final d = await showDatePicker(
                    context: c,
                    initialDate: due ?? DateTime.now(),
                    firstDate: DateTime.now().subtract(const Duration(days: 365)),
                    lastDate: DateTime.now().add(const Duration(days: 3650)),
                  );
                  if (d != null) set(() => due = d);
                },
              ),
              TextButton.icon(
                icon: const Icon(Icons.schedule, size: 18),
                label: Text(time == null ? 'NO TIME' : time!.format(c)),
                onPressed: () async {
                  final v = await showTimePicker(context: c, initialTime: time ?? TimeOfDay.now());
                  if (v != null) set(() => time = v);
                },
              ),
              if (due != null || time != null)
                TextButton(onPressed: () => set(() { due = null; time = null; }), child: const Text('CLEAR')),
            ]),
            const SizedBox(height: 10),
            Text('REPEAT', style: appFont(9, color: Pal.text2)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 4, children: [
              for (final r in recurrences)
                ChoiceChip(label: Text(recLabel(r)), selected: rec == r, onSelected: (_) => set(() => rec = r)),
            ]),
            const SizedBox(height: 10),
            Text('REMINDER', style: appFont(9, color: Pal.text2)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 4, children: [
              for (final o in const <(int?, String)>[(null, 'NONE'), (0, 'AT TIME'), (10, '10 MIN BEFORE'), (60, '1 HOUR BEFORE'), (1440, '1 DAY BEFORE')])
                ChoiceChip(label: Text(o.$2), selected: remind == o.$1, onSelected: (_) => set(() => remind = o.$1)),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: TextField(controller: cat, decoration: const InputDecoration(labelText: 'CATEGORY'))),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: dur,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'MINUTES'),
                ),
              ),
            ]),
            if (err != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(err!, style: appFont(10, color: Pal.danger))),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () async {
                  if (title.text.trim().isEmpty) {
                    set(() => err = 'Enter a title.');
                    return;
                  }
                  final minutes = int.tryParse(dur.text.trim());
                  if (dur.text.trim().isNotEmpty && (minutes == null || minutes < 1)) {
                    set(() => err = 'Minutes must be a positive number.');
                    return;
                  }
                  final d = due ?? ((time != null || rec != 'none' || remind != null) ? DateTime.now() : null);
                  final data = {
                    'title': title.text.trim(),
                    'notes': notes.text.trim().isEmpty ? null : notes.text.trim(),
                    'priority': prio,
                    'due_date': d == null ? null : ymd(d),
                    'due_time': time == null
                        ? null
                        : '${time!.hour.toString().padLeft(2, '0')}:${time!.minute.toString().padLeft(2, '0')}:00',
                    'category': cat.text.trim().isEmpty ? null : cat.text.trim(),
                    'duration_min': minutes,
                    'recurrence': rec,
                    'remind_before_min': remind,
                  };
                  try {
                    if (t == null) {
                      await sb.from('tasks').insert(data);
                    } else {
                      await sb.from('tasks').update(data).eq('id', t['id']);
                    }
                    ref.invalidate(tasksProvider);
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
