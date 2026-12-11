import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sirati/core/network/api_client.dart';
import 'package:sirati/core/storage/auth_token_store.dart';
import 'package:sirati/core/storage/guest_session.dart';
import 'package:sirati/features/auth/presentation/email_verification_screen.dart';
import 'package:sirati/features/auth/presentation/login_screen.dart';
import 'package:sirati/features/auth/presentation/session_expired_screen.dart';
import 'package:sirati/features/auth/presentation/sign_in_required_screen.dart';
import 'package:sirati/shared/services/local_session_cleanup.dart';
import 'package:sirati/shared/services/notification_service.dart';
import 'package:sirati/shared/services/session_cache.dart';

/// Handles mid-session auth expiry (401) with a single redirect.
class AuthSessionGuard {
  AuthSessionGuard._();

  static bool _handling = false;
  static bool _signInPromptOpen = false;
  static Object? _verifyPromptToken;
  static GlobalKey<NavigatorState>? _navigatorKey;
  static AuthTokenStore tokenStore = const AuthTokenStore();
  static LocalSessionCleanup? _localSessionCleanup;

  static void install({
    required GlobalKey<NavigatorState> navigatorKey,
    AuthTokenStore? store,
  }) {
    _navigatorKey = navigatorKey;
    if (store != null) tokenStore = store;
    // ApiClient invokes this callback without awaiting it. Report cleanup
    // failures through Flutter rather than leaving an unhandled future.
    ApiClient.onAuthExpired = ({String? requestToken}) async {
      try {
        await handleAuthExpired(requestToken: requestToken);
      } on LocalSessionCleanupException catch (error, stackTrace) {
        FlutterError.reportError(FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'auth',
          context: ErrorDescription('while clearing an expired local session'),
        ));
      }
    };
    ApiClient.onEmailNotVerified = handleEmailNotVerified;
  }

  /// Test hook — restores debounce and the default token store.
  static void resetForTest({
    AuthTokenStore? store,
    LocalSessionCleanup? localSessionCleanup,
  }) {
    _handling = false;
    _signInPromptOpen = false;
    _verifyPromptToken = null;
    GuestSession.active.value = false;
    _navigatorKey = null;
    tokenStore = store ?? const AuthTokenStore();
    _localSessionCleanup = localSessionCleanup;
    ApiClient.onAuthExpired = null;
    ApiClient.onEmailNotVerified = null;
  }

  /// Clears the verification-redirect guard only if [token] matches the
  /// currently mounted guard-pushed [EmailVerificationScreen] instance.
  static void clearVerifyPrompt(Object? token) {
    if (token != null && identical(_verifyPromptToken, token)) {
      _verifyPromptToken = null;
    }
  }

  /// Redirects an unverified session (e.g. launched offline into Home) to
  /// [EmailVerificationScreen] once when a protected route answers 403
  /// `email_not_verified`.
  static Future<void> handleEmailNotVerified({String? requestToken}) async {
    if (_handling || _verifyPromptToken != null) return;
    final current = await tokenStore.readToken();
    if (_isStaleRequest(requestToken, current)) return;
    if (_handling || _verifyPromptToken != null) return;
    final nav = _navigatorKey?.currentState;
    if (nav == null) return;
    final token = Object();
    _verifyPromptToken = token;
    final email = SessionCache.instance.user.value?.email ?? '';
    unawaited(nav.pushAndRemoveUntil(
      MaterialPageRoute<void>(
        builder: (_) => EmailVerificationScreen(
          email: email,
          guardToken: token,
        ),
      ),
      (route) => false,
    ));
  }

  /// Clear local session and leave authenticated screens once (parallel 401s
  /// debounce): to [SessionExpiredScreen] when [showMessage], else to Login.
  /// A guest (no token sent or saved) gets [SignInRequiredScreen] instead.
  ///
  /// [requestToken] is the bearer token that received the 401. A delayed
  /// 401 for an older token is ignored when a newer session is already saved.
  static Future<void> handleAuthExpired({
    String? requestToken,
    bool showMessage = true,
  }) async {
    final current = await tokenStore.readToken();
    if (_isGuestRequest(requestToken, current)) {
      GuestSession.active.value = true;
      _showSignInRequired();
      return;
    }
    if (_isStaleRequest(requestToken, current)) return;
    if (_handling) return;
    _handling = true;
    try {
      try {
        await NotificationService.instance.unregisterToken();
      } catch (_) {}
      try {
        await (_localSessionCleanup ??
                LocalSessionCleanup(clearToken: tokenStore.clearToken))
            .run();
      } finally {
        // An expired session must leave authenticated screens even when a
        // local store fails. Preserve the cleanup error for the caller.
        final nav = _navigatorKey?.currentState;
        if (nav != null) {
          unawaited(nav.pushAndRemoveUntil(
            MaterialPageRoute(
              builder: (_) => showMessage
                  ? const SessionExpiredScreen()
                  : const LoginScreen(),
            ),
            (route) => false,
          ));
        }
      }
    } finally {
      // Allow a future expiry after the user logs in again.
      Future<void>.delayed(const Duration(seconds: 2), () {
        _handling = false;
      });
    }
  }

  /// No token was sent and none is saved: a guest reached an endpoint that
  /// needs an account. Nobody was signed out, so there is nothing to clear.
  static bool _isGuestRequest(String? requestToken, String? currentToken) {
    final request = _bareToken(requestToken);
    final current = _bareToken(currentToken);
    return (request == null || request.isEmpty) &&
        (current == null || current.isEmpty);
  }

  /// Invites the guest to sign in on top of where they are (parallel 401s
  /// open it once); closing it returns them there.
  static void _showSignInRequired() {
    final nav = _navigatorKey?.currentState;
    if (nav == null || _signInPromptOpen) return;
    _signInPromptOpen = true;
    unawaited(nav
        .push(MaterialPageRoute<void>(
          builder: (_) => const SignInRequiredScreen(),
        ))
        .whenComplete(() => _signInPromptOpen = false));
  }

  static bool _isStaleRequest(String? requestToken, String? currentToken) {
    final request = _bareToken(requestToken);
    final current = _bareToken(currentToken);

    if (request == null || request.isEmpty) {
      // No snapshot of the failing request. Do not kill a token that was
      // saved after this call started (login racing a startup 401).
      return current != null && current.isNotEmpty;
    }
    // Session was already cleared (e.g. logout or prior expiry); an in-flight
    // 401 for the old token must not hijack LoginScreen with SessionExpired.
    if (current == null || current.isEmpty) return true;
    return request != current;
  }

  static String? _bareToken(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    // A bare scheme ("Bearer " trimmed) carries no token.
    if (trimmed == 'Bearer') return '';
    const prefix = 'Bearer ';
    if (trimmed.startsWith(prefix)) {
      return trimmed.substring(prefix.length).trim();
    }
    return trimmed;
  }
}
