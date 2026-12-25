import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'theme.dart';
import 'widgets.dart';

/// Share of the day's work done, 0..1: the average of focus, tasks and habits.
/// Habits are left out on days with none scheduled.
double dayScore({
  required int focusMin,
  required int focusGoal,
  required int tasksDone,
  required int taskGoal,
  required int habitsDone,
  required int habitsDue,
}) {
  final parts = <double>[
    math.min(focusMin / math.max(focusGoal, 1), 1.0),
    math.min(tasksDone / math.max(taskGoal, 1), 1.0),
    if (habitsDue > 0) math.min(habitsDone / habitsDue, 1.0),
  ];
  return parts.reduce((a, b) => a + b) / parts.length;
}

/// Speedometer for today plus one bar per day for the last week.
class ProgressMeter extends StatelessWidget {
  /// Scores for the last 7 days, oldest first; the last one is today.
  final List<double> scores;
  final List<String> labels;
  const ProgressMeter({super.key, required this.scores, required this.labels});

  @override
  Widget build(BuildContext context) {
    final today = scores.last;
    final average = scores.reduce((a, b) => a + b) / scores.length;
    final word = today >= 1
        ? 'DAY COMPLETE'
        : today >= .66
            ? 'ALMOST THERE'
            : today >= .33
                ? 'GOOD PROGRESS'
                : today > 0
                    ? 'JUST STARTED'
                    : 'NOT STARTED';
    return Panel(
      glow: today >= 1,
      child: Column(children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: today),
          duration: const Duration(milliseconds: 700),
          curve: Curves.easeOutCubic,
          builder: (_, v, __) => SizedBox(
            width: 220,
            height: 128,
            child: CustomPaint(
              painter: _GaugePainter(v),
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('${(v * 100).round()}%', style: appFont(28, w: FontWeight.w800, color: Pal.accent)),
                  Text(word, style: appFont(9, color: Pal.text2)),
                ]),
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        SizedBox(
          height: 96,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (var i = 0; i < scores.length; i++)
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  Text('${(scores[i] * 100).round()}', style: appFont(8, w: FontWeight.w400, color: Pal.text2)),
                  const SizedBox(height: 2),
                  Container(
                    height: math.max(3, 60 * scores[i]),
                    margin: const EdgeInsets.symmetric(horizontal: 7),
                    decoration: BoxDecoration(
                      color: scores[i] == 0 ? Pal.border : Pal.accent.withValues(alpha: i == scores.length - 1 ? 1 : .55),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(labels[i], style: appFont(9, w: FontWeight.w400, color: Pal.text2)),
                ]),
              ),
          ]),
        ),
        const SizedBox(height: 10),
        Text('7-DAY AVERAGE ${(average * 100).round()}% · FOCUS, TASKS AND HABITS',
            textAlign: TextAlign.center, style: appFont(8, w: FontWeight.w400, color: Pal.text2)),
      ]),
    );
  }
}

class _GaugePainter extends CustomPainter {
  final double value;
  const _GaugePainter(this.value);

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 14.0;
    final center = Offset(size.width / 2, size.height - 14);
    final radius = math.min(size.width / 2, center.dy) - stroke / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, math.pi, math.pi, false, paint..color = Pal.border);
    if (value > 0) {
      canvas.drawArc(rect, math.pi, math.pi * value, false, paint..color = Pal.accent);
    }
  }

  @override
  bool shouldRepaint(_GaugePainter old) => old.value != value;
}
