import 'dart:async';

import 'package:flutter/material.dart';

import 'theme.dart';

String ymd(DateTime d) => d.toIso8601String().substring(0, 10);

/// Overdue = incomplete AND deadline (date, plus time if set) has passed.
bool isOverdue(Map t) {
  if (t['due_date'] == null) return false;
  if (!(t['status'] == 'not_started' || t['status'] == 'in_progress')) return false;
  final now = DateTime.now();
  final d = t['due_date'] as String, today = ymd(now);
  if (d.compareTo(today) < 0) return true;
  if (d == today && t['due_time'] != null) {
    final nowS = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:00';
    return (t['due_time'] as String).compareTo(nowS) < 0;
  }
  return false;
}

String fmtTime(String t) {
  final h = int.parse(t.substring(0, 2));
  final ap = h >= 12 ? 'PM' : 'AM';
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '${h12.toString().padLeft(2, '0')}:${t.substring(3, 5)} $ap';
}

Color prioColor(String? p) => switch (p) {
      'low' => Pal.text2,
      'high' || 'urgent' => Pal.danger,
      _ => Pal.warn,
    };

Future<void> guard(BuildContext c, Future<void> Function() f) async {
  try {
    await f();
  } catch (e) {
    if (c.mounted) ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text('Failed: $e')));
  }
}

Future<bool> confirm(BuildContext c, String msg, [String action = 'Delete']) async =>
    await showDialog<bool>(
      context: c,
      builder: (d) => AlertDialog(
        title: Text(msg, style: appFont(14)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(action)),
        ],
      ),
    ) ??
    false;

Future<String?> askText(BuildContext c, String title) async {
  final ctl = TextEditingController();
  final ok = await showDialog<bool>(
    context: c,
    builder: (d) => AlertDialog(
      title: Text(title, style: appFont(14)),
      content: TextField(controller: ctl, autofocus: true),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('OK')),
      ],
    ),
  );
  final v = ctl.text.trim();
  return ok == true && v.isNotEmpty ? v : null;
}

/// The Daywise mark (a D with a tick), drawn in code on a white badge.
class AppLogo extends StatelessWidget {
  final double size;
  const AppLogo(this.size, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(size * .28),
          border: Border.all(color: Pal.border),
          boxShadow: [BoxShadow(color: Pal.blue.withValues(alpha: .18), blurRadius: size * .25, offset: Offset(0, size * .08))],
        ),
        child: const CustomPaint(painter: _LogoPainter()),
      );
}

class _LogoPainter extends CustomPainter {
  const _LogoPainter();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 1024);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 76
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    final d = Path()
      ..moveTo(292, 252)
      ..lineTo(492, 252)
      ..arcToPoint(const Offset(492, 772), radius: const Radius.circular(260))
      ..lineTo(292, 772)
      ..close();
    canvas.drawPath(d, pen..color = Pal.blue);
    final tick = Path()
      ..moveTo(394, 516)
      ..lineTo(482, 604)
      ..lineTo(644, 426);
    canvas.drawPath(tick, pen..color = Pal.accent);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

/// Copyright on the left, credit on the right. Each side wraps on narrow screens.
class AppFooter extends StatelessWidget {
  const AppFooter({super.key});
  @override
  Widget build(BuildContext context) {
    final style = appFont(9, w: FontWeight.w500, color: Pal.text2);
    return Padding(
      padding: const EdgeInsets.only(top: 28, bottom: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(child: Text('© 2026 Daywise.\nAll rights reserved.', style: style)),
        const SizedBox(width: 12),
        Expanded(
          child: Text.rich(
            TextSpan(children: [
              const TextSpan(text: 'Made with '),
              const WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: Icon(Icons.favorite, size: 14, color: Colors.red, semanticLabel: 'love')),
              const TextSpan(text: ' by\n'),
              TextSpan(text: 'Sai Prasanth Madala', style: appFont(9, w: FontWeight.w700, color: Pal.blue)),
            ]),
            textAlign: TextAlign.right,
            style: style,
          ),
        ),
      ]),
    );
  }
}

class GridBackdrop extends StatelessWidget {
  const GridBackdrop({super.key});
  @override
  Widget build(BuildContext context) => const IgnorePointer(child: CustomPaint(painter: _GridPainter(), size: Size.infinite));
}

class _GridPainter extends CustomPainter {
  const _GridPainter();
  @override
  void paint(Canvas canvas, Size size) {
    void glow(Offset c, double r, Color color) => canvas.drawCircle(
        c, r, Paint()..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: c, radius: r)));
    glow(Offset(size.width, 0), 340, Pal.accent.withValues(alpha: .12));
    glow(Offset(0, size.height), 320, Pal.blue.withValues(alpha: .09));
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

/// Card. Tappable cards lift on mouse hover and shrink a little when pressed.
class Panel extends StatefulWidget {
  final Widget child;
  final EdgeInsets padding;
  final bool glow;
  final VoidCallback? onTap;
  final Color? color;
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.glow = false, this.onTap, this.color});
  @override
  State<Panel> createState() => _PanelState();
}

class _PanelState extends State<Panel> {
  bool hover = false, down = false;

  @override
  Widget build(BuildContext context) {
    final tappable = widget.onTap != null;
    final lift = tappable && hover;
    final radius = BorderRadius.circular(20);
    final box = AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      margin: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: widget.color ?? Pal.card,
        borderRadius: radius,
        border: Border.all(color: widget.color ?? (lift || widget.glow ? Pal.accent : Pal.border)),
        boxShadow: [
          BoxShadow(
              color: (widget.color ?? Pal.accent).withValues(alpha: lift ? .24 : .08),
              blurRadius: lift ? 26 : 14,
              offset: Offset(0, lift ? 10 : 4)),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: tappable
            ? InkWell(
                borderRadius: radius,
                onTap: widget.onTap,
                onHover: (v) => setState(() => hover = v),
                onHighlightChanged: (v) => setState(() => down = v),
                child: Padding(padding: widget.padding, child: widget.child))
            : Padding(padding: widget.padding, child: widget.child),
      ),
    );
    return tappable
        ? AnimatedScale(scale: down ? .98 : (hover ? 1.015 : 1), duration: const Duration(milliseconds: 140), child: box)
        : box;
  }
}

class GlowButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  const GlowButton(this.label, this.icon, this.onTap, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          boxShadow: onTap == null ? null : [BoxShadow(color: Pal.accent.withValues(alpha: .35), blurRadius: 20)],
        ),
        child: FilledButton.icon(onPressed: onTap, icon: Icon(icon, size: 20), label: Text(label.toUpperCase())),
      );
}

class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionTitle(this.text, {super.key, this.trailing});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 22, 4, 8),
        child: Row(children: [
          Container(width: 4, height: 16, color: Pal.accent),
          const SizedBox(width: 8),
          Expanded(child: Text(text.toUpperCase(), style: appFont(12, color: Pal.blue))),
          if (trailing != null) trailing!,
        ]),
      );
}

class Chip2 extends StatelessWidget {
  final String text;
  final Color color;
  const Chip2(this.text, this.color, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: color.withValues(alpha: .15), borderRadius: BorderRadius.circular(6)),
        child: Text(text.toUpperCase(), style: appFont(9, color: color)),
      );
}

class Skeleton extends StatelessWidget {
  const Skeleton({super.key});
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
        for (final h in [120.0, 90.0, 90.0, 160.0, 120.0])
          Container(
            height: h,
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(color: Pal.card.withValues(alpha: .7), borderRadius: BorderRadius.circular(18)),
          ),
      ]);
}

class ErrorView extends StatelessWidget {
  final VoidCallback onRetry;
  final Object? error;
  const ErrorView({super.key, required this.onRetry, this.error});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.cloud_off, size: 40, color: Pal.text2),
            const SizedBox(height: 8),
            Text('COULD NOT LOAD DATA', style: appFont(13)),
            if (error != null && (error.toString().contains('PGRST205') || error.toString().contains('schema cache')))
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                    'A database table is missing. In Supabase open SQL Editor, run supabase/migrations/000_complete_setup.sql once, then tap RETRY.',
                    textAlign: TextAlign.center, style: appFont(10, w: FontWeight.w400, color: Pal.warn)),
              ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: SelectableText(error.toString(),
                    textAlign: TextAlign.center, style: appFont(10, w: FontWeight.w400, color: Pal.danger)),
              ),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: onRetry, child: const Text('RETRY')),
          ]),
        ),
      );
}

class EmptyView extends StatelessWidget {
  final String title, hint;
  final IconData icon;
  final String? action;
  final VoidCallback? onAction;
  const EmptyView(this.title, this.hint, {super.key, this.icon = Icons.inbox_outlined, this.action, this.onAction});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 44, color: Pal.accent.withValues(alpha: .6)),
            const SizedBox(height: 12),
            Text(title.toUpperCase(), textAlign: TextAlign.center, style: appFont(13)),
            const SizedBox(height: 6),
            Text(hint, textAlign: TextAlign.center, style: appFont(10, w: FontWeight.w400, color: Pal.text2)),
            if (action != null) ...[
              const SizedBox(height: 14),
              OutlinedButton(onPressed: onAction, child: Text(action!.toUpperCase())),
            ],
          ]),
        ),
      );
}

const _dayNames = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];
const _monNames = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];

/// Live date + time, ticking every second (only this widget rebuilds).
class LiveClock extends StatefulWidget {
  const LiveClock({super.key});
  @override
  State<LiveClock> createState() => _LiveClockState();
}

class _LiveClockState extends State<LiveClock> {
  late DateTime _now = DateTime.now();
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final h = _now.hour % 12 == 0 ? 12 : _now.hour % 12;
    String two(int v) => v.toString().padLeft(2, '0');
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text('${two(h)}:${two(_now.minute)}:${two(_now.second)} ${_now.hour >= 12 ? 'PM' : 'AM'}',
            style: appFont(14, w: FontWeight.w800, color: Pal.accent)),
        const SizedBox(height: 2),
        Text('${_dayNames[_now.weekday - 1]}, ${_now.day} ${_monNames[_now.month - 1]} ${_now.year}',
            style: appFont(9, w: FontWeight.w500, color: Pal.text2)),
      ],
    );
  }
}

/// Opens a full page (with back button) over the main shell, on the same black/gold backdrop.
Future<T?> openPage<T>(BuildContext context, Widget page, {String title = ''}) =>
    Navigator.of(context).push<T>(MaterialPageRoute(
      builder: (_) => Scaffold(
        backgroundColor: Pal.bg,
        appBar: AppBar(title: Text(title.toUpperCase(), style: appFont(14, color: Colors.white))),
        body: Stack(children: [
          const Positioned.fill(child: GridBackdrop()),
          SafeArea(child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1000), child: page))),
        ]),
      ),
    ));
