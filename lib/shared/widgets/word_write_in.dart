import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';

/// Writes text into a field a few whole words at a time, so AI text looks
/// written rather than pasted. Words are never split, so Arabic letters stay
/// joined.
///
/// Aligns frame steps to vsync via [SchedulerBinding] when available (eliminating
/// cadence jitter on 90Hz/120Hz Android displays) and falls back to [Timer] in
/// headless Dart tests.
class WordWriteIn {
  WordWriteIn._(this._frames, this._write, this._current);

  /// Time per frame.
  static const step = Duration(milliseconds: 30);

  /// Pace for short texts.
  static const perWord = Duration(milliseconds: 18);

  /// The whole write-in never takes longer than this.
  static const maxDuration = Duration(milliseconds: 900);

  final List<String> _frames;
  final void Function(String) _write;
  final String Function() _current;
  Timer? _timer;
  bool _vsyncActive = false;
  Duration? _lastFrameAt;
  int _next = 0;
  String? _last;

  /// Whether it is still writing.
  bool get active => _timer != null || _vsyncActive;

  /// The texts shown, frame by frame: growing by whole words, ending with
  /// [text] exactly. Empty or one-word text is a single frame.
  static List<String> framesFor(String text) {
    final ends = [
      for (final m in RegExp(r'\s*\S+').allMatches(text)) m.end,
    ];
    if (ends.length <= 1) return [text];
    final words = ends.length;
    final totalMs = math.min(
      maxDuration.inMilliseconds,
      words * perWord.inMilliseconds,
    );
    final count = math.max(1, totalMs ~/ step.inMilliseconds);
    final perFrame = (words / count).ceil();
    return [
      for (var w = perFrame; w < words; w += perFrame)
        text.substring(0, ends[w - 1]),
      text,
    ];
  }

  /// Starts writing [text] through [write]. [current] reads the field, to
  /// notice someone else's change. Without [animate] (reduced motion, a
  /// screen reader) the whole text is written at once.
  static WordWriteIn start({
    required String text,
    required void Function(String) write,
    required String Function() current,
    required bool animate,
  }) {
    final frames = animate ? framesFor(text) : [text];
    final writer = WordWriteIn._(frames, write, current);
    writer._tick();
    if (writer._next < frames.length) {
      writer._scheduleNext();
    }
    return writer;
  }

  void _scheduleNext() {
    SchedulerBinding? binding;
    try {
      binding = SchedulerBinding.instance;
    } catch (_) {
      binding = null;
    }
    if (binding != null && binding.hasScheduledFrame) {
      _vsyncActive = true;
      binding.scheduleFrameCallback(_onVsync);
    } else {
      _timer = Timer.periodic(step, (_) => _tick());
    }
  }

  void _onVsync(Duration timestamp) {
    if (!_vsyncActive) return;
    _lastFrameAt ??= timestamp;
    if (timestamp - _lastFrameAt! >= step) {
      _lastFrameAt = timestamp;
      _tick();
    }
    if (_vsyncActive) {
      SchedulerBinding.instance.scheduleFrameCallback(_onVsync);
    }
  }

  void _tick() {
    if (_last != null && _current() != _last) {
      cancel();
      return;
    }
    final frame = _frames[_next++];
    _last = frame;
    _write(frame);
    if (_next >= _frames.length) cancel();
  }

  /// Stops without writing anything more.
  void cancel() {
    _timer?.cancel();
    _timer = null;
    _vsyncActive = false;
  }
}
