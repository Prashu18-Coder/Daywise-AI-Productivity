import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'focus_controller.dart';
import 'pages/calendar_page.dart';
import 'pages/habits_page.dart';
import 'pages/more_page.dart';
import 'pages/tasks_page.dart';
import 'pages/today_page.dart';
import 'providers.dart';
import 'reminder_host.dart';
import 'task_sheet.dart';
import 'theme.dart';
import 'widgets.dart';

const _items = [
  (Icons.dashboard_outlined, Icons.dashboard, 'TODAY'),
  (Icons.checklist_outlined, Icons.checklist, 'TASKS'),
  (Icons.calendar_month_outlined, Icons.calendar_month, 'CALENDAR'),
  (Icons.repeat, Icons.repeat_on, 'HABITS'),
  (Icons.grid_view_outlined, Icons.grid_view_rounded, 'MORE'),
];

class Shell extends ConsumerWidget {
  const Shell({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i = ref.watch(tabProvider);
    ref.watch(focusProvider); // keeps the persisted focus timer alive on every tab
    ref.watch(settingsProvider); // goals + alert preference, used app-wide
    void go(int v) => ref.read(tabProvider.notifier).state = v;
    final wide = MediaQuery.sizeOf(context).width >= 800;
    final body = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1000),
        child: IndexedStack(index: i, children: const [
          TodayPage(), TasksPage(), CalendarPage(), HabitsPage(), MorePage(),
        ]),
      ),
    );
    return Scaffold(
      backgroundColor: Pal.bg,
      body: ReminderHost(
          child: Stack(children: [
        const Positioned.fill(child: GridBackdrop()),
        SafeArea(
          child: wide
              ? Row(children: [
                  NavigationRail(
                    selectedIndex: i,
                    onDestinationSelected: go,
                    labelType: NavigationRailLabelType.all,
                    leading: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Image.asset('assets/icon/icon.png', height: 44),
                    ),
                    destinations: [
                      for (final d in _items)
                        NavigationRailDestination(icon: Icon(d.$1), selectedIcon: Icon(d.$2), label: Text(d.$3)),
                    ],
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(child: body),
                ])
              : body,
        ),
      ])),
      floatingActionButton: (i == 0 || i == 1)
          ? FloatingActionButton(
              tooltip: 'Quick add task',
              onPressed: () => showTaskSheet(context, ref),
              child: const Icon(Icons.add),
            )
          : null,
      bottomNavigationBar: wide
          ? null
          : Container(
              decoration: BoxDecoration(
                border: const Border(top: BorderSide(color: Pal.border)),
                boxShadow: [BoxShadow(color: Pal.accent.withValues(alpha: .08), blurRadius: 20)],
              ),
              child: NavigationBar(
                selectedIndex: i,
                onDestinationSelected: go,
                destinations: [
                  for (final d in _items)
                    NavigationDestination(icon: Icon(d.$1), selectedIcon: Icon(d.$2), label: d.$3),
                ],
              ),
            ),
    );
  }
}
