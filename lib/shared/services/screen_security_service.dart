import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Reference-counted controller for native screenshot and screen-recording
/// protection (`FLAG_SECURE` on Android, secure layer + capture shield on iOS).
///
/// Only invokes the platform channel on `0 -> 1` (`enable`) and `1 -> 0`
/// (`disable`) transitions so nested protected screens/widgets never prematurely
/// disable protection. Safe no-op on web, desktop, and when no native handler
/// is registered ([MissingPluginException]).
class ScreenSecurityService {
  ScreenSecurityService._();

  static final ScreenSecurityService instance = ScreenSecurityService._();

  static const String channelName = 'com.sirati.app/screen_security';
  static const MethodChannel channel = MethodChannel(channelName);

  int _refCount = 0;
  bool? _nativeEnabled = false;
  Future<void>? _inFlight;

  /// Number of currently active protection leases.
  int get activeCount => _refCount;

  /// Whether native screen protection is currently requested.
  bool get isProtected => _refCount > 0;

  bool get _isSupportedPlatform {
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
  }

  /// Acquires one protection lease. Serializes native transitions so concurrent
  /// callers await any in-flight `enable` and retries after `PlatformException`.
  Future<void> acquire() {
    _refCount += 1;
    return _enqueueSync();
  }

  /// Releases one protection lease. Disables native protection on `1 -> 0`,
  /// awaiting any prior in-flight `enable` so rapid push/pop never leaks flags.
  Future<void> release() {
    if (_refCount <= 0) return _inFlight ?? Future<void>.value();
    _refCount -= 1;
    return _enqueueSync();
  }

  Future<void> _enqueueSync() {
    final prior = _inFlight;
    final Future<void> next;
    if (prior == null) {
      next = _syncNative();
    } else {
      next = prior.then((_) => _syncNative());
    }
    late final Future<void> tracked;
    tracked = next.catchError((_) {}).whenComplete(() {
      if (identical(_inFlight, tracked)) {
        _inFlight = null;
      }
    });
    _inFlight = tracked;
    return next;
  }

  Future<void> _syncNative() async {
    if (!_isSupportedPlatform) return;
    final wantEnabled = _refCount > 0;
    if (_nativeEnabled == wantEnabled) return;
    try {
      await channel.invokeMethod<void>(wantEnabled ? 'enable' : 'disable');
      _nativeEnabled = wantEnabled;
    } on MissingPluginException {
      // Safe no-op in tests or platforms without the native handler.
      _nativeEnabled = wantEnabled;
    } on PlatformException {
      // Unknown native state: allow the next transition to resync explicitly.
      _nativeEnabled = null;
    }
  }

  /// Resets the internal reference count for isolated unit/widget tests.
  @visibleForTesting
  void resetForTest() {
    _refCount = 0;
    _nativeEnabled = false;
    _inFlight = null;
  }
}

/// Declaratively enables native screenshot and screen-recording protection
/// while mounted, visible ([TickerMode]), and [enabled] is `true`.
///
/// Wrap any sensitive CV preview surface for non-Premium / watermarked views:
/// ```dart
/// ScreenCaptureGuard(
///   enabled: !status.isPremium || status.downloadLocked,
///   child: previewWidget,
/// )
/// ```
class ScreenCaptureGuard extends StatefulWidget {
  const ScreenCaptureGuard({
    super.key,
    required this.child,
    this.enabled = true,
  });

  final Widget child;
  final bool enabled;

  @override
  State<ScreenCaptureGuard> createState() => _ScreenCaptureGuardState();
}

class _ScreenCaptureGuardState extends State<ScreenCaptureGuard> {
  bool _acquired = false;
  bool _tickersOn = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickersOn = TickerMode.valuesOf(context).enabled;
    _sync(widget.enabled && _tickersOn);
  }

  @override
  void didUpdateWidget(covariant ScreenCaptureGuard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync(widget.enabled && _tickersOn);
  }

  @override
  void dispose() {
    _sync(false);
    super.dispose();
  }

  void _sync(bool shouldAcquire) {
    if (shouldAcquire == _acquired) return;
    _acquired = shouldAcquire;
    if (shouldAcquire) {
      unawaited(ScreenSecurityService.instance.acquire());
    } else {
      unawaited(ScreenSecurityService.instance.release());
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
