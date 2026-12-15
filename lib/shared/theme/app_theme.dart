import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/shared/theme/app_typography.dart';
import 'package:sirati/shared/theme/page_surface.dart';
import 'package:sirati/shared/theme/sirati_colors.dart';
import 'package:sirati/shared/widgets/form_fields.dart';
import 'package:sirati/shared/widgets/motion.dart';

export 'package:sirati/shared/theme/app_contrast.dart';
export 'package:sirati/shared/theme/app_typography.dart';
export 'package:sirati/shared/theme/page_surface.dart';
export 'package:sirati/shared/theme/sirati_colors.dart';

/// Light-mode static palette — source of truth for [SiratiColors.light].
/// Prefer [context.sirati] in widgets so dark mode resolves correctly.
class AppColors {
  // ── Brand teal ──
  static const primary = Color(0xFF007F73);
  static const primaryDark = Color(0xFF006A60);
  static const primaryLight = Color(0xFFDDF6F3);
  static const primaryMid = Color(0xFF59DAC9);
  static const primaryContainer = Color(0xFF007F73);
  static const onPrimary = Color(0xFFFFFFFF);

  /// Foreground-safe brand ink (see SiratiColors.primaryInk).
  static const primaryInk = Color(0xFF006A60);

  static const teal = Color(0xFF007F73);
  static const tealLight = Color(0xFFDDF6F3);
  static const tealDark = Color(0xFF006A60);

  static const amber = Color(0xFFC97F1B);
  static const amberLight = Color(0xFFFDE9C7);
  static const amberAccent = Color(0xFFF2A93D);

  static const red = Color(0xFFC73B36);
  static const redLight = Color(0xFFFFE1DE);

  static const tertiary = Color(0xFF9A4528);
  static const tertiaryLight = Color(0xFFFFDBD0);

  static const error = Color(0xFFC73B36);
  static const errorLight = redLight;
  static const success = Color(0xFF2E7D5B);
  static const successLight = Color(0xFFD7F0E5);
  static const warning = Color(0xFFC97F1B);
  static const warningLight = Color(0xFFFDE9C7);
  static const info = Color(0xFF006A60);
  static const infoLight = Color(0xFFDDF6F3);

  static const surface = Color(0xFFFFFFFF);
  static const background = Color(0xFFFFFFFF);
  static const surfaceLow = Color(0xFFF2F1EC);
  static const surfaceContainer = Color(0xFFEDECE6);
  static const surfaceHigh = Color(0xFFE7E5DE);
  static const border = Color(0xFFD3E3DF);
  static const borderStrong = Color(0xFFBBC9C6);

  static const textPrimary = Color(0xFF171D1B);
  static const textSecondary = Color(0xFF3C4947);
  static const textHint = Color(0xFF54615E);

  static const softShadow = [
    BoxShadow(color: Color(0x0D000000), blurRadius: 12, offset: Offset(0, 4)),
  ];
}

/// Spacing scale — use only these values for layout padding/gaps.
class AppSpacing {
  static const xxs = 4.0;
  static const xs = 8.0;
  static const sm = 12.0;
  static const md = 16.0;
  static const lg = 20.0;
  static const xl = 24.0;
  static const xxl = 32.0;

  static double pageGutter(double width) => width >= 780 ? lg + 4 : lg;

  /// Extra scroll padding for screens that float their own action bar or FAB
  /// OVER the list. The dashboard Scaffold already lays its body out above the
  /// bottom navigation bar (`extendBody` is false), so these values must not be
  /// used just to "clear the nav bar" -- doing so leaves a visible empty band
  /// under the last card, which is very obvious on short screens and on iOS
  /// where bouncing physics let you drag it further into view.
  static const scrollBottomNav = 104.0;
  static const scrollBottomNavFab = 156.0;

  /// Trailing breathing room for a plain tab list inside the dashboard shell.
  static const scrollBottomTab = 32.0;

  static const scale = <double>[xxs, xs, sm, md, lg, xl, xxl];
}

/// Elevation steps per surface type (SIRATI-19).
///
/// Ordinary cards are flat so [AppCard] and [AppSurfaceCard] share one
/// shadow. Sheets and dialogs stay raised.
class AppElevation {
  static const none = 0.0;
  static const card = 0.0;
  static const raised = 3.0;
  static const sheet = 6.0;
  static const dialog = 12.0;
}

/// Shadows derived from [AppElevation] + the active palette.
class AppShadows {
  static List<BoxShadow> of(SiratiColors colors, {required double elevation}) {
    if (elevation <= 0) return const <BoxShadow>[];
    final dark = colors.surface.computeLuminance() < 0.5;
    final opacity = dark ? 0.36 : 0.08;
    return [
      BoxShadow(
        color: Color.fromRGBO(0, 0, 0, opacity),
        blurRadius: elevation * 2.4,
        offset: Offset(0, elevation * 0.6),
      ),
    ];
  }

  /// Same shadow cast upward, for bars pinned to the bottom of the screen.
  static List<BoxShadow> above(
    SiratiColors colors, {
    required double elevation,
  }) =>
      [
        for (final s in of(colors, elevation: elevation))
          s.copyWith(offset: Offset(0, -s.offset.dy)),
      ];
}

/// Shared type ramp. [colors] is required so dark-mode text cannot silently
/// fall back to the light palette (SIRATI-80).
///
/// All styles come from [AppTypography] tokens (SIRATI-18).
class AppTextStyles {
  static bool _arabicDefault() => AppLocale.isRtl;

  static TextStyle titleLg(SiratiColors colors, {bool? arabic}) {
    return AppTypography.titleLg.resolve(
      arabic: arabic ?? _arabicDefault(),
      color: colors.textPrimary,
    );
  }

  static TextStyle titleMd(SiratiColors colors, {bool? arabic}) {
    return AppTypography.titleMd.resolve(
      arabic: arabic ?? _arabicDefault(),
      color: colors.textPrimary,
    );
  }

  static TextStyle titleSm(SiratiColors colors, {bool? arabic}) {
    return AppTypography.titleSm.resolve(
      arabic: arabic ?? _arabicDefault(),
      color: colors.textPrimary,
    );
  }

  static TextStyle bodyMd(SiratiColors colors, {bool? arabic}) {
    return AppTypography.bodyMd.resolve(
      arabic: arabic ?? _arabicDefault(),
      color: colors.textPrimary,
    );
  }

  static TextStyle bodySm(SiratiColors colors, {bool? arabic}) {
    return AppTypography.bodySm.resolve(
      arabic: arabic ?? _arabicDefault(),
      color: colors.textSecondary,
    );
  }

  static TextStyle labelMd(SiratiColors colors, {bool? arabic}) {
    return AppTypography.labelMd.resolve(
      arabic: arabic ?? _arabicDefault(),
      color: colors.textSecondary,
    );
  }

  static TextStyle displayStat(SiratiColors colors, {bool? arabic}) {
    return AppTypography.displayMd.resolve(
      arabic: arabic ?? _arabicDefault(),
      color: colors.textPrimary,
    );
  }
}

/// Unified scroll behavior providing bouncing physics on iOS and mobile.
class SiratiScrollBehavior extends MaterialScrollBehavior {
  const SiratiScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    switch (getPlatform(context)) {
      case TargetPlatform.iOS:
      case TargetPlatform.android:
      case TargetPlatform.fuchsia:
        return const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        );
      case TargetPlatform.macOS:
      case TargetPlatform.linux:
      case TargetPlatform.windows:
        return super.getScrollPhysics(context);
    }
  }

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    switch (getPlatform(context)) {
      case TargetPlatform.iOS:
      case TargetPlatform.android:
      case TargetPlatform.fuchsia:
        return child;
      case TargetPlatform.macOS:
      case TargetPlatform.linux:
      case TargetPlatform.windows:
        return super.buildOverscrollIndicator(context, child, details);
    }
  }
}

class AppTheme {
  static final ThemeData _lightArabic = _build(
    SiratiColors.light,
    Brightness.light,
    arabic: true,
  );
  static final ThemeData _lightLatin = _build(
    SiratiColors.light,
    Brightness.light,
    arabic: false,
  );
  static final ThemeData _darkArabic = _build(
    SiratiColors.dark,
    Brightness.dark,
    arabic: true,
  );
  static final ThemeData _darkLatin = _build(
    SiratiColors.dark,
    Brightness.dark,
    arabic: false,
  );

  static ThemeData get light => _lightArabic;

  static ThemeData get dark => _darkArabic;

  static ThemeData lightFor({required bool arabic}) =>
      arabic ? _lightArabic : _lightLatin;

  static ThemeData darkFor({required bool arabic}) =>
      arabic ? _darkArabic : _darkLatin;

  static ThemeData _build(
    SiratiColors c,
    Brightness brightness, {
    required bool arabic,
  }) {
    final isDark = brightness == Brightness.dark;
    return ThemeData(
      useMaterial3: true,
      applyElevationOverlayColor: false,
      brightness: brightness,
      extensions: [c],
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: c.primary,
        onPrimary: c.onPrimary,
        secondary: c.amber,
        onSecondary: const Color(0xFF1A1200),
        secondaryContainer: c.primaryLight,
        onSecondaryContainer: c.primaryInk,
        tertiary: c.tertiary,
        onTertiary: isDark ? const Color(0xFF21120D) : Colors.white,
        tertiaryContainer: c.tertiaryLight,
        onTertiaryContainer: isDark ? c.tertiary : const Color(0xFF9A4528),
        error: c.error,
        onError: c.onError,
        surface: c.surface,
        onSurface: c.textPrimary,
      ),
      // Plain white page (iOS 26); grouped pages opt in with GroupedSurface.
      scaffoldBackgroundColor: c.pageBackground,
      fontFamily: 'IBM Plex Sans Arabic',
      textTheme: AppTypography.textTheme(c, arabic: arabic),
      appBarTheme: AppBarTheme(
        // Clear at rest; once content scrolls under it the bar turns to the
        // frosted glass tint (iOS scroll-edge style), without a shadow.
        backgroundColor: barColor(c, c.pageBackground),
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        foregroundColor: c.textPrimary,
        elevation: 0,
        centerTitle: true,
        systemOverlayStyle: systemUiOverlayStyle(c, brightness),
        titleTextStyle: AppTypography.titleLg.resolve(
          arabic: arabic,
          color: c.textPrimary,
        ),
        iconTheme: IconThemeData(color: c.textSecondary, size: 22),
      ),
      // Menus open just under their button as rounded glass-edged cards.
      popupMenuTheme: PopupMenuThemeData(
        color: c.surface,
        surfaceTintColor: Colors.transparent,
        elevation: AppElevation.sheet,
        position: PopupMenuPosition.under,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.lg),
          side: BorderSide(color: c.glassEdge),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: c.primary,
          foregroundColor: c.onPrimary,
          minimumSize: const Size.fromHeight(54),
          elevation: 0,
          shape: const StadiumBorder(),
          textStyle: AppTypography.labelLg.resolve(arabic: arabic),
        ),
      ),
      // Secondary actions: a grey filled capsule with no outline.
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: secondaryButtonStyle(c, c.cardFill).copyWith(
          minimumSize: const WidgetStatePropertyAll(Size.fromHeight(54)),
          textStyle: WidgetStatePropertyAll(
            AppTypography.labelLg.resolve(arabic: arabic),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: c.primaryInk,
          textStyle: AppTypography.labelMd.resolve(arabic: arabic),
        ),
      ),
      inputDecorationTheme: AppFormStyles.inputThemeFor(
        c,
        arabic: arabic,
        fill: c.cardFill,
      ),
      // Borderless, unshadowed grey cards on the plain page.
      cardTheme: CardThemeData(
        color: c.cardFill,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.cardAll,
          side: BorderSide.none,
        ),
        margin: EdgeInsets.zero,
      ),
      // Inset-grouped rows: 17pt name, 13pt grey caption, ~54pt row.
      listTileTheme: ListTileThemeData(
        titleTextStyle: AppTypography.bodyXl.resolve(
          arabic: arabic,
          color: c.textPrimary,
        ),
        subtitleTextStyle: AppTypography.caption.resolve(
          arabic: arabic,
          color: c.textSecondary,
        ),
        leadingAndTrailingTextStyle: AppTypography.bodyXl.resolve(
          arabic: arabic,
          color: c.textSecondary,
        ),
        iconColor: c.textSecondary,
        textColor: c.textPrimary,
        selectedColor: c.primaryInk,
        contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        minTileHeight: 54,
      ),
      // iOS-style switch in Sirati teal. The off track uses [outline] so the
      // control keeps 3:1 against any row fill (an iOS grey track does not).
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? c.onPrimary.withValues(alpha: .6)
              : c.onPrimary,
        ),
        trackColor: WidgetStateProperty.resolveWith((states) {
          final track =
              states.contains(WidgetState.selected) ? c.primary : c.outline;
          return states.contains(WidgetState.disabled)
              ? track.withValues(alpha: .38)
              : track;
        }),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      // Sheets: large top corners and no grabber, on the grouped background.
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.groupedBackground,
        modalBackgroundColor: c.groupedBackground,
        surfaceTintColor: Colors.transparent,
        showDragHandle: false,
        elevation: AppElevation.sheet,
        modalElevation: AppElevation.sheet,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.sheetTop),
      ),
      // Filled capsule chips: grey at rest, teal tint when selected. The
      // checkmark stays on so selection never rests on colour alone.
      chipTheme: ChipThemeData(
        backgroundColor: c.cardFill,
        disabledColor: c.cardFill,
        selectedColor: c.primaryLight,
        surfaceTintColor: Colors.transparent,
        checkmarkColor: c.primaryInk,
        showCheckmark: true,
        labelStyle: AppTypography.labelMd.resolve(arabic: arabic).copyWith(
              color: chipLabelColor(c),
            ),
        iconTheme: IconThemeData(color: c.textSecondary, size: 18),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        shape: const StadiumBorder(),
        side: BorderSide.none,
      ),
      // Hairline separators: thickness 0 draws exactly one device pixel.
      dividerTheme:
          DividerThemeData(color: c.separator, thickness: 0, space: 0),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: c.surface,
        selectedItemColor: c.primaryInk,
        unselectedItemColor: c.textHint,
        selectedLabelStyle: AppTypography.labelSm.resolve(arabic: arabic),
        unselectedLabelStyle: AppTypography.labelSm.resolve(arabic: arabic),
        elevation: 0,
        type: BottomNavigationBarType.fixed,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: c.primaryInk,
        unselectedLabelColor: c.textHint,
        indicatorColor: c.primaryInk,
        labelStyle: AppTypography.labelLg.resolve(arabic: arabic),
        unselectedLabelStyle: AppTypography.labelLg.resolve(arabic: arabic),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: c.primaryInk,
        linearTrackColor: c.border,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: c.groupedCard,
        surfaceTintColor: Colors.transparent,
        elevation: AppElevation.dialog,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sheet),
        ),
        titleTextStyle: AppTypography.headline.resolve(
          arabic: arabic,
          color: c.textPrimary,
        ),
        contentTextStyle: AppTypography.bodyMd.resolve(
          arabic: arabic,
          color: c.textSecondary,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark ? c.surfaceHigh : c.textPrimary,
        contentTextStyle: AppTypography.bodyMd.resolve(
          arabic: arabic,
          color: isDark ? c.textPrimary : Colors.white,
        ),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          // One transition everywhere: a full slide along the reading
          // direction, with the back swipe from the start edge.
          TargetPlatform.android: SiratiPageTransitionsBuilder(),
          TargetPlatform.iOS: SiratiPageTransitionsBuilder(),
          TargetPlatform.macOS: SiratiPageTransitionsBuilder(),
          TargetPlatform.fuchsia: SiratiPageTransitionsBuilder(),
          TargetPlatform.windows: SiratiPageTransitionsBuilder(),
          TargetPlatform.linux: SiratiPageTransitionsBuilder(),
        },
      ),
    );
  }

  /// App bar fill over [page]: the page colour at rest, frosted glass over it
  /// once content scrolls under the bar (iOS scroll-edge style).
  static WidgetStateColor barColor(SiratiColors c, Color page) =>
      WidgetStateColor.resolveWith(
        (states) => states.contains(WidgetState.scrolledUnder)
            ? Color.alphaBlend(c.glassFill, page)
            : page,
      );

  /// Chip label ink per state: primary ink on the selected teal tint, body
  /// ink on the grey fill, secondary ink when disabled.
  static WidgetStateColor chipLabelColor(SiratiColors c) =>
      WidgetStateColor.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? c.primaryInk
            : states.contains(WidgetState.disabled)
                ? c.textSecondary
                : c.textPrimary,
      );

  /// Grey filled capsule on [fill]: primary ink label, no outline, the
  /// shared press overlay. Disabled keeps the fill with a grey label.
  static ButtonStyle secondaryButtonStyle(SiratiColors c, Color fill) =>
      ButtonStyle(
        backgroundColor: WidgetStatePropertyAll(fill),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? c.textSecondary
              : c.primaryInk,
        ),
        overlayColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.pressed)
              ? c.pressOverlay(fill)
              : null,
        ),
        side: const WidgetStatePropertyAll(BorderSide.none),
        shape: const WidgetStatePropertyAll(StadiumBorder()),
        elevation: const WidgetStatePropertyAll(0),
      );

  /// [base] re-dressed for a grouped page (see [GroupedSurface]): the
  /// scaffold and app bar sit on [SiratiColors.groupedBackground]; fields,
  /// secondary buttons, chips and cards fill with [SiratiColors.groupedCard].
  static ThemeData grouped(ThemeData base) {
    final c = base.extension<SiratiColors>() ?? SiratiColors.light;
    final page = PageSurface.pageColor(c, PageSurfaceKind.grouped);
    final fill = PageSurface.fillColor(c, PageSurfaceKind.grouped);
    final secondary = secondaryButtonStyle(c, fill);
    return base.copyWith(
      colorScheme: base.colorScheme.copyWith(
        surface: fill,
        surfaceContainerLow: fill,
      ),
      canvasColor: fill,
      scaffoldBackgroundColor: page,
      appBarTheme: base.appBarTheme.copyWith(backgroundColor: barColor(c, page)),
      inputDecorationTheme: base.inputDecorationTheme.copyWith(
        fillColor: fill,
        hoverColor: c.pressed(fill),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: (base.outlinedButtonTheme.style ?? const ButtonStyle()).copyWith(
          backgroundColor: secondary.backgroundColor,
          overlayColor: secondary.overlayColor,
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: fill,
        disabledColor: fill,
        color: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return c.primaryLight;
          return fill;
        }),
      ),
      cardTheme: base.cardTheme.copyWith(color: fill),
    );
  }

  /// Global status / navigation bar styling for every route (also on
  /// [AppBarTheme.systemOverlayStyle]). Transparent bars support edge-to-edge;
  /// icon brightness follows theme.
  /// Pre-theme overlay used at process start, before [SiratiApp] mounts.
  static SystemUiOverlayStyle bootstrapSystemUiOverlayStyle() =>
      systemUiOverlayStyle(
        WidgetsBinding.instance.platformDispatcher.platformBrightness ==
                Brightness.dark
            ? SiratiColors.dark
            : SiratiColors.light,
        WidgetsBinding.instance.platformDispatcher.platformBrightness,
      );

  static SystemUiOverlayStyle systemUiOverlayStyle(
    SiratiColors c,
    Brightness brightness,
  ) {
    final lightIcons = brightness == Brightness.dark;
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: lightIcons ? Brightness.light : Brightness.dark,
      statusBarBrightness: lightIcons ? Brightness.dark : Brightness.light,
      // Transparent for SystemUiMode.edgeToEdge; content uses SafeArea.
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarIconBrightness:
          lightIcons ? Brightness.light : Brightness.dark,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarContrastEnforced: false,
      systemStatusBarContrastEnforced: false,
    );
  }
}

// ── Reusable Widget Helpers ──────────────────────────────────────────────────

class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;
  final Color? color;

  const AppCard({
    super.key,
    required this.child,
    this.padding,
    this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    // Borderless, unshadowed fill of the page it sits on (iOS 26): grey on
    // a plain page, white on a grouped one. Pressing darkens the fill.
    final c = context.sirati;
    final fill = color ?? PageSurface.fillOf(context);
    return Material(
      color: fill,
      borderRadius: AppRadius.cardAll,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.cardAll,
        highlightColor: c.pressOverlay(fill),
        splashFactory: NoSplash.splashFactory,
        child: Padding(
          padding: padding ?? const EdgeInsets.all(AppSpacing.md),
          child: child,
        ),
      ),
    );
  }
}

class SiratiMark extends StatelessWidget {
  final double size;
  final bool elevated;

  /// False only for app icons, which the OS rounds to its own shape.
  final bool rounded;

  const SiratiMark({
    super.key,
    this.size = 56,
    this.elevated = false,
    this.rounded = true,
  });

  /// Corner radius as a share of the side.
  static const cornerRatio = 0.22;

  /// The logo's fill, shared with generated icon backgrounds.
  static const gradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF12384F), Color(0xFF0E8F86)],
  );

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: gradient,
        // The agreed brand logo is a rounded square (Salem review,
        // 2026-10-24), replacing the circle of SIRATI-99.
        borderRadius:
            rounded ? BorderRadius.circular(size * cornerRatio) : null,
        boxShadow: elevated
            ? const [
                BoxShadow(
                  color: Color(0x3312384F),
                  blurRadius: 18,
                  offset: Offset(0, 8),
                ),
              ]
            : null,
      ),
      child: CustomPaint(painter: _SiratiMarkPainter()),
    );
  }
}

/// The logo's white check alone, laid out as on [SiratiMark] of the same
/// [size]. For Android adaptive-icon foregrounds over the logo's gradient.
class SiratiCheck extends StatelessWidget {
  const SiratiCheck({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _SiratiMarkPainter()),
      );
}

class _SiratiMarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * .11
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final mark = Path()
      ..moveTo(size.width * .22, size.height * .56)
      ..cubicTo(
        size.width * .26,
        size.height * .66,
        size.width * .34,
        size.height * .75,
        size.width * .41,
        size.height * .75,
      )
      ..cubicTo(
        size.width * .47,
        size.height * .75,
        size.width * .51,
        size.height * .67,
        size.width * .56,
        size.height * .59,
      )
      ..cubicTo(
        size.width * .63,
        size.height * .47,
        size.width * .69,
        size.height * .36,
        size.width * .75,
        size.height * .27,
      );

    canvas.drawPath(mark, stroke);
    canvas.drawCircle(
      Offset(size.width * .79, size.height * .23),
      size.width * .07,
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;

  const SectionTitle(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: AppTypography.of(context, AppTypography.titleSm),
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

class StatusChip extends StatelessWidget {
  final String label;
  final Color bg;
  final Color fg;

  const StatusChip({
    super.key,
    required this.label,
    required this.bg,
    required this.fg,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: AppTypography.of(context, AppTypography.labelMd, color: fg),
      ),
    );
  }
}
