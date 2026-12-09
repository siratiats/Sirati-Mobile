import 'package:sirati/shared/navigation/dashboard_tab.dart';

/// Screens a push notification can open on top of the shell.
enum NotificationScreen {
  notifications,
  cvAnalysis,
  history,
  cvGenerator,
  settings,
}

/// Where a tapped push notification should take the user.
sealed class NotificationTarget {
  const NotificationTarget();
}

/// Switch the shell to [tab]; for education, optionally open [educationId];
/// for job news, optionally open [jobNewsId] and emphasize CV tailoring when
/// [openJobMatch] is true.
final class OpenTab extends NotificationTarget {
  const OpenTab(
    this.tab, {
    this.educationId,
    this.jobNewsId,
    this.openJobMatch = false,
  });

  final DashboardTab tab;
  final int? educationId;
  final int? jobNewsId;
  final bool openJobMatch;

  @override
  bool operator ==(Object other) =>
      other is OpenTab &&
      other.tab == tab &&
      other.educationId == educationId &&
      other.jobNewsId == jobNewsId &&
      other.openJobMatch == openJobMatch;

  @override
  int get hashCode =>
      Object.hash(tab, educationId, jobNewsId, openJobMatch);

  @override
  String toString() =>
      'OpenTab($tab, educationId: $educationId, jobNewsId: $jobNewsId, openJobMatch: $openJobMatch)';
}

final class OpenScreen extends NotificationTarget {
  const OpenScreen(this.screen);

  final NotificationScreen screen;

  @override
  bool operator ==(Object other) =>
      other is OpenScreen && other.screen == screen;

  @override
  int get hashCode => screen.hashCode;

  @override
  String toString() => 'OpenScreen($screen)';
}

/// Open generated CV [id] (on top of the My CVs tab).
final class OpenGeneratedCv extends NotificationTarget {
  const OpenGeneratedCv(this.id);

  final int id;

  @override
  bool operator ==(Object other) => other is OpenGeneratedCv && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'OpenGeneratedCv($id)';
}

/// Open [url] externally. The launcher validates the scheme; an unsafe or
/// missing URL is a no-op there.
final class OpenExternalUrl extends NotificationTarget {
  const OpenExternalUrl(this.url);

  final String? url;

  @override
  bool operator ==(Object other) =>
      other is OpenExternalUrl && other.url == url;

  @override
  int get hashCode => url.hashCode;

  @override
  String toString() => 'OpenExternalUrl($url)';
}

/// Resolves a notification payload (`action_type` / `action_url`) to a
/// target. `open_cv` and `job_news` are the action types the server's CV-ready
/// and matching-job pushes use; their urls are in-app routes too. Anything
/// unrecognised falls back to the notifications inbox so a
/// tap is never silently dropped.
NotificationTarget resolveNotificationTarget(Map<String, dynamic> data) {
  final actionType = data['action_type']?.toString();
  final actionUrl = data['action_url']?.toString();
  return switch (actionType) {
    'url' => OpenExternalUrl(actionUrl),
    'screen' || 'open_cv' || 'job_news' => _resolveWithJobFallback(
        actionType: actionType!,
        actionUrl: actionUrl,
        data: data,
      ),
    _ => const OpenScreen(NotificationScreen.notifications),
  };
}

NotificationTarget _resolveWithJobFallback({
  required String actionType,
  required String? actionUrl,
  required Map<String, dynamic> data,
}) {
  final resolved = resolveScreenRoute(actionUrl);
  final fallbackJobId = _parsePositiveId(data['job_id']) ??
      (data['data'] is Map ? _parsePositiveId((data['data'] as Map)['job_id']) : null);

  if (resolved is OpenTab &&
      resolved.tab == DashboardTab.jobNews &&
      resolved.jobNewsId == null &&
      fallbackJobId != null) {
    return OpenTab(
      DashboardTab.jobNews,
      jobNewsId: fallbackJobId,
      openJobMatch: resolved.openJobMatch,
    );
  }
  if (actionType == 'job_news' &&
      resolved == const OpenScreen(NotificationScreen.notifications) &&
      fallbackJobId != null) {
    return OpenTab(DashboardTab.jobNews, jobNewsId: fallbackJobId);
  }
  return resolved;
}

int? _parsePositiveId(Object? value) {
  final parsed = switch (value) {
    final int n => n,
    final num n when n.isFinite && n == n.truncate() => n.toInt(),
    final String s => int.tryParse(s.trim()),
    _ => null,
  };
  return parsed != null && parsed > 0 ? parsed : null;
}

/// Maps an in-app route such as `/education/12` or `jobs?ref=push`. A leading
/// `mobile/` (API-style paths such as `/mobile/job-news/5`) is ignored.
NotificationTarget resolveScreenRoute(String? route) {
  const inbox = OpenScreen(NotificationScreen.notifications);
  // Leading slashes are stripped first: `//home` would otherwise parse as a
  // host, not a path.
  final path = (route ?? '').trim().replaceFirst(RegExp('^/+'), '');
  final uri = Uri.tryParse(path);
  var segments =
      uri?.pathSegments.where((s) => s.isNotEmpty).toList() ?? const <String>[];
  if (segments.length > 1 && segments.first.toLowerCase() == 'mobile') {
    segments = segments.sublist(1);
  }
  if (segments.isEmpty) return inbox;

  final root = segments.first.toLowerCase();
  final id = segments.length > 1 ? int.tryParse(segments[1]) : null;
  final openJobMatch = uri?.queryParameters.entries.any(
        (e) =>
            e.key.trim().toLowerCase() == 'action' &&
            e.value.trim().toLowerCase() == 'match',
      ) ??
      false;

  return switch (root) {
    'home' => const OpenTab(DashboardTab.home),
    'my-cvs' || 'mycvs' || 'cv' => id != null && id > 0
        ? OpenGeneratedCv(id)
        : const OpenTab(DashboardTab.myCvs),
    'education' => OpenTab(
        DashboardTab.education,
        educationId: id != null && id > 0 ? id : null,
      ),
    'job-news' || 'jobs' => OpenTab(
        DashboardTab.jobNews,
        jobNewsId: id != null && id > 0 ? id : null,
        openJobMatch: openJobMatch,
      ),
    'cv-analysis' ||
    'analysis-new' =>
      const OpenScreen(NotificationScreen.cvAnalysis),
    // A specific analysis is reached through history; without an id the
    // user most likely wants to start a new one.
    'analysis' => OpenScreen(
        id != null ? NotificationScreen.history : NotificationScreen.cvAnalysis,
      ),
    'create-cv' ||
    'cv-generator' =>
      const OpenScreen(NotificationScreen.cvGenerator),
    'notifications' => inbox,
    'settings' => const OpenScreen(NotificationScreen.settings),
    _ => inbox,
  };
}
