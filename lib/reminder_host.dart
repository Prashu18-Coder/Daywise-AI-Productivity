import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'logic.dart';
import 'providers.dart';
import 'theme.dart';
import 'widgets.dart';

/// Watches reminders and task reminders and shows an alert when one is due.
/// In-app only: alerts appear while Daywise is open (tab or app running).
class ReminderHost extends ConsumerStatefulWidget {
  final Widget child;
  const ReminderHost({super.key, required this.child});
  @override
  ConsumerState<ReminderHost> createState() => _ReminderHostState();
}

class _ReminderHostState extends ConsumerState<ReminderHost> {
  Timer? _t;
  final _busy = <String>{};
  Set<String> _fired = {};
  bool _dialogOpen = false;

  @override
  void initState() {
    super.initState();
    _loadFired();
    _t = Timer.periodic(const Duration(seconds: 20), (_) => _check());
    Future.delayed(const Duration(seconds: 3), _check);
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _loadFired() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString('fired_task_reminders');
    if (raw != null) _fired = Set<String>.from(jsonDecode(raw) as List);
  }

  Future<void> _markFired(String key) async {
    _fired.add(key);
    if (_fired.length > 300) _fired = _fired.skip(_fired.length - 200).toSet();
    final p = await SharedPreferences.getInstance();
    await p.setString('fired_task_reminders', jsonEncode(_fired.toList()));
  }

  Future<void> _check() async {
    if (!mounted || _dialogOpen) return;
    final settings = ref.read(settingsProvider).valueOrNull ?? defaultSettings;
    if (settings['reminder_alerts'] == false) return;
    final now = DateTime.now();
    final due = <(String, String, String)>[]; // (key, title, when)

    // Standalone reminders.
    for (final r in ref.read(remindersProvider).valueOrNull ?? <Map<String, dynamic>>[]) {
      if (r['done'] == true || _busy.contains(r['id'])) continue;
      final at = reminderTime(r);
      if (at.isAfter(now)) continue;
      _busy.add(r['id']);
      due.add(('r:${r['id']}', r['title'].toString(), at.difference(now).inMinutes.abs() > 2 ? 'Was due ${fmtDT(at)}' : 'Now'));
      final rec = (r['recurrence'] ?? 'none') as String;
      try {
        if (rec == 'none') {
          await sb.from('reminders').update({'done': true}).eq('id', r['id']);
        } else {
          var n = nextOccurrence(at, rec);
          while (!n.isAfter(now)) {
            n = nextOccurrence(n, rec);
          }
          await sb.from('reminders').update({'remind_at': n.toUtc().toIso8601String()}).eq('id', r['id']);
        }
        ref.invalidate(remindersProvider);
      } catch (_) {/* retried next tick */}
      _busy.remove(r['id']);
    }

    // Task reminders (fire once per task + due moment).
    for (final t in ref.read(tasksProvider).valueOrNull ?? <Map<String, dynamic>>[]) {
      if (t['remind_before_min'] == null) continue;
      if (!(t['status'] == 'not_started' || t['status'] == 'in_progress')) continue;
      final d = taskDue(t);
      if (d == null) continue;
      final fireAt = d.subtract(Duration(minutes: t['remind_before_min'] as int));
      if (fireAt.isAfter(now) || now.difference(fireAt).inHours >= 12) continue;
      final key = 't:${t['id']}:${t['due_date']}:${t['due_time']}:${t['remind_before_min']}';
      if (_fired.contains(key)) continue;
      await _markFired(key);
      due.add((key, t['title'].toString(), t['due_time'] == null ? 'Due today' : 'Due ${fmtTime(t['due_time'])}'));
    }

    if (due.isEmpty || !mounted) return;
    _dialogOpen = true;
    await showDialog<void>(
      context: context,
      builder: (d) => AlertDialog(
        title: Row(children: [
          const Icon(Icons.notifications_active, color: Pal.accent),
          const SizedBox(width: 10),
          Text('REMINDER', style: appFont(14, color: Pal.accent)),
        ]),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final x in due)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(x.$2.toUpperCase(), style: appFont(12)),
                Text(x.$3, style: appFont(9, w: FontWeight.w400, color: Pal.text2)),
              ]),
            ),
        ]),
        actions: [FilledButton(onPressed: () => Navigator.pop(d), child: const Text('GOT IT'))],
      ),
    );
    _dialogOpen = false;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
