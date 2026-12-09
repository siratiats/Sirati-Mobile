import 'dart:async';
import 'dart:ui' show FlutterView;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Dismisses any active text-input focus and, when soft-keyboard view insets
/// are visible, requests the platform text input channel to hide the keyboard.
void dismissKeyboard(BuildContext context) {
  FocusManager.instance.primaryFocus?.unfocus();
  if (MediaQuery.maybeViewInsetsOf(context)?.bottom case final bottom?
      when bottom > 0) {
    unawaited(SystemChannels.textInput.invokeMethod<void>('TextInput.hide'));
  }
}

/// Global tap-outside layer that dismisses the keyboard when the user taps
/// non-interactive areas without intercepting taps on buttons or inputs.
///
/// Also observes platform view-inset transitions on Android so collapsing the
/// soft keyboard with the system Back / hide-IME button unfocuses the active
/// field instead of leaving a stray cursor ready to re-open the IME later.
class KeyboardDismissLayer extends StatefulWidget {
  const KeyboardDismissLayer({super.key, required this.child});

  final Widget child;

  @override
  State<KeyboardDismissLayer> createState() => _KeyboardDismissLayerState();
}

class _KeyboardDismissLayerState extends State<KeyboardDismissLayer>
    with WidgetsBindingObserver {
  FlutterView? _view;
  bool _hadKeyboardInsets = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final view = View.maybeOf(context);
    if (_view != view) {
      _view = view;
      _hadKeyboardInsets = (view?.viewInsets.bottom ?? 0) > 0;
    }
  }

  @override
  void didChangeMetrics() {
    if (!mounted) return;
    final bottom = _view?.viewInsets.bottom ?? 0;
    final isOpen = bottom > 0;
    if (_hadKeyboardInsets &&
        !isOpen &&
        defaultTargetPlatform == TargetPlatform.android) {
      FocusManager.instance.primaryFocus?.unfocus();
    }
    _hadKeyboardInsets = isOpen;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      excludeFromSemantics: true,
      onTap: () => dismissKeyboard(context),
      child: widget.child,
    );
  }
}

/// Navigator observer that clears active focus on route transitions.
///
/// Uses synchronous `unfocus()` on push/replace/swipe-back so incoming routes
/// with `autofocus: true` are never raced by an async hide, and also sends
/// `TextInput.hide` on pop/remove when keyboard insets are still visible.
class KeyboardDismissNavigatorObserver extends NavigatorObserver {
  void _unfocus() {
    FocusManager.instance.primaryFocus?.unfocus();
  }

  void _hideIfKeyboardVisible() {
    _unfocus();
    final context = navigator?.context;
    if (context == null || !context.mounted) return;
    if (MediaQuery.maybeViewInsetsOf(context)?.bottom case final bottom?
        when bottom > 0) {
      unawaited(SystemChannels.textInput.invokeMethod<void>('TextInput.hide'));
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    _unfocus();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    _hideIfKeyboardVisible();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    _unfocus();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didRemove(route, previousRoute);
    _hideIfKeyboardVisible();
  }

  @override
  void didStartUserGesture(
    Route<dynamic> route,
    Route<dynamic>? previousRoute,
  ) {
    super.didStartUserGesture(route, previousRoute);
    _unfocus();
  }
}
