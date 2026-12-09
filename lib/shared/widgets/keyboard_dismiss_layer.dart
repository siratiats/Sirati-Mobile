import 'dart:async';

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
class KeyboardDismissLayer extends StatelessWidget {
  const KeyboardDismissLayer({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      excludeFromSemantics: true,
      onTap: () => dismissKeyboard(context),
      child: child,
    );
  }
}

/// Navigator observer that clears active focus on route transitions.
///
/// Only calls `unfocus()` synchronously and never sends `TextInput.hide` so
/// incoming routes with `autofocus: true` are never raced by an async hide.
class KeyboardDismissNavigatorObserver extends NavigatorObserver {
  void _unfocus() {
    FocusManager.instance.primaryFocus?.unfocus();
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    _unfocus();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    _unfocus();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    _unfocus();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didRemove(route, previousRoute);
    _unfocus();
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
