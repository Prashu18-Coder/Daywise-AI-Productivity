import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ai_service.dart';
import '../providers.dart';
import '../theme.dart';
import '../widgets.dart';

class AiPage extends ConsumerStatefulWidget {
  const AiPage({super.key});
  @override
  ConsumerState<AiPage> createState() => _AiPageState();
}

class _AiPageState extends ConsumerState<AiPage> {
  final _msgs = <Map<String, String>>[];
  final _actions = <int, List<String>>{}; // index of assistant message -> things the AI did
  final _ctl = TextEditingController();
  final _scroll = ScrollController();
  bool _busy = false;
  String? _err;

  Future<void> _send(String text, {bool retry = false}) async {
    if (!retry) _msgs.add({'role': 'user', 'content': text});
    setState(() { _busy = true; _err = null; });
    _toEnd();
    try {
      final recent = _msgs.length > 14 ? _msgs.sublist(_msgs.length - 14) : List<Map<String, String>>.from(_msgs);
      final body = await askAiChat(recent);
      _msgs.add({'role': 'assistant', 'content': body['reply'] as String});
      final acts = [for (final a in (body['actions'] as List? ?? [])) (a as Map)['label'].toString()];
      if (acts.isNotEmpty) {
        _actions[_msgs.length - 1] = acts;
        refreshAll(ref); // the AI changed tasks / reminders / notes / habits
      }
    } catch (e) {
      _err = e.toString();
    }
    if (mounted) setState(() => _busy = false);
    _toEnd();
  }

  void _toEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
        }
      });

  void _go() {
    final t = _ctl.text.trim();
    if (t.isEmpty || _busy) return;
    _ctl.clear();
    _send(t);
  }

  Widget _bubble(Map<String, String> m, ColorScheme cs) => Align(
        alignment: m['role'] == 'user' ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 5),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          constraints: const BoxConstraints(maxWidth: 560),
          decoration: BoxDecoration(
            color: m['role'] == 'user' ? cs.primary : cs.surface,
            border: m['role'] == 'user' ? null : Border.all(color: cs.outline),
            borderRadius: BorderRadius.circular(16),
          ),
          child: SelectableText(m['content']!,
              style: TextStyle(color: m['role'] == 'user' ? cs.onPrimary : cs.onSurface, height: 1.4)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const ideas = [
      (Icons.today, 'Plan my day: build a realistic study plan from my open tasks, habits and exams.'),
      (Icons.flag_outlined, 'Which task should I do first, and why?'),
      (Icons.add_alert_outlined, 'Remind me tomorrow at 7 PM to revise physics.'),
      (Icons.sticky_note_2_outlined, 'What did I save in my notes?'),
      (Icons.insights, 'Give me my weekly productivity summary and one thing to improve.'),
    ];
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
        child: Row(children: [
          Icon(Icons.auto_awesome, color: cs.primary),
          const SizedBox(width: 10),
          Text('AI Assistant', style: appFont(20)),
          const Spacer(),
          if (_msgs.isNotEmpty)
            IconButton(tooltip: 'New chat', icon: const Icon(Icons.refresh), onPressed: () => setState(() { _msgs.clear(); _actions.clear(); _err = null; })),
        ]),
      ),
      Expanded(
        child: _msgs.isEmpty
            ? ListView(padding: const EdgeInsets.all(16), children: [
                Panel(child: Text('Ask about your tasks, habits, goals, notes and exams. I can also add tasks, reminders, notes and habits for you. Numbers always come from what you recorded in Daywise.',
                    style: TextStyle(color: cs.onSurfaceVariant))),
                const SizedBox(height: 12),
                for (final i in ideas)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: _busy ? null : () => _send(i.$2),
                      child: Panel(child: Row(children: [
                        Icon(i.$1, color: cs.primary),
                        const SizedBox(width: 12),
                        Expanded(child: Text(i.$2)),
                        Icon(Icons.arrow_forward, size: 18, color: cs.onSurfaceVariant),
                      ])),
                    ),
                  ),
              ])
            : ListView(controller: _scroll, padding: const EdgeInsets.all(16), children: [
                for (var mi = 0; mi < _msgs.length; mi++) ...[
                  _bubble(_msgs[mi], cs),
                  if (_actions[mi] != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Wrap(spacing: 6, runSpacing: 6, children: [
                        for (final a in _actions[mi]!)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: Pal.accent.withValues(alpha: .12),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: Pal.accent.withValues(alpha: .5)),
                            ),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              const Icon(Icons.check_circle, size: 14, color: Pal.accent),
                              const SizedBox(width: 6),
                              Flexible(child: Text(a, style: appFont(9, color: Pal.accent))),
                            ]),
                          ),
                      ]),
                    ),
                ],
                if (_busy)
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Row(children: [
                      const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                      const SizedBox(width: 10),
                      Text('Thinking…', style: TextStyle(color: cs.onSurfaceVariant)),
                    ]),
                  ),
                if (_err != null)
                  Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SelectableText(_err!, style: TextStyle(color: cs.error)),
                    TextButton(onPressed: _busy ? null : () => _send('', retry: true), child: const Text('Retry')),
                  ])),
              ]),
      ),
      Padding(
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: _ctl,
              maxLength: 2000,
              decoration: InputDecoration(
                hintText: 'Ask about your tasks and study…',
                counterText: '',
                filled: true,
                fillColor: cs.surface,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(24)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              ),
              onSubmitted: (_) => _go(),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filled(onPressed: _busy ? null : _go, icon: const Icon(Icons.send)),
        ]),
      ),
    ]);
  }
}
