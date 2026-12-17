import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:sirati/core/routing/app_routes.dart';
import 'package:sirati/core/routing/entitlement_store.dart';
import 'package:sirati/core/routing/expand_page_route.dart';
import 'package:sirati/core/routing/fade_through_page_route.dart';
import 'package:sirati/core/storage/guest_session.dart';

/// Feature screens register themselves so `core/` never imports `features/`.
typedef AppRouteWidgetBuilder = Widget Function(ParsedRoute parsed);

/// Optional builder registered by `shared/` so [AppRouter] can upgrade
/// [ExpandFrom] routes without `core/` importing `shared/`.
typedef AppExpandRouteBuilder = MaterialPageRoute<dynamic>? Function(
  Widget child,
  RouteSettings settings,
  ExpandFrom expandFrom,
);

final GlobalKey<NavigatorState> siratiNavigatorKey =
    GlobalKey<NavigatorState>();

/// Declarative router with deep-link parsing and entitlement guards.
class AppRouter {
  AppRouter._();

  static final _DeepLinkObserver _observer = _DeepLinkObserver();
  static bool _bindingInstalled = false;
  static AppRouteWidgetBuilder? _widgets;
  static AppExpandRouteBuilder? _expandRouteBuilder;
  static bool Function(ParsedRoute parsed)? canHandleIncomingRoute;

  static void registerWidgets(AppRouteWidgetBuilder builder) {
    _widgets = builder;
  }

  static void registerExpandRouteBuilder(AppExpandRouteBuilder? builder) {
    _expandRouteBuilder = builder;
  }

  /// Consumed by [SplashScreen] after auth so cold-start deep links survive
  /// the session bootstrap `pushAndRemoveUntil`.
  static String? pendingLocation;

  /// Debug-only routes (the component gallery) exist in debug builds only.
  @visibleForTesting
  static bool debugRoutesEnabled = kDebugMode;

  /// Listen for warm-start OS route pushes (`sirati://app/...`).
  static void install() {
    if (_bindingInstalled) return;
    _bindingInstalled = true;
    WidgetsBinding.instance.addObserver(_observer);
  }

  static String consumePendingLocation() {
    final value = pendingLocation;
    pendingLocation = null;
    return value ?? AppRoutes.home;
  }

  /// After login / splash session restore: home under the stack, then deep link.
  static void openAfterAuth(BuildContext context) {
    // Signed in now: account-only routes open normally again.
    GuestSession.active.value = false;
    final pending = pendingLocation;
    pendingLocation = null;
    if (pending == null ||
        pending == AppRoutes.splash ||
        pending == AppRoutes.home) {
      Navigator.of(context).pushNamedAndRemoveUntil(
        AppRoutes.home,
        (route) => false,
      );
      return;
    }
    if (pending == AppRoutes.myCvs) {
      // A new root: fade through, no slide.
      Navigator.of(context).pushAndRemoveUntil(
        FadeThroughPageRoute<void>(
          settings: const RouteSettings(name: AppRoutes.myCvs),
          builder: (_) => _widgetFor(const ParsedRoute(name: AppRoutes.myCvs)),
        ),
        (route) => false,
      );
      return;
    }
    Navigator.of(context).pushNamedAndRemoveUntil(
      AppRoutes.home,
      (route) => false,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      siratiNavigatorKey.currentState?.pushNamed(pending);
    });
  }

  static String resolveInitialRoute() {
    final preview = _webPreviewRoute();
    if (preview != null) return preview;

    final raw = WidgetsBinding.instance.platformDispatcher.defaultRouteName;
    if (raw.isEmpty || raw == '/') return AppRoutes.splash;

    final parsed = parse(raw);
    if (parsed.ignored) return AppRoutes.splash;
    if (parsed.unknown) {
      pendingLocation = AppRoutes.notFound;
      return AppRoutes.splash;
    }
    if (parsed.name != AppRoutes.splash) return parsed.name;
    return AppRoutes.splash;
  }

  static List<Route<dynamic>> onGenerateInitialRoutes(String initialRoute) {
    final preview = _webPreviewRoute();
    if (preview != null) {
      return [_page(_widgetFor(parse(preview)), preview)];
    }

    final parsed = parse(initialRoute);
    if (parsed.ignored || parsed.name == AppRoutes.splash || parsed.unknown) {
      if (parsed.unknown &&
          initialRoute != '/' &&
          initialRoute != AppRoutes.splash) {
        pendingLocation = AppRoutes.notFound;
      }
      return [
        _page(_widgetFor(const ParsedRoute(name: AppRoutes.splash)),
            AppRoutes.splash),
      ];
    }

    pendingLocation = parsed.name;
    return [
      _page(_widgetFor(const ParsedRoute(name: AppRoutes.splash)),
          AppRoutes.splash),
    ];
  }

  /// Warm-start / subsequent OS deep link.
  static bool handleIncoming(String location) {
    final parsed = parse(location);
    if (parsed.ignored) return false;
    final name = parsed.unknown ? AppRoutes.notFound : parsed.name;
    if (name == AppRoutes.splash) return false;

    final nav = siratiNavigatorKey.currentState;
    if (nav == null ||
        (canHandleIncomingRoute != null && !canHandleIncomingRoute!(parsed))) {
      pendingLocation = name;
      return true;
    }
    nav.pushNamed(name);
    return true;
  }

  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    final parsed = parse(settings.name ?? AppRoutes.splash);
    if (parsed.unknown) {
      return _page(
        _widgetFor(const ParsedRoute(name: AppRoutes.notFound)),
        AppRoutes.notFound,
      );
    }
    final arguments = settings.arguments;
    if (parsed.requiresEntitlement && !EntitlementStore.hasPremium) {
      return _page(
        _widgetFor(
          const ParsedRoute(name: AppRoutes.premium)
              .withArguments(ExpandFrom.unwrap(arguments)),
        ),
        AppRoutes.premium,
        expandFrom: arguments is ExpandFrom ? arguments : null,
      );
    }
    return _page(
      _widgetFor(parsed.withArguments(ExpandFrom.unwrap(arguments))),
      parsed.name,
      expandFrom: arguments is ExpandFrom ? arguments : null,
    );
  }

  static Route<dynamic> onUnknownRoute(RouteSettings settings) {
    return _page(
      _widgetFor(const ParsedRoute(name: AppRoutes.notFound)),
      AppRoutes.notFound,
    );
  }

  static ParsedRoute parse(String location) {
    final raw = location.trim();
    var path = raw;
    if (path.isEmpty) path = AppRoutes.splash;

    Map<String, String> queryParameters = const {};
    final uri = Uri.tryParse(path);
    if (uri != null) {
      if (uri.hasScheme) {
        final scheme = uri.scheme.toLowerCase();
        if (scheme == 'sirati') {
          if (uri.host == 'app') {
            path = uri.path.isEmpty ? AppRoutes.splash : uri.path;
          } else if (uri.host.isNotEmpty) {
            path = '/${uri.host}${uri.path}';
          } else {
            path = uri.path.isEmpty ? AppRoutes.splash : uri.path;
          }
          queryParameters = uri.queryParameters;
        } else if (scheme == 'http' || scheme == 'https') {
          path = uri.path.isEmpty ? AppRoutes.splash : uri.path;
          queryParameters = uri.queryParameters;
        } else {
          // Ignore external non-app schemes (e.g. Google/Apple OAuth callbacks).
          return ParsedRoute(name: raw, ignored: true);
        }
      } else {
        path = uri.path;
        queryParameters = uri.queryParameters;
      }
    }

    if (path.isEmpty) path = AppRoutes.splash;
    if (!path.startsWith('/')) path = '/$path';
    if (path.length > 1 && path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }

    switch (path) {
      case AppRoutes.splash:
      case AppRoutes.home:
      case AppRoutes.login:
      case AppRoutes.register:
      case AppRoutes.history:
      case AppRoutes.createCv:
      case AppRoutes.myCvs:
      case AppRoutes.education:
      case AppRoutes.jobNews:
      case AppRoutes.privacy:
      case AppRoutes.settings:
      case AppRoutes.profile:
      case AppRoutes.notifications:
      case AppRoutes.jobMatch:
      case AppRoutes.improveCv:
      case AppRoutes.atsScan:
      case AppRoutes.documentVault:
      case AppRoutes.savedCvsFolder:
      case AppRoutes.notFound:
        return ParsedRoute(name: path, queryParameters: queryParameters);
      case '/jobs':
        return ParsedRoute(
          name: AppRoutes.jobNews,
          queryParameters: queryParameters,
        );
      case AppRoutes.premium:
        return ParsedRoute(
          name: AppRoutes.premium,
          requiresEntitlement: true,
          queryParameters: queryParameters,
        );
      case AppRoutes.cvBuilder:
        return ParsedRoute(
          name: AppRoutes.cvBuilder,
          queryParameters: queryParameters,
        );
    }

    if (path.startsWith(AppRoutes.cvBuilderPrefix)) {
      final builderId = path.substring(AppRoutes.cvBuilderPrefix.length);
      if (builderId.isNotEmpty) {
        return ParsedRoute(
          name: path,
          stringId: builderId,
          queryParameters: queryParameters,
        );
      }
    }

    final cvId = _idAfter(path, AppRoutes.cvPrefix);
    if (cvId != null) {
      return ParsedRoute(
        name: AppRoutes.cv(cvId),
        id: cvId,
        queryParameters: queryParameters,
      );
    }
    final analysisId = _idAfter(path, AppRoutes.analysisPrefix);
    if (analysisId != null) {
      return ParsedRoute(
        name: AppRoutes.analysis(analysisId),
        id: analysisId,
        queryParameters: queryParameters,
      );
    }
    final educationId = _idAfter(path, AppRoutes.educationItemPrefix);
    if (educationId != null) {
      return ParsedRoute(
        name: AppRoutes.educationItem(educationId),
        id: educationId,
        queryParameters: queryParameters,
      );
    }
    final jobId = _leadingIdAfter(path, AppRoutes.jobNewsItemPrefix) ??
        _leadingIdAfter(path, AppRoutes.jobsItemPrefix);
    if (jobId != null && jobId > 0) {
      final match = queryParameters['action'] == 'match';
      return ParsedRoute(
        name: AppRoutes.jobNewsItem(jobId, match: match),
        id: jobId,
        queryParameters: queryParameters,
      );
    }

    if (path == AppRoutes.gallery && debugRoutesEnabled) {
      return ParsedRoute(name: path, queryParameters: queryParameters);
    }
    return ParsedRoute(
      name: path,
      queryParameters: queryParameters,
      unknown: true,
    );
  }

  static Widget _widgetFor(ParsedRoute parsed) {
    final builder = _widgets;
    assert(
      builder != null,
      'AppRouter.registerWidgets has not been called',
    );
    if (builder == null) {
      throw StateError('AppRouter.registerWidgets has not been called');
    }
    return builder(parsed);
  }

  static String? _webPreviewRoute() {
    if (!kIsWeb) return null;
    return _previewScreen(Uri.base.queryParameters['screen']);
  }

  static String? _previewScreen(String? screen) {
    return switch (screen) {
      'register' => AppRoutes.register,
      'create-cv' => AppRoutes.createCv,
      'mycvs' => AppRoutes.myCvs,
      'education' => AppRoutes.education,
      'history' => AppRoutes.history,
      'job-news' => AppRoutes.jobNews,
      'privacy' => AppRoutes.privacy,
      'home' => AppRoutes.home,
      _ => null,
    };
  }

  static int? _idAfter(String path, String prefix) {
    if (!path.startsWith(prefix)) return null;
    return int.tryParse(path.substring(prefix.length));
  }

  static int? _leadingIdAfter(String path, String prefix) {
    if (!path.startsWith(prefix)) return null;
    final tail = path.substring(prefix.length);
    final match = RegExp(r'^(\d+)(?:-[A-Za-z0-9\-]+)?$').firstMatch(tail);
    if (match == null) return null;
    final parsed = int.tryParse(match.group(1)!);
    return parsed != null && parsed > 0 ? parsed : null;
  }

  /// A page that grows out of [expandFrom] when provided, else the standard
  /// transition.
  static MaterialPageRoute<dynamic> _page(
    Widget child,
    String name, {
    ExpandFrom? expandFrom,
  }) {
    final settings = RouteSettings(name: name);
    if (expandFrom != null) {
      final custom = _expandRouteBuilder?.call(child, settings, expandFrom);
      if (custom != null) return custom;
      return ExpandPageRoute<dynamic>(
        origin: expandFrom.origin,
        settings: settings,
        builder: (_) => child,
      );
    }
    // Home is always the root (after sign-in, "go home"): it fades through
    // rather than sliding in, and plays its own intro.
    if (name == AppRoutes.home) {
      return FadeThroughPageRoute<dynamic>(
        settings: settings,
        builder: (_) => child,
      );
    }
    return MaterialPageRoute<dynamic>(
      settings: settings,
      builder: (_) => child,
    );
  }
}

class _DeepLinkObserver extends WidgetsBindingObserver {
  @override
  Future<bool> didPushRoute(String route) async {
    return AppRouter.handleIncoming(route);
  }

  @override
  Future<bool> didPushRouteInformation(
      RouteInformation routeInformation) async {
    return AppRouter.handleIncoming(routeInformation.uri.toString());
  }
}
