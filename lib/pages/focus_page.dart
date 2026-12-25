// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../focus_controller.dart';
import '../providers.dart';
import '../theme.dart';
import '../widgets.dart';

class FocusPage extends ConsumerStatefulWidget {
  const FocusPage({super.key});
  @override
  ConsumerState<FocusPage> createState() => _FocusState();
}

class _FocusState extends ConsumerState<FocusPage> {
  int _minutes = 25;
  String? _subject, _task;

  @override
  Widget build(BuildContext context) {
    final f = ref.watch(focusProvider);
    final ctl = ref.read(focusProvider.notifier);
    final left = f.active ? f.left : _minutes * 60;
    final total = f.active ? f.totalSec : _minutes * 60;
    final progress = f.active && total > 0 ? (1 - left / total).clamp(0.0, 1.0) : 0.0;
    final mm = (left ~/ 60).toString().padLeft(2, '0'), ss = (left % 60).toString().padLeft(2, '0');
    final subjects = <DropdownMenuItem<String?>>[
      const DropdownMenuItem(value: null, child: Text('NO SUBJECT')),
      for (final e in ref.watch(examsProvider).valueOrNull ?? [])
        for (final s in e['subjects'] as List)
          DropdownMenuItem(value: s['id'] as String, child: Text('${e['name']} · ${s['name']}'.toUpperCase(), overflow: TextOverflow.ellipsis)),
    ];
    final openTasks = (ref.watch(tasksProvider).valueOrNull ?? [])
        .where((t) => t['status'] == 'not_started' || t['status'] == 'in_progress')
        .toList();
    final sessions = (ref.watch(sessionsProvider).valueOrNull ?? []).where((s) => s['kind'] == 'focus').toList()
      ..sort((a, b) => b['started_at'].toString().compareTo(a['started_at'].toString()));
    final today = ymd(DateTime.now());
    final todayMins = sessions
        .where((s) => ymd(DateTime.parse(s['started_at']).toLocal()) == today)
        .fold<int>(0, (a, s) => a + (s['minutes'] as int));
    final totalMins = sessions.fold<int>(0, (a, s) => a + (s['minutes'] as int));

    return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 100), children: [
      Text('FOCUS', style: appFont(20, w: FontWeight.w800)),
      const SizedBox(height: 20),
      Center(
        child: SizedBox(
          width: 250, height: 250,
          child: Stack(alignment: Alignment.center, children: [
            Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: f.active ? [BoxShadow(color: Pal.accent.withValues(alpha: .18), blurRadius: 40)] : null,
              ),
            ),
            SizedBox.expand(child: CircularProgressIndicator(value: progress, strokeWidth: 10, strokeCap: StrokeCap.round)),
            Column(mainAxisSize: MainAxisSize.min, children: [
              Text('$mm:$ss', style: appFont(44, w: FontWeight.w800, color: Pal.accent)),
              const SizedBox(height: 4),
              Text(f.active ? (f.isBreak ? 'BREAK' : f.paused ? 'PAUSED' : 'STAY WITH IT') : 'READY',
                  style: appFont(10, color: Pal.text2)),
            ]),
          ]),
        ),
      ),
      const SizedBox(height: 22),
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Column(children: [
            if (!f.active) ...[
              Wrap(alignment: WrapAlignment.center, spacing: 8, children: [
                for (final m in [15, 25, 50])
                  ChoiceChip(label: Text('$m MIN'), selected: _minutes == m, onSelected: (_) => setState(() => _minutes = m)),
                ChoiceChip(
                  label: Text([15, 25, 50].contains(_minutes) ? 'CUSTOM' : '$_minutes MIN'),
                  selected: ![15, 25, 50].contains(_minutes),
                  onSelected: (_) async {
                    final v = int.tryParse(await askText(context, 'Minutes (1-240)') ?? '');
                    if (v != null && v >= 1 && v <= 240) setState(() => _minutes = v);
                  },
                ),
              ]),
              const SizedBox(height: 14),
              DropdownButtonFormField<String?>(
                isExpanded: true,
                value: subjects.any((d) => d.value == _subject) ? _subject : null,
                decoration: const InputDecoration(labelText: 'SUBJECT (OPTIONAL)'),
                items: subjects,
                onChanged: (v) => setState(() => _subject = v),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                isExpanded: true,
                value: openTasks.any((t) => t['id'] == _task) ? _task : null,
                decoration: const InputDecoration(labelText: 'TASK (OPTIONAL)'),
                items: [
                  const DropdownMenuItem(value: null, child: Text('NO TASK')),
                  for (final t in openTasks) DropdownMenuItem(value: t['id'] as String, child: Text(t['title'].toString().toUpperCase(), overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) => setState(() => _task = v),
              ),
              if (f.offerBreak) ...[
                const SizedBox(height: 12),
                Panel(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(f.saveFailed ? 'SESSION DONE, BUT SAVING FAILED.' : 'SESSION COMPLETE. TAKE A BREAK?',
                        style: appFont(10, color: f.saveFailed ? Pal.danger : Pal.blue)),
                    Row(children: [
                      TextButton(onPressed: () => ctl.start(5, isBreak: true), child: const Text('5 MIN BREAK')),
                      TextButton(onPressed: () => ctl.start(15, isBreak: true), child: const Text('15 MIN BREAK')),
                      TextButton(onPressed: ctl.dismissOffer, child: const Text('DISMISS')),
                    ]),
                  ]),
                ),
              ],
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: GlowButton('Start focus', Icons.play_arrow, () => ctl.start(_minutes, taskId: _task, subjectId: _subject)),
              ),
            ] else
              Row(children: [
                Expanded(
                  child: f.paused
                      ? GlowButton('Resume', Icons.play_arrow, ctl.resume)
                      : OutlinedButton.icon(onPressed: ctl.pause, icon: const Icon(Icons.pause), label: const Text('PAUSE')),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: () async {
                    if (await confirm(context, 'Stop? Early stops are not recorded.', 'Stop') && mounted) ctl.stop();
                  },
                  icon: const Icon(Icons.stop),
                  label: const Text('STOP'),
                ),
              ]),
          ]),
        ),
      ),
      const SectionTitle('Statistics'),
      Row(children: [
        Expanded(child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${todayMins}M', style: appFont(18, w: FontWeight.w800, color: Pal.accent)),
          Text('TODAY', style: appFont(8, w: FontWeight.w500, color: Pal.text2)),
        ]))),
        const SizedBox(width: 10),
        Expanded(child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${(totalMins / 60).toStringAsFixed(1)}H', style: appFont(18, w: FontWeight.w800, color: Pal.accent)),
          Text('LAST 100 DAYS', style: appFont(8, w: FontWeight.w500, color: Pal.text2)),
        ]))),
      ]),
      const SectionTitle('Session history'),
      Panel(
        child: sessions.isEmpty
            ? const EmptyView('Start your first focus session', 'Completed sessions appear here.', icon: Icons.timer_outlined)
            : Column(children: [
                for (final s in sessions.take(8))
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.check_circle, color: Pal.accent, size: 20),
                    title: Text('${s['minutes']} MIN', style: appFont(12)),
                    trailing: Text(ymd(DateTime.parse(s['started_at']).toLocal()), style: appFont(9, w: FontWeight.w400, color: Pal.text2)),
                  ),
              ]),
      ),
      const SizedBox(height: 8),
      Text('ONLY COMPLETED SESSIONS ARE RECORDED. STOPPING EARLY DISCARDS THE SESSION.',
          style: appFont(8, w: FontWeight.w400, color: Pal.text2)),
    ]);
  }
}
