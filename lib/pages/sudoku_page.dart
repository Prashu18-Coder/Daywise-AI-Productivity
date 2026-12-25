import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../sudoku.dart';
import '../theme.dart';
import '../widgets.dart';

const _levels = {'EASY': 36, 'MEDIUM': 46, 'HARD': 52};

/// Kept while the app is open, so leaving the page does not lose the game.
class _Game {
  _Game(this.level) : data = Sudoku.generate(_levels[level]!) {
    cells = List.of(data.puzzle);
  }
  final String level;
  final Sudoku data;
  late final List<int> cells;
  int seconds = 0;
  bool get solved => List.generate(81, (i) => cells[i] == data.solution[i]).every((ok) => ok);
}

_Game? _saved;

class SudokuPage extends StatefulWidget {
  const SudokuPage({super.key});
  @override
  State<SudokuPage> createState() => _SudokuState();
}

class _SudokuState extends State<SudokuPage> {
  _Game game = _saved ??= _Game('EASY');
  int? selected;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!game.solved) setState(() => game.seconds++);
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  void _new(String level) => setState(() {
        game = _saved = _Game(level);
        selected = null;
      });

  void _put(int v) {
    final i = selected;
    if (i == null || game.data.puzzle[i] != 0 || game.solved) return;
    setState(() => game.cells[i] = v);
    if (game.solved) _celebrate();
  }

  String get _time => '${game.seconds ~/ 60}:${(game.seconds % 60).toString().padLeft(2, '0')}';

  Future<void> _celebrate() async {
    final again = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        icon: const Icon(Icons.emoji_events_rounded, size: 48, color: Pal.accent),
        title: Text('PUZZLE COMPLETED!', textAlign: TextAlign.center, style: appFont(16, w: FontWeight.w800, color: Pal.blue)),
        content: Text('You solved the ${game.level.toLowerCase()} puzzle in $_time.', textAlign: TextAlign.center),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('CLOSE')),
          FilledButton.icon(
              onPressed: () => Navigator.pop(d, true), icon: const Icon(Icons.replay), label: const Text('PLAY AGAIN')),
        ],
      ),
    );
    if (again == true && mounted) _new(game.level);
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final n = int.tryParse(e.character ?? '');
    if (n != null) {
      _put(n);
    } else if (e.logicalKey == LogicalKeyboardKey.backspace || e.logicalKey == LogicalKeyboardKey.delete) {
      _put(0);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  Widget _cell(int i) {
    final r = i ~/ 9, c = i % 9, v = game.cells[i], s = selected;
    final given = game.data.puzzle[i] != 0;
    final wrong = v != 0 && !given && !Sudoku.allowed(game.cells, i, v);
    final related = s != null && (s ~/ 9 == r || s % 9 == c || (s ~/ 27 == r ~/ 3 && s % 9 ~/ 3 == c ~/ 3));
    final same = s != null && v != 0 && game.cells[s] == v;
    final Color fill = i == s
        ? Pal.accent.withValues(alpha: .28)
        : same
            ? Pal.blue.withValues(alpha: .18)
            : related
                ? Pal.elev
                : Colors.white;
    BorderSide side(bool thick) => BorderSide(color: thick ? Pal.blue : Pal.border, width: thick ? 2 : .5);
    return Expanded(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fill,
          border: Border(
            top: side(r % 3 == 0),
            left: side(c % 3 == 0),
            right: side(c == 8),
            bottom: side(r == 8),
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            canRequestFocus: false,
            hoverColor: Pal.accent.withValues(alpha: .12),
            onTap: () => setState(() => selected = i),
            child: Center(
              child: FittedBox(
                child: Text(v == 0 ? '' : '$v',
                    style: appFont(20,
                        w: given ? FontWeight.w800 : FontWeight.w500,
                        color: wrong ? Pal.accent : (given ? Pal.text : Pal.blue))),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      autofocus: true,
      onKeyEvent: _key,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Column(children: [
              Wrap(spacing: 8, alignment: WrapAlignment.center, children: [
                for (final l in _levels.keys)
                  ChoiceChip(label: Text(l), selected: game.level == l, onSelected: (_) => _new(l)),
              ]),
              const SizedBox(height: 12),
              Text(game.solved ? 'SOLVED IN $_time. WELL DONE!' : 'TIME $_time',
                  style: appFont(14, w: FontWeight.w800, color: game.solved ? Pal.success : Pal.blue)),
              const SizedBox(height: 12),
              AspectRatio(
                aspectRatio: 1,
                child: Column(children: [
                  for (var r = 0; r < 9; r++)
                    Expanded(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      for (var c = 0; c < 9; c++) _cell(r * 9 + c),
                    ])),
                ]),
              ),
              const SizedBox(height: 14),
              Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
                for (var n = 1; n <= 9; n++)
                  SizedBox(
                    width: 52,
                    height: 48,
                    child: FilledButton(
                      style: FilledButton.styleFrom(padding: EdgeInsets.zero),
                      onPressed: () => _put(n),
                      child: Text('$n', style: appFont(18, color: Colors.white)),
                    ),
                  ),
              ]),
              const SizedBox(height: 12),
              if (game.solved)
                FilledButton.icon(
                    onPressed: () => _new(game.level), icon: const Icon(Icons.replay), label: const Text('PLAY AGAIN'))
              else
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                OutlinedButton.icon(
                    onPressed: () => _put(0), icon: const Icon(Icons.backspace_outlined, size: 18), label: const Text('ERASE')),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                    onPressed: () async {
                      if (await confirm(context, 'Start a new puzzle?', 'New puzzle') && mounted) _new(game.level);
                    },
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('NEW')),
              ]),
            ]),
          ),
        ),
      ]),
    );
  }
}
