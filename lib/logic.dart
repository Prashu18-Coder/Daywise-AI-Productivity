import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'providers.dart';
import 'widgets.dart';

const recurrences = ['none', 'daily', 'weekdays', 'weekly', 'monthly'];

/// The next occurrence strictly after [d].
DateTime nextOccurrence(DateTime d, String rec) {
  switch (rec) {
    case 'daily':
      return DateTime(d.year, d.month, d.day + 1);
    case 'weekdays':
      var n = DateTime(d.year, d.month, d.day + 1);
      while (n.weekday > 5) {
        n = DateTime(n.year, n.month, n.day + 1);
      }
      return n;
    case 'weekly':
      return DateTime(d.year, d.month, d.day + 7);
    case 'monthly':
      final last = DateTime(d.year, d.month + 2, 0).day; // days in next month
      return DateTime(d.year, d.month + 1, d.day > last ? last : d.day);
    default:
      return d;
  }
}

/// Completes / reopens a task. Completing a recurring task also creates its next occurrence.
Future<void> setTaskDone(WidgetRef ref, Map t, bool done) async {
  final wasDone = t['status'] == 'completed';
  await sb.from('tasks').update({'status': done ? 'completed' : 'not_started'}).eq('id', t['id']);
  final rec = (t['recurrence'] ?? 'none') as String;
  if (done && !wasDone && rec != 'none') {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    var n = nextOccurrence(t['due_date'] == null ? today : DateTime.parse(t['due_date']), rec);
    while (!n.isAfter(today)) {
      n = nextOccurrence(n, rec);
    }
    await sb.from('tasks').insert({
      'title': t['title'],
      'notes': t['notes'],
      'priority': t['priority'],
      'category': t['category'],
      'duration_min': t['duration_min'],
      'due_time': t['due_time'],
      'recurrence': rec,
      'remind_before_min': t['remind_before_min'],
      'due_date': ymd(n),
    });
  }
  ref.invalidate(tasksProvider);
}

String recLabel(String r) => switch (r) {
      'daily' => 'DAILY',
      'weekdays' => 'WEEKDAYS',
      'weekly' => 'WEEKLY',
      'monthly' => 'MONTHLY',
      _ => 'NO REPEAT',
    };

/// Local DateTime for a reminder row (stored as UTC).
DateTime reminderTime(Map r) => DateTime.parse(r['remind_at']).toLocal();

/// Local DateTime a task's due moment (09:00 when it has a date but no time).
DateTime? taskDue(Map t) {
  if (t['due_date'] == null) return null;
  final d = DateTime.parse(t['due_date']);
  if (t['due_time'] == null) return DateTime(d.year, d.month, d.day, 9);
  final s = t['due_time'] as String;
  return DateTime(d.year, d.month, d.day, int.parse(s.substring(0, 2)), int.parse(s.substring(3, 5)));
}

String fmtDT(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '${ymd(d)} ${h.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')} ${d.hour >= 12 ? 'PM' : 'AM'}';
}
