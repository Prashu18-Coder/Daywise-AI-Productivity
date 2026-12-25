import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'providers.dart';

String _uuid() {
  final r = Random.secure();
  String h(int n) => List.generate(n, (_) => r.nextInt(16).toRadixString(16)).join();
  return '${h(8)}-${h(4)}-4${h(3)}-${(8 + r.nextInt(4)).toRadixString(16)}${h(3)}-${h(12)}';
}

class FocusState {
  final String? id, taskId, subjectId;
  final int totalSec, startedMs, tick;
  final int? endMs, pausedLeft;
  final bool isBreak, offerBreak, saveFailed;
  const FocusState({
    this.id, this.taskId, this.subjectId, this.totalSec = 0, this.startedMs = 0, this.tick = 0,
    this.endMs, this.pausedLeft, this.isBreak = false, this.offerBreak = false, this.saveFailed = false,
  });
  bool get active => id != null;
  bool get paused => pausedLeft != null;

  /// Remaining seconds, always derived from timestamps (survives tab changes and reloads).
  int get left {
    if (pausedLeft != null) return pausedLeft!;
    if (endMs == null) return 0;
    final l = ((endMs! - DateTime.now().millisecondsSinceEpoch) / 1000).ceil();
    return l < 0 ? 0 : l;
  }

  FocusState withTimes({int? endMs, int? pausedLeft}) => FocusState(
      id: id, taskId: taskId, subjectId: subjectId, totalSec: totalSec, startedMs: startedMs,
      tick: tick + 1, endMs: endMs, pausedLeft: pausedLeft, isBreak: isBreak);
  FocusState ticked() => FocusState(
      id: id, taskId: taskId, subjectId: subjectId, totalSec: totalSec, startedMs: startedMs,
      tick: tick + 1, endMs: endMs, pausedLeft: pausedLeft, isBreak: isBreak);
}

class FocusCtl extends Notifier<FocusState> {
  Timer? _t;

  @override
  FocusState build() {
    ref.onDispose(() => _t?.cancel());
    _load();
    return const FocusState();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString('focus_state');
    if (raw == null) return;
    final j = jsonDecode(raw);
    state = FocusState(
      id: j['id'], taskId: j['taskId'], subjectId: j['subjectId'], totalSec: j['total'],
      startedMs: j['started'], endMs: j['end'], pausedLeft: j['paused'], isBreak: j['brk'] == true,
    );
    _ticker();
    if (!state.paused && state.left == 0) await _complete();
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    final s = state;
    if (!s.active) {
      await p.remove('focus_state');
      return;
    }
    await p.setString('focus_state', jsonEncode({
      'id': s.id, 'taskId': s.taskId, 'subjectId': s.subjectId, 'total': s.totalSec,
      'started': s.startedMs, 'end': s.endMs, 'paused': s.pausedLeft, 'brk': s.isBreak,
    }));
  }

  void _ticker() {
    _t?.cancel();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!state.active) {
        _t?.cancel();
      } else if (!state.paused && state.left == 0) {
        _complete();
      } else {
        state = state.ticked();
      }
    });
  }

  Future<void> start(int minutes, {String? taskId, String? subjectId, bool isBreak = false}) async {
    if (state.active || minutes < 1) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    state = FocusState(
      id: _uuid(), taskId: taskId, subjectId: subjectId, totalSec: minutes * 60,
      startedMs: now, endMs: now + minutes * 60000, isBreak: isBreak,
    );
    _ticker();
    await _save();
  }

  Future<void> pause() async {
    if (!state.active || state.paused) return;
    state = state.withTimes(pausedLeft: state.left);
    await _save();
  }

  Future<void> resume() async {
    if (!state.paused) return;
    state = state.withTimes(endMs: DateTime.now().millisecondsSinceEpoch + state.pausedLeft! * 1000);
    await _save();
  }

  /// Stopping early discards the session: abandoned sessions never count as study time.
  Future<void> stop() async {
    _t?.cancel();
    state = const FocusState();
    await _save();
  }

  void dismissOffer() => state = const FocusState();

  Future<void> _complete() async {
    final s = state;
    _t?.cancel();
    state = FocusState(offerBreak: !s.isBreak);
    await _save();
    if (s.isBreak || s.id == null) return;
    try {
      // Fixed client-generated id + ignoreDuplicates: a session can only be stored once.
      await sb.from('study_sessions').upsert({
        'id': s.id,
        'kind': 'focus',
        'minutes': (s.totalSec / 60).round(),
        'subject_id': s.subjectId,
        'task_id': s.taskId,
        'started_at': DateTime.fromMillisecondsSinceEpoch(s.startedMs).toUtc().toIso8601String(),
      }, onConflict: 'id', ignoreDuplicates: true);
      ref.invalidate(sessionsProvider);
    } catch (_) {
      state = const FocusState(offerBreak: true, saveFailed: true);
    }
  }
}

final focusProvider = NotifierProvider<FocusCtl, FocusState>(FocusCtl.new);
