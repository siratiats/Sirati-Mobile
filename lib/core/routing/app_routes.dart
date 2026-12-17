/// Named route table (SIRATI-13).
class AppRoutes {
  AppRoutes._();

  static const splash = '/';
  static const home = '/home';
  static const login = '/login';
  static const register = '/register';
  static const history = '/history';
  static const createCv = '/create-cv';
  static const myCvs = '/mycvs';
  static const education = '/education';
  static const jobNews = '/job-news';
  static const privacy = '/privacy';
  static const settings = '/settings';
  static const profile = '/profile';
  static const notifications = '/notifications';
  static const premium = '/premium';
  static const gallery = '/gallery';
  static const cvBuilder = '/builder';
  static const jobMatch = '/job-match';
  static const improveCv = '/improve-cv';
  static const atsScan = '/scan';
  static const documentVault = '/document-vault';
  static const savedCvsFolder = '/saved-cvs-folder';
  static const notFound = '/not-found';

  static const cvPrefix = '/cv/';
  static const cvBuilderPrefix = '/builder/';
  static const analysisPrefix = '/analysis/';
  static const educationItemPrefix = '/education/';
  static const jobNewsItemPrefix = '/job-news/';
  static const jobsItemPrefix = '/jobs/';

  static String cv(int id) => '$cvPrefix$id';
  static String builder([String? id]) =>
      id != null ? '$cvBuilderPrefix$id' : cvBuilder;
  static String analysis(int id) => '$analysisPrefix$id';
  static String educationItem(int id) => '$educationItemPrefix$id';
  static String jobNewsItem(int id, {bool match = false}) =>
      match ? '$jobNewsItemPrefix$id?action=match' : '$jobNewsItemPrefix$id';
}

/// Arguments for [AppRoutes.atsScan]: a saved CV to scan, or the upload
/// source preselected.
class AtsScanArgs {
  const AtsScanArgs({this.cvId, this.upload = false});

  final int? cvId;
  final bool upload;
}

class ParsedRoute {
  const ParsedRoute({
    required this.name,
    this.id,
    this.stringId,
    this.queryParameters = const {},
    this.requiresEntitlement = false,
    this.unknown = false,
    this.ignored = false,
    this.arguments,
  });

  /// `RouteSettings.arguments` of the push that produced this route.
  final Object? arguments;

  ParsedRoute withArguments(Object? arguments) => ParsedRoute(
        name: name,
        id: id,
        stringId: stringId,
        queryParameters: queryParameters,
        requiresEntitlement: requiresEntitlement,
        unknown: unknown,
        ignored: ignored,
        arguments: arguments,
      );

  final String name;
  final int? id;
  final String? stringId;
  final Map<String, String> queryParameters;
  final bool requiresEntitlement;
  final bool unknown;

  /// True for external non-app URL schemes (e.g. Google / Apple OAuth
  /// callbacks) that the OS forwards to the app delegate and the router must
  /// silently ignore rather than pushing [AppRoutes.notFound].
  final bool ignored;
}
