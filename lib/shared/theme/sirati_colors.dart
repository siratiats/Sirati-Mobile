import 'package:flutter/material.dart';

/// Brand / semantic color roles for Sirati light and dark themes.
///
/// Registered on [ThemeData] via [ThemeExtension]. Access with [context.sirati].
@immutable
class SiratiColors extends ThemeExtension<SiratiColors> {
  const SiratiColors({
    required this.primary,
    required this.primaryDark,
    required this.primaryLight,
    required this.primaryMid,
    required this.primaryContainer,
    required this.onPrimary,
    required this.primaryInk,
    required this.teal,
    required this.tealLight,
    required this.tealDark,
    required this.amber,
    required this.amberLight,
    required this.amberAccent,
    required this.red,
    required this.redLight,
    required this.tertiary,
    required this.tertiaryLight,
    required this.error,
    required this.errorLight,
    required this.success,
    required this.successLight,
    required this.warning,
    required this.warningLight,
    required this.info,
    required this.infoLight,
    required this.onSuccessContainer,
    required this.onWarningContainer,
    required this.onErrorContainer,
    required this.onInfoContainer,
    required this.surface,
    required this.background,
    required this.surfaceLow,
    required this.surfaceContainer,
    required this.surfaceHigh,
    required this.border,
    required this.borderStrong,
    required this.outline,
    required this.textPrimary,
    required this.textSecondary,
    required this.textHint,
    required this.brandSurface,
    required this.brandSurfaceDeep,
    required this.onBrandSurface,
    required this.inkSurface,
    required this.onWhitePill,
    required this.softShadow,
    required this.pageBackground,
    required this.groupedBackground,
    required this.cardFill,
    required this.groupedCard,
    required this.separator,
  });

  final Color primary;
  final Color primaryDark;
  final Color primaryLight;
  final Color primaryMid;
  final Color primaryContainer;
  final Color onPrimary;

  /// Brand ink for FOREGROUND use (labels, icons, indicators) on neutral
  /// surfaces. [primary] is a FILL color: at 2.79:1 on the light background
  /// it cannot legally carry text (SIRATI-90).
  final Color primaryInk;
  final Color teal;
  final Color tealLight;
  final Color tealDark;
  final Color amber;
  final Color amberLight;
  final Color amberAccent;
  final Color red;
  final Color redLight;
  final Color tertiary;
  final Color tertiaryLight;
  final Color error;
  final Color errorLight;
  final Color success;
  final Color successLight;
  final Color warning;
  final Color warningLight;
  final Color info;
  final Color infoLight;

  /// Ink for text/icons sitting ON the matching status tint.
  final Color onSuccessContainer;
  final Color onWarningContainer;
  final Color onErrorContainer;
  final Color onInfoContainer;
  final Color surface;
  final Color background;
  final Color surfaceLow;
  final Color surfaceContainer;
  final Color surfaceHigh;
  final Color border;
  final Color borderStrong;

  /// Visible control boundaries, distinct from decorative dividers.
  final Color outline;
  final Color textPrimary;
  final Color textSecondary;
  final Color textHint;

  /// Dark brand fill for hero cards that carry white text. Unlike [primary]
  /// (a mid-tone fill), it holds AA for [onBrandSurface] in both themes,
  /// across the whole [brandSurface] -> [brandSurfaceDeep] gradient.
  final Color brandSurface;
  final Color brandSurfaceDeep;
  final Color onBrandSurface;

  /// Deep navy fill for the second hero card (the ATS check on Home). Holds
  /// AA for [onBrandSurface] in both themes.
  final Color inkSurface;

  /// Dark ink for text and icons on white pills in either theme.
  final Color onWhitePill;
  final List<BoxShadow> softShadow;

  // ── iOS 26 surfaces (restyle ticket 01) ──
  // Two page patterns: a plain page ([pageBackground]) whose cards are filled
  // with [cardFill], and a grouped page ([groupedBackground]) whose inset
  // lists sit on [groupedCard]. Every text ink holds AA on all four, and on
  // their pressed fills (checked in AppContrast.pairs).

  /// Plain page background (light: white).
  final Color pageBackground;

  /// Grouped page background for detail pages, settings and sheets.
  final Color groupedBackground;

  /// Unshadowed card fill on [pageBackground].
  final Color cardFill;

  /// Inset-grouped list card on [groupedBackground].
  final Color groupedCard;

  /// Hairline row separator. Decorative: not a control boundary, so it has
  /// no contrast floor (use [outline] for boundaries).
  final Color separator;

  /// Share of the press overlay laid on a fill: black in light, white in dark.
  ///
  /// The design asks for ~14% black; that drops [textHint] and [primaryInk]
  /// under 4.5:1 on [cardFill]. 10% / 6% are the largest overlays that keep
  /// every ink at AA, so contrast wins over the sampled value.
  static const pressedOverlayLight = .10;
  static const pressedOverlayDark = .06;

  /// The translucent press overlay for [fill]: the ink-well highlight that
  /// turns [fill] into [pressed] when painted over it.
  Color pressOverlay(Color fill) => fill.computeLuminance() > .5
      ? const Color(0xFF000000).withValues(alpha: pressedOverlayLight)
      : const Color(0xFFFFFFFF).withValues(alpha: pressedOverlayDark);

  /// [fill] as it looks while pressed.
  Color pressed(Color fill) => Color.alphaBlend(pressOverlay(fill), fill);

  /// [cardFill] while pressed.
  Color get cardFillPressed => pressed(cardFill);

  /// Semantic aliases (SIRATI-17). Prefer these names in new widgets.
  Color get onSurface => textPrimary;
  Color get onSurfaceVariant => textSecondary;
  Color get onSurfaceMuted => textHint;
  Color get outlineVariant => borderStrong;

  /// How opaque glass surfaces are. Chosen so [textPrimary] and [primaryInk]
  /// labels keep AA on glass whatever sits behind it, from pure black to pure
  /// white, in both themes (checked in app_metrics_test).
  static const glassOpacity = .88;

  /// Frosted fill for floating bars, sheets and pinned headers.
  Color get glassFill => surface.withValues(alpha: glassOpacity);

  /// Thin light edge that makes glass read as a raised pane.
  Color get glassEdge => onBrandSurface.withValues(
        alpha: surface.computeLuminance() > .5 ? .7 : .14,
      );

  /// Top specular catchlight of a curved Liquid Glass rim (brightest edge).
  Color get glassSpecularTop => onBrandSurface.withValues(
        alpha: surface.computeLuminance() > .5 ? .92 : .28,
      );

  /// Mid-body refraction along the vertical sides of a Liquid Glass rim.
  Color get glassSpecularMid => onBrandSurface.withValues(
        alpha: surface.computeLuminance() > .5 ? .34 : .09,
      );

  /// Bottom rim refraction: a cool shadow whisper in light mode and a soft
  /// secondary bounce in dark mode so curved glass separates cleanly.
  Color get glassSpecularBottom => surface.computeLuminance() > .5
      ? const Color(0xFF000000).withValues(alpha: .08)
      : onBrandSurface.withValues(alpha: .15);

  /// Directional top-to-bottom stops for the Liquid Glass specular rim.
  List<Color> get glassSpecularRimColors => [
        glassSpecularTop,
        glassSpecularMid,
        glassSpecularBottom,
      ];

  /// Crisp hairline bottom separator for scrolled edge-to-edge glass bars.
  Color get glassBarHairline => surface.computeLuminance() > .5
      ? const Color(0xFF000000).withValues(alpha: .10)
      : onBrandSurface.withValues(alpha: .14);

  /// Soft lift under regular elevated glass.
  List<BoxShadow> get glassShadow => [
        BoxShadow(
          color: const Color(0xFF000000).withValues(
            alpha: surface.computeLuminance() > .5 ? .12 : .4,
          ),
          blurRadius: 24,
          offset: const Offset(0, 8),
        ),
      ];

  /// Deeper ambient + contact lift for floating Liquid Glass capsules and docks.
  List<BoxShadow> get glassFloatingShadow => surface.computeLuminance() > .5
      ? [
          BoxShadow(
            color: const Color(0xFF000000).withValues(alpha: .11),
            blurRadius: 32,
            spreadRadius: -2,
            offset: const Offset(0, 12),
          ),
          BoxShadow(
            color: const Color(0xFF000000).withValues(alpha: .06),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ]
      : [
          BoxShadow(
            color: const Color(0xFF000000).withValues(alpha: .48),
            blurRadius: 32,
            spreadRadius: -2,
            offset: const Offset(0, 12),
          ),
          BoxShadow(
            color: const Color(0xFF000000).withValues(alpha: .28),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ];

  /// Soft pearl pill fill inside brand hero cards: pure white in light mode,
  /// glare-free pearl `#E7F2F0` in dark mode (6.9:1 with [onWhitePill]).
  Color get heroPillFill => surface.computeLuminance() > .5
      ? onBrandSurface
      : const Color(0xFFE7F2F0);

  /// Text/icons sitting on [error] fills. Pick the ink with higher contrast.
  Color get onError {
    const darkInk = Color(0xFF1A0504);
    return error.computeLuminance() > 0.18 ? darkInk : Colors.white;
  }

  /// Text/icons sitting on [amberAccent] fills (e.g. [SiratiAddButton]).
  /// Picks dark ink when [amberAccent] is bright so contrast holds AA in both
  /// light and dark themes.
  Color get onAmberAccent {
    const darkInk = Color(0xFF171D1B);
    return amberAccent.computeLuminance() > 0.18 ? darkInk : Colors.white;
  }

  /// Light palette — mirrors historical [AppColors] constants.
  ///
  /// Consistency invariants (SIRATI-101) — do not diverge these values by
  /// hand. If two roles need different reds/greens, add a new named token.
  ///   red        == error          (was #D8403A vs #C73B36 — visible drift)
  ///   tealLight  == primaryLight   (was #E1F5F2 vs #DDF6F3 — near-dup)
  ///   teal       == primary        (already same, kept as legacy alias)
  ///   tealDark   == primaryDark    (already same, kept as legacy alias)
  ///   warning    == amber          (already same, kept as legacy alias)
  ///   info       == primaryDark    (already same, kept as legacy alias)
  /// Prefer semantic names (error, warning, info) over raw (red, amber, teal)
  /// in new code so a future re-tune can move a single knob.
  static const light = SiratiColors(
    primary: Color(0xFF007F73),
    primaryDark: Color(0xFF006A60),
    primaryLight: Color(0xFFDDF6F3),
    primaryMid: Color(0xFF59DAC9),
    primaryContainer: Color(0xFF007F73),
    onPrimary: Color(0xFFFFFFFF),
    primaryInk: Color(0xFF006A60),
    teal: Color(0xFF007F73),
    tealLight: Color(0xFFDDF6F3), // unified with primaryLight (SIRATI-101)
    tealDark: Color(0xFF006A60),
    amber: Color(0xFFC97F1B),
    amberLight: Color(0xFFFDE9C7),
    amberAccent: Color(0xFFF2A93D),
    red: Color(0xFFC73B36), // unified with error (SIRATI-101)
    redLight: Color(0xFFFFE1DE),
    tertiary: Color(0xFF9A4528),
    tertiaryLight: Color(0xFFFFDBD0),
    error: Color(0xFFC73B36),
    errorLight: Color(0xFFFFE1DE),
    success: Color(0xFF2E7D5B),
    successLight: Color(0xFFD7F0E5),
    warning: Color(0xFFC97F1B),
    warningLight: Color(0xFFFDE9C7),
    info: Color(0xFF006A60),
    infoLight: Color(0xFFDDF6F3),
    onSuccessContainer: Color(0xFF256A4D),
    onWarningContainer: Color(0xFF8A5612),
    onErrorContainer: Color(0xFFA32F2B),
    onInfoContainer: Color(0xFF006A60),
    surface: Color(0xFFFFFFFF),
    // Was the warm cream #FAF7F2. Since the iOS 26 restyle (ticket 10) it is
    // the plain page white, equal to [pageBackground], so every screen that
    // paints `background` follows the new page without its own edit.
    background: Color(0xFFFFFFFF),
    surfaceLow: Color(0xFFF2F1EC),
    surfaceContainer: Color(0xFFEDECE6),
    surfaceHigh: Color(0xFFE7E5DE),
    border: Color(0xFFD3E3DF),
    borderStrong: Color(0xFFBBC9C6),
    outline: Color(0xFF778A84),
    textPrimary: Color(0xFF171D1B),
    textSecondary: Color(0xFF3C4947),
    // Was #64726F (~4.7:1 on background, borderline AA). Darkened to ~6:1
    // for comfortable margin on small hint text.
    textHint: Color(0xFF54615E),
    brandSurface: Color(0xFF006A60),
    brandSurfaceDeep: Color(0xFF004A43),
    onBrandSurface: Color(0xFFFFFFFF),
    inkSurface: Color(0xFF14243A),
    onWhitePill: Color(0xFF006A60),
    softShadow: [
      BoxShadow(color: Color(0x0D000000), blurRadius: 12, offset: Offset(0, 4)),
    ],
    pageBackground: Color(0xFFFFFFFF),
    groupedBackground: Color(0xFFF2F2F7),
    cardFill: Color(0xFFF2F2F7),
    groupedCard: Color(0xFFFFFFFF),
    separator: Color(0xFFE5E5EA),
  );

  /// Dark palette — calm obsidian surfaces, warm-neutral Arabic inks, refined
  /// executive teal & strict WCAG AA contrast across resting and pressed fills.
  static const dark = SiratiColors(
    primary: Color(0xFF007F73),
    primaryDark: Color(0xFF49C5B5),
    primaryLight: Color(0xFF103330),
    primaryMid: Color(0xFF49C5B5),
    primaryContainer: Color(0xFF007F73),
    onPrimary: Color(0xFFFFFFFF),
    primaryInk: Color(0xFF49C5B5),
    teal: Color(0xFF007F73),
    tealLight: Color(0xFF103330),
    tealDark: Color(0xFF49C5B5),
    amber: Color(0xFFE4AE48),
    amberLight: Color(0xFF2E2312),
    amberAccent: Color(0xFFF2A93D),
    red: Color(0xFFF27B74),
    redLight: Color(0xFF2A1A1C),
    tertiary: Color(0xFFE89B82),
    tertiaryLight: Color(0xFF33201A),
    error: Color(0xFFF27B74),
    errorLight: Color(0xFF2A1A1C),
    success: Color(0xFF6FD3A6),
    successLight: Color(0xFF152821),
    warning: Color(0xFFE4AE48),
    warningLight: Color(0xFF2E2312),
    info: Color(0xFF49C5B5),
    infoLight: Color(0xFF103330),
    onSuccessContainer: Color(0xFF6FD3A6),
    onWarningContainer: Color(0xFFE8BA5C),
    onErrorContainer: Color(0xFFFF9A94),
    onInfoContainer: Color(0xFF49C5B5),
    surface: Color(0xFF1C2025),
    background: Color(0xFF0B0D0F),
    surfaceLow: Color(0xFF14171B),
    surfaceContainer: Color(0xFF1F2429),
    surfaceHigh: Color(0xFF272C33),
    border: Color(0xFF262C33),
    borderStrong: Color(0xFF363E47),
    outline: Color(0xFF858E95),
    textPrimary: Color(0xFFEDEEEC),
    textSecondary: Color(0xFFA3A9AB),
    textHint: Color(0xFF929A9F),
    brandSurface: Color(0xFF0F4C46),
    brandSurfaceDeep: Color(0xFF0A322E),
    onBrandSurface: Color(0xFFFFFFFF),
    inkSurface: Color(0xFF172538),
    onWhitePill: Color(0xFF0F5C54),
    softShadow: [
      BoxShadow(color: Color(0x1F000000), blurRadius: 10, offset: Offset(0, 3)),
    ],
    // Calm obsidian page surfaces (#0B0D0F / #0E1113) with distinct tonal
    // card elevation (#16191D / #1A1E22) and zero pure-black halation.
    pageBackground: Color(0xFF0B0D0F),
    groupedBackground: Color(0xFF0E1113),
    cardFill: Color(0xFF16191D),
    groupedCard: Color(0xFF1A1E22),
    separator: Color(0xFF23282F),
  );

  @override
  SiratiColors copyWith({
    Color? primary,
    Color? primaryDark,
    Color? primaryLight,
    Color? primaryMid,
    Color? primaryContainer,
    Color? onPrimary,
    Color? primaryInk,
    Color? teal,
    Color? tealLight,
    Color? tealDark,
    Color? amber,
    Color? amberLight,
    Color? amberAccent,
    Color? red,
    Color? redLight,
    Color? tertiary,
    Color? tertiaryLight,
    Color? error,
    Color? errorLight,
    Color? success,
    Color? successLight,
    Color? warning,
    Color? warningLight,
    Color? info,
    Color? infoLight,
    Color? onSuccessContainer,
    Color? onWarningContainer,
    Color? onErrorContainer,
    Color? onInfoContainer,
    Color? surface,
    Color? background,
    Color? surfaceLow,
    Color? surfaceContainer,
    Color? surfaceHigh,
    Color? border,
    Color? borderStrong,
    Color? outline,
    Color? textPrimary,
    Color? textSecondary,
    Color? textHint,
    Color? brandSurface,
    Color? brandSurfaceDeep,
    Color? onBrandSurface,
    Color? inkSurface,
    Color? onWhitePill,
    List<BoxShadow>? softShadow,
    Color? pageBackground,
    Color? groupedBackground,
    Color? cardFill,
    Color? groupedCard,
    Color? separator,
  }) {
    return SiratiColors(
      primary: primary ?? this.primary,
      primaryDark: primaryDark ?? this.primaryDark,
      primaryLight: primaryLight ?? this.primaryLight,
      primaryMid: primaryMid ?? this.primaryMid,
      primaryContainer: primaryContainer ?? this.primaryContainer,
      onPrimary: onPrimary ?? this.onPrimary,
      primaryInk: primaryInk ?? this.primaryInk,
      teal: teal ?? this.teal,
      tealLight: tealLight ?? this.tealLight,
      tealDark: tealDark ?? this.tealDark,
      amber: amber ?? this.amber,
      amberLight: amberLight ?? this.amberLight,
      amberAccent: amberAccent ?? this.amberAccent,
      red: red ?? this.red,
      redLight: redLight ?? this.redLight,
      tertiary: tertiary ?? this.tertiary,
      tertiaryLight: tertiaryLight ?? this.tertiaryLight,
      error: error ?? this.error,
      errorLight: errorLight ?? this.errorLight,
      success: success ?? this.success,
      successLight: successLight ?? this.successLight,
      warning: warning ?? this.warning,
      warningLight: warningLight ?? this.warningLight,
      info: info ?? this.info,
      infoLight: infoLight ?? this.infoLight,
      onSuccessContainer: onSuccessContainer ?? this.onSuccessContainer,
      onWarningContainer: onWarningContainer ?? this.onWarningContainer,
      onErrorContainer: onErrorContainer ?? this.onErrorContainer,
      onInfoContainer: onInfoContainer ?? this.onInfoContainer,
      surface: surface ?? this.surface,
      background: background ?? this.background,
      surfaceLow: surfaceLow ?? this.surfaceLow,
      surfaceContainer: surfaceContainer ?? this.surfaceContainer,
      surfaceHigh: surfaceHigh ?? this.surfaceHigh,
      border: border ?? this.border,
      borderStrong: borderStrong ?? this.borderStrong,
      outline: outline ?? this.outline,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textHint: textHint ?? this.textHint,
      brandSurface: brandSurface ?? this.brandSurface,
      brandSurfaceDeep: brandSurfaceDeep ?? this.brandSurfaceDeep,
      onBrandSurface: onBrandSurface ?? this.onBrandSurface,
      inkSurface: inkSurface ?? this.inkSurface,
      onWhitePill: onWhitePill ?? this.onWhitePill,
      softShadow: softShadow ?? this.softShadow,
      pageBackground: pageBackground ?? this.pageBackground,
      groupedBackground: groupedBackground ?? this.groupedBackground,
      cardFill: cardFill ?? this.cardFill,
      groupedCard: groupedCard ?? this.groupedCard,
      separator: separator ?? this.separator,
    );
  }

  @override
  SiratiColors lerp(ThemeExtension<SiratiColors>? other, double t) {
    if (other is! SiratiColors) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return SiratiColors(
      primary: l(primary, other.primary),
      primaryDark: l(primaryDark, other.primaryDark),
      primaryLight: l(primaryLight, other.primaryLight),
      primaryMid: l(primaryMid, other.primaryMid),
      primaryContainer: l(primaryContainer, other.primaryContainer),
      onPrimary: l(onPrimary, other.onPrimary),
      primaryInk: l(primaryInk, other.primaryInk),
      teal: l(teal, other.teal),
      tealLight: l(tealLight, other.tealLight),
      tealDark: l(tealDark, other.tealDark),
      amber: l(amber, other.amber),
      amberLight: l(amberLight, other.amberLight),
      amberAccent: l(amberAccent, other.amberAccent),
      red: l(red, other.red),
      redLight: l(redLight, other.redLight),
      tertiary: l(tertiary, other.tertiary),
      tertiaryLight: l(tertiaryLight, other.tertiaryLight),
      error: l(error, other.error),
      errorLight: l(errorLight, other.errorLight),
      success: l(success, other.success),
      successLight: l(successLight, other.successLight),
      warning: l(warning, other.warning),
      warningLight: l(warningLight, other.warningLight),
      info: l(info, other.info),
      infoLight: l(infoLight, other.infoLight),
      onSuccessContainer: l(onSuccessContainer, other.onSuccessContainer),
      onWarningContainer: l(onWarningContainer, other.onWarningContainer),
      onErrorContainer: l(onErrorContainer, other.onErrorContainer),
      onInfoContainer: l(onInfoContainer, other.onInfoContainer),
      surface: l(surface, other.surface),
      background: l(background, other.background),
      surfaceLow: l(surfaceLow, other.surfaceLow),
      surfaceContainer: l(surfaceContainer, other.surfaceContainer),
      surfaceHigh: l(surfaceHigh, other.surfaceHigh),
      border: l(border, other.border),
      borderStrong: l(borderStrong, other.borderStrong),
      outline: l(outline, other.outline),
      textPrimary: l(textPrimary, other.textPrimary),
      textSecondary: l(textSecondary, other.textSecondary),
      textHint: l(textHint, other.textHint),
      brandSurface: l(brandSurface, other.brandSurface),
      brandSurfaceDeep: l(brandSurfaceDeep, other.brandSurfaceDeep),
      onBrandSurface: l(onBrandSurface, other.onBrandSurface),
      inkSurface: l(inkSurface, other.inkSurface),
      onWhitePill: l(onWhitePill, other.onWhitePill),
      softShadow: t < 0.5 ? softShadow : other.softShadow,
      pageBackground: l(pageBackground, other.pageBackground),
      groupedBackground: l(groupedBackground, other.groupedBackground),
      cardFill: l(cardFill, other.cardFill),
      groupedCard: l(groupedCard, other.groupedCard),
      separator: l(separator, other.separator),
    );
  }
}

/// Theme-aware brand colors: `context.sirati.primary`, etc.
extension SiratiColorsX on BuildContext {
  SiratiColors get sirati =>
      Theme.of(this).extension<SiratiColors>() ?? SiratiColors.light;
}
