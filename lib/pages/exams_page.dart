import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import '../theme.dart';
import '../widgets.dart';

class ExamsPage extends ConsumerWidget {
  const ExamsPage({super.key});

  Future<void> _mutate(BuildContext c, WidgetRef ref, Future<void> Function() f) =>
      guard(c, () async { await f(); ref.invalidate(examsProvider); });

  Future<void> _addExam(BuildContext c, WidgetRef ref) async {
    final name = await askText(c, 'Exam name (e.g. GATE 2027)');
    if (name == null || !c.mounted) return;
    final d = await showDatePicker(
      context: c,
      helpText: 'Exam date (cancel to skip)',
      initialDate: DateTime.now().add(const Duration(days: 90)),
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 3650)),
    );
    if (!c.mounted) return;
    await _mutate(c, ref, () => sb.from('exams').insert({'name': name, 'exam_date': d == null ? null : ymd(d)}));
  }

  Widget _subject(BuildContext c, WidgetRef ref, Map<String, dynamic> s) {
    final cs = Theme.of(c).colorScheme;
    final topics = List<Map<String, dynamic>>.from(s['topics'] as List);
    final done = topics.where((t) => t['completed'] == true).length;
    return ExpansionTile(
      shape: const Border(),
      collapsedShape: const Border(),
      title: Text(s['name'], style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: topics.isEmpty
          ? const Text('No topics yet')
          : Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                LinearProgressIndicator(value: done / topics.length, minHeight: 5, borderRadius: BorderRadius.circular(3)),
                const SizedBox(height: 4),
                Text('$done/${topics.length} topics · ${(100 * done / topics.length).round()}%',
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
              ]),
            ),
      children: [
        for (final t in topics)
          CheckboxListTile(
            dense: true,
            value: t['completed'] == true,
            title: Text(t['name']),
            subtitle: t['needs_revision'] == true ? Text('Needs revision', style: TextStyle(color: cs.error)) : null,
            secondary: IconButton(
              tooltip: 'Flag for revision',
              icon: Icon(t['needs_revision'] == true ? Icons.flag : Icons.flag_outlined,
                  color: t['needs_revision'] == true ? cs.error : null),
              onPressed: () => _mutate(c, ref, () => sb.from('topics').update({'needs_revision': t['needs_revision'] != true}).eq('id', t['id'])),
            ),
            onChanged: (v) => _mutate(c, ref, () => sb.from('topics').update({'completed': v == true}).eq('id', t['id'])),
          ),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          TextButton.icon(
            icon: const Icon(Icons.add, size: 18),
            onPressed: () async {
              final n = await askText(c, 'New topic');
              if (n != null && c.mounted) await _mutate(c, ref, () => sb.from('topics').insert({'subject_id': s['id'], 'name': n}));
            },
            label: const Text('Topic'),
          ),
          TextButton(
            onPressed: () async {
              if (await confirm(c, 'Delete subject "${s['name']}"?') && c.mounted) {
                await _mutate(c, ref, () => sb.from('subjects').delete().eq('id', s['id']));
              }
            },
            child: const Text('Delete subject'),
          ),
        ]),
      ],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final async = ref.watch(examsProvider);
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addExam(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('New exam'),
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(examsProvider)),
        data: (rows) => ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 90), children: [
          Text('Study & Exams', style: appFont(22)),
          const SizedBox(height: 12),
          if (rows.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 60),
              child: EmptyView('No exams yet', 'Add an exam, then your own subjects and topics.', icon: Icons.school_outlined),
            ),
          for (final e in rows) ...[
            Builder(builder: (_) {
              final subs = List<Map<String, dynamic>>.from(e['subjects'] as List);
              var tt = 0, td = 0;
              for (final s in subs) {
                for (final t in s['topics'] as List) {
                  tt++;
                  if (t['completed'] == true) td++;
                }
              }
              final left = e['exam_date'] == null
                  ? null
                  : DateTime.parse(e['exam_date']).difference(DateTime.now()).inDays + 1;
              return Card(
                child: ExpansionTile(
                  shape: const Border(),
                  collapsedShape: const Border(),
                  tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  title: Text(e['name'], style: Theme.of(context).textTheme.titleMedium),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        if (left != null)
                          Chip2(left >= 0 ? '$left days left' : 'passed', left >= 0 ? cs.primary : cs.onSurfaceVariant),
                        if (left == null) Chip2('no date', cs.onSurfaceVariant),
                        const SizedBox(width: 8),
                        Text(tt == 0 ? 'No topics' : '${(100 * td / tt).round()}% syllabus',
                            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                      ]),
                      if (tt > 0) ...[
                        const SizedBox(height: 8),
                        LinearProgressIndicator(value: td / tt, minHeight: 6, borderRadius: BorderRadius.circular(3)),
                      ],
                    ]),
                  ),
                  children: [
                    const Divider(height: 1),
                    for (final s in subs) _subject(context, ref, s),
                    Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                      TextButton.icon(
                        icon: const Icon(Icons.add, size: 18),
                        onPressed: () async {
                          final n = await askText(context, 'New subject');
                          if (n != null && context.mounted) await _mutate(context, ref, () => sb.from('subjects').insert({'exam_id': e['id'], 'name': n}));
                        },
                        label: const Text('Subject'),
                      ),
                      TextButton(
                        onPressed: () async {
                          if (await confirm(context, 'Delete exam "${e['name']}"?') && context.mounted) {
                            await _mutate(context, ref, () => sb.from('exams').delete().eq('id', e['id']));
                          }
                        },
                        child: Text('Delete exam', style: TextStyle(color: cs.error)),
                      ),
                    ]),
                  ],
                ),
              );
            }),
          ],
        ]),
      ),
    );
  }
}
