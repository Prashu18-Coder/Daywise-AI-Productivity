import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final sb = Supabase.instance.client;
typedef Rows = List<Map<String, dynamic>>;

Rows _rows(dynamic r) => List<Map<String, dynamic>>.from(r as List);

/// Selected bottom-nav tab (0 Today, 1 Tasks, 2 Calendar, 3 Habits, 4 More).
final tabProvider = StateProvider<int>((ref) => 0);

/// Task filter: 0 All, 1 Today, 2 Upcoming, 3 Overdue, 4 Completed.
final taskFilterProvider = StateProvider<int>((ref) => 0);

final tasksProvider = FutureProvider<Rows>((ref) async =>
    _rows(await sb.from('tasks').select().order('created_at', ascending: false)));

final examsProvider = FutureProvider<Rows>((ref) async => _rows(await sb
    .from('exams')
    .select('*, subjects(*, topics(*))')
    .order('exam_date', ascending: true)));

final sessionsProvider = FutureProvider<Rows>((ref) async {
  final since = DateTime.now().subtract(const Duration(days: 100)).toUtc().toIso8601String();
  return _rows(await sb.from('study_sessions').select().gte('started_at', since));
});

String _day(DateTime d) => d.toIso8601String().substring(0, 10);

/// Reminders, soonest first.
final remindersProvider = FutureProvider<Rows>((ref) async =>
    _rows(await sb.from('reminders').select().order('remind_at', ascending: true)));

final habitsProvider = FutureProvider<Rows>((ref) async =>
    _rows(await sb.from('habits').select().eq('archived', false).order('created_at', ascending: true)));

final habitLogsProvider = FutureProvider<Rows>((ref) async {
  final since = _day(DateTime.now().subtract(const Duration(days: 120)));
  return _rows(await sb.from('habit_logs').select().gte('day', since));
});

final notesProvider = FutureProvider<Rows>((ref) async => _rows(
    await sb.from('notes').select().order('pinned', ascending: false).order('updated_at', ascending: false)));

final filesProvider = FutureProvider<Rows>(
    (ref) async => _rows(await sb.from('files').select().order('created_at', ascending: false)));

const defaultSettings = <String, dynamic>{
  'display_name': null,
  'daily_focus_goal': 60,
  'daily_task_goal': 3,
  'default_focus_min': 25,
  'reminder_alerts': true,
};

/// Never throws: if the table is missing or offline, defaults are used so the app still works.
final settingsProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  try {
    final r = await sb.from('user_settings').select().maybeSingle();
    return {...defaultSettings, ...?r};
  } catch (_) {
    return Map<String, dynamic>.from(defaultSettings);
  }
});

Future<void> saveSettings(WidgetRef ref, Map<String, dynamic> patch) async {
  await sb.from('user_settings').upsert({'user_id': sb.auth.currentUser!.id, ...patch}, onConflict: 'user_id');
  ref.invalidate(settingsProvider);
}

void refreshAll(WidgetRef ref) {
  for (final p in [
    tasksProvider, examsProvider, sessionsProvider, remindersProvider,
    habitsProvider, habitLogsProvider, notesProvider, filesProvider, settingsProvider,
  ]) {
    ref.invalidate(p);
  }
}
