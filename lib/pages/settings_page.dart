import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import '../theme.dart';
import '../widgets.dart';

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});
  @override
  ConsumerState<SettingsPage> createState() => _SettingsState();
}

class _SettingsState extends ConsumerState<SettingsPage> {
  final _name = TextEditingController();
  int _focusGoal = 60, _taskGoal = 3, _defFocus = 25;
  bool _alerts = true, _loaded = false, _saving = false;

  void _init(Map<String, dynamic> s) {
    if (_loaded) return;
    _loaded = true;
    _name.text = (s['display_name'] ?? '') as String;
    _focusGoal = (s['daily_focus_goal'] as int).clamp(15, 480);
    _taskGoal = (s['daily_task_goal'] as int).clamp(1, 20);
    _defFocus = (s['default_focus_min'] as int).clamp(5, 120);
    _alerts = s['reminder_alerts'] != false;
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    await guard(context, () async {
      await saveSettings(ref, {
        'display_name': _name.text.trim().isEmpty ? null : _name.text.trim(),
        'daily_focus_goal': _focusGoal,
        'daily_task_goal': _taskGoal,
        'default_focus_min': _defFocus,
        'reminder_alerts': _alerts,
      });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Settings saved.')));
    });
    if (mounted) setState(() => _saving = false);
  }

  Widget _slider(String label, String value, double v, double min, double max, int div, ValueChanged<double> on) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(child: Text(label, style: appFont(10, color: Pal.text2))),
            Text(value, style: appFont(13, w: FontWeight.w800, color: Pal.accent)),
          ]),
          Slider(value: v, min: min, max: max, divisions: div, activeColor: Pal.accent, inactiveColor: Pal.border, onChanged: on),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(settingsProvider);
    if (!async.hasValue) return const Skeleton();
    _init(async.value!);
    final user = sb.auth.currentUser;
    final provider = (user?.appMetadata['provider'] ?? 'email').toString();

    return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 40), children: [
      Text('SETTINGS', style: appFont(20, w: FontWeight.w800)),
      const SectionTitle('Profile'),
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextField(controller: _name, decoration: const InputDecoration(labelText: 'DISPLAY NAME')),
          const SizedBox(height: 12),
          Text(user?.email ?? '', style: appFont(11, w: FontWeight.w400, color: Pal.text2)),
          const SizedBox(height: 4),
          Text('SIGNED IN WITH ${provider.toUpperCase()}', style: appFont(8, w: FontWeight.w400, color: Pal.text2)),
        ]),
      ),
      const SectionTitle('Daily goals'),
      Panel(
        child: Column(children: [
          _slider('FOCUS GOAL / DAY', _focusGoal >= 60 ? '${(_focusGoal / 60).toStringAsFixed(_focusGoal % 60 == 0 ? 0 : 1)} H' : '$_focusGoal M',
              _focusGoal.toDouble(), 15, 480, 31, (v) => setState(() => _focusGoal = v.round())),
          _slider('TASKS TO COMPLETE / DAY', '$_taskGoal', _taskGoal.toDouble(), 1, 20, 19, (v) => setState(() => _taskGoal = v.round())),
        ]),
      ),
      const SectionTitle('Focus timer'),
      Panel(
        child: _slider('DEFAULT SESSION LENGTH', '$_defFocus MIN', _defFocus.toDouble(), 5, 120, 23, (v) => setState(() => _defFocus = v.round())),
      ),
      const SectionTitle('Reminders'),
      Panel(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('IN-APP REMINDER ALERTS', style: appFont(11)),
          subtitle: Text('Pop-up alerts while Daywise is open.', style: appFont(8, w: FontWeight.w400, color: Pal.text2)),
          value: _alerts,
          onChanged: (v) => setState(() => _alerts = v),
        ),
      ),
      const SizedBox(height: 18),
      GlowButton(_saving ? 'Saving…' : 'Save settings', Icons.check, _saving ? null : _save),
      const SectionTitle('Account'),
      SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          icon: const Icon(Icons.logout),
          label: const Text('SIGN OUT'),
          onPressed: () async {
            final nav = Navigator.of(context);
            refreshAll(ref);
            nav.popUntil((r) => r.isFirst);
            await sb.auth.signOut();
          },
        ),
      ),
    ]);
  }
}
