import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logic.dart';
import '../providers.dart';
import '../task_sheet.dart';
import '../theme.dart';
import '../widgets.dart';

class TasksPage extends ConsumerStatefulWidget {
  const TasksPage({super.key});
  @override
  ConsumerState<TasksPage> createState() => _TasksState();
}

class _TasksState extends ConsumerState<TasksPage> {
  int sort = 0; // 0 deadline, 1 priority, 2 created
  String q = '';
  static const _filters = ['ALL', 'TODAY', 'UPCOMING', 'OVERDUE', 'COMPLETED'];

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(tasksProvider);
    final f = ref.watch(taskFilterProvider);
    final today = ymd(DateTime.now());
    bool open(Map t) => t['status'] == 'not_started' || t['status'] == 'in_progress';
    return async.when(
      loading: () => const Skeleton(),
      error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(tasksProvider)),
      data: (rows) {
        final list = rows.where((t) {
          switch (f) {
            case 1: return t['due_date'] == today && t['status'] != 'cancelled';
            case 2: return open(t) && (t['due_date'] == null || (t['due_date'] as String).compareTo(today) > 0);
            case 3: return isOverdue(t);
            case 4: return t['status'] == 'completed';
            default: return t['status'] != 'cancelled';
          }
        }).where((t) {
          final s = '${t['title']} ${t['category'] ?? ''}'.toLowerCase();
          return s.contains(q);
        }).toList();
        int pr(Map t) => switch (t['priority']) { 'urgent' => 0, 'high' => 1, 'medium' => 2, _ => 3 };
        list.sort((a, b) => switch (sort) {
              1 => pr(a).compareTo(pr(b)),
              2 => b['created_at'].toString().compareTo(a['created_at'].toString()),
              _ => '${a['due_date'] ?? '9999'}${a['due_time'] ?? ''}'.compareTo('${b['due_date'] ?? '9999'}${b['due_time'] ?? ''}'),
            });
        return Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text('MY TASKS', style: appFont(20, w: FontWeight.w800))),
                PopupMenuButton<int>(
                  tooltip: 'Sort',
                  icon: const Icon(Icons.sort),
                  onSelected: (v) => setState(() => sort = v),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 0, child: Text('DEADLINE')),
                    PopupMenuItem(value: 1, child: Text('PRIORITY')),
                    PopupMenuItem(value: 2, child: Text('CREATED')),
                  ],
                ),
              ]),
              const SizedBox(height: 8),
              SizedBox(
                height: 38,
                child: ListView(scrollDirection: Axis.horizontal, children: [
                  for (var i = 0; i < _filters.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(_filters[i]),
                        selected: f == i,
                        onSelected: (_) => ref.read(taskFilterProvider.notifier).state = i,
                      ),
                    ),
                ]),
              ),
              const SizedBox(height: 8),
              TextField(
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'SEARCH TASKS', isDense: true),
                onChanged: (v) => setState(() => q = v.toLowerCase()),
              ),
            ]),
          ),
          Expanded(
            child: list.isEmpty
                ? EmptyView(f == 4 ? 'Nothing completed yet' : 'Your day is clear', 'Add your first task.',
                    icon: Icons.task_alt, action: 'Add task', onAction: () => showTaskSheet(context, ref))
                : ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 100), children: [
                    for (final t in list)
                      Dismissible(
                        key: ValueKey(t['id']),
                        direction: DismissDirection.endToStart,
                        background: Container(
                          margin: const EdgeInsets.symmetric(vertical: 6),
                          decoration: BoxDecoration(color: Pal.danger, borderRadius: BorderRadius.circular(16)),
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 20),
                          child: const Icon(Icons.delete, color: Pal.onAccent),
                        ),
                        confirmDismiss: (_) => confirm(context, 'Delete "${t['title']}"?'),
                        onDismissed: (_) => guard(context, () async {
                          await sb.from('tasks').delete().eq('id', t['id']);
                          ref.invalidate(tasksProvider);
                        }),
                        child: Card(
                          clipBehavior: Clip.antiAlias,
                          child: Container(
                            decoration: BoxDecoration(border: Border(left: BorderSide(color: prioColor(t['priority']), width: 4))),
                            child: ListTile(
                              onTap: () => showTaskSheet(context, ref, t),
                              leading: Checkbox(
                                value: t['status'] == 'completed',
                                onChanged: (v) => guard(context, () => setTaskDone(ref, t, v == true)),
                              ),
                              title: Text(
                                t['title'].toString().toUpperCase(),
                                style: appFont(12, color: t['status'] == 'completed' ? Pal.text2 : Pal.text)
                                    .copyWith(decoration: t['status'] == 'completed' ? TextDecoration.lineThrough : null),
                              ),
                              subtitle: Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Wrap(spacing: 6, runSpacing: 4, children: [
                                  Chip2(t['priority'], prioColor(t['priority'])),
                                  if (t['category'] != null) Chip2(t['category'], Pal.text2),
                                  if (t['due_date'] != null)
                                    Chip2('${t['due_date']}${t['due_time'] != null ? ' ${fmtTime(t['due_time'])}' : ''}',
                                        isOverdue(t) ? Pal.danger : Pal.text2),
                                  if ((t['recurrence'] ?? 'none') != 'none') Chip2(recLabel(t['recurrence']), Pal.accent),
                                  if (t['remind_before_min'] != null) const Chip2('reminder', Pal.blue),
                                  if (isOverdue(t)) const Chip2('overdue', Pal.danger),
                                ]),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ]),
          ),
        ]);
      },
    );
  }
}
