import 'package:flutter/material.dart';

import '../providers.dart';
import '../theme.dart';
import '../widgets.dart';
import 'ai_page.dart';
import 'exams_page.dart';
import 'focus_page.dart';
import 'reminders_page.dart';
import 'settings_page.dart';
import 'sudoku_page.dart';
import 'vault_page.dart';

class MorePage extends StatelessWidget {
  const MorePage({super.key});

  @override
  Widget build(BuildContext context) {
    Widget item(IconData icon, String title, String sub, Widget page) => Panel(
          onTap: () => openPage(context, page, title: title),
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: Pal.accent.withValues(alpha: .12), borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: Pal.accent),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title.toUpperCase(), style: appFont(12, w: FontWeight.w800)),
                const SizedBox(height: 3),
                Text(sub, style: appFont(8, w: FontWeight.w400, color: Pal.text2)),
              ]),
            ),
            const Icon(Icons.chevron_right, color: Pal.text2),
          ]),
        );
    return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 100), children: [
      Text('MORE', style: appFont(20, w: FontWeight.w800)),
      Text(sb.auth.currentUser?.email ?? '', style: appFont(9, w: FontWeight.w400, color: Pal.text2)),
      const SizedBox(height: 12),
      item(Icons.sticky_note_2_outlined, 'Notes & Files', 'Notes, PDFs and images you might forget', const VaultPage()),
      item(Icons.notifications_none, 'Reminders', 'One-off and repeating alerts', const RemindersPage()),
      item(Icons.auto_awesome_outlined, 'AI Assistant', 'Plan, ask, and add things by chatting', const AiPage()),
      item(Icons.timer_outlined, 'Focus', 'Pomodoro and deep-work timer', const FocusPage()),
      item(Icons.school_outlined, 'Exams', 'Subjects, topics and syllabus progress', const ExamsPage()),
      item(Icons.grid_on_rounded, 'Sudoku', 'A short brain break between focus sessions', const SudokuPage()),
      item(Icons.settings_outlined, 'Settings', 'Profile, daily goals, alerts', const SettingsPage()),
      const AppFooter(),
    ]);
  }
}
