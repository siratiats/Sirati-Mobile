import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/lively_icon.dart';
import 'package:sirati/shared/widgets/motion.dart';

/// Sirati Apple Matte Ceramic 3D icon catalog.
///
/// Full-color ceramic icons float framelessly on hero/service cards (`>= 40px`),
/// while monochrome pearl-ceramic `emblem*` assets are tinted dynamically via
/// `Image.asset(color: ..., colorBlendMode: BlendMode.modulate)` across all 7
/// Vault folder colors in both Light and Hybrid Dark modes.
enum SiratiIcon3d {
  // Full-color feature & destination icons
  vaultCabinet('vault_cabinet'),
  createCv('create_cv'),
  atsScanner('ats_scanner'),
  jobMatch('job_match'),
  myCvsFolder('my_cvs_folder'),
  proRosette('pro_rosette'),
  jobsBriefcase('jobs_briefcase'),
  educationCap('education_cap'),

  // Neutral pearl-ceramic emblems (tintable via BlendMode.modulate)
  emblemFolder('emblem_folder'),
  emblemCertificate('emblem_certificate'),
  emblemGraduation('emblem_graduation'),
  emblemBriefcase('emblem_briefcase'),
  emblemIdCard('emblem_id_card'),
  emblemTrophy('emblem_trophy'),
  emblemDocument('emblem_document'),
  emblemStar('emblem_star'),
  emblemLayers('emblem_layers');

  const SiratiIcon3d(this.fileStem);

  final String fileStem;

  String get assetPath => 'assets/icons_3d/$fileStem.webp';

  static SiratiIcon3d forVaultIconKey(String key) => switch (key) {
        'certificate' => emblemCertificate,
        'graduation' => emblemGraduation,
        'briefcase' => emblemBriefcase,
        'id_card' => emblemIdCard,
        'trophy' => emblemTrophy,
        'document' => emblemDocument,
        'star' => emblemStar,
        'layers' => emblemLayers,
        _ => emblemFolder,
      };
}

/// Frameless, living 3D ceramic icon wrapped in its own [RepaintBoundary] with:
/// - **Finite floating levitation** on mount (with optional stagger [delay] and
///   replay on [motionTrigger] change): gentle vertical bob + subtle 3D rock +
///   dynamic floor contact shadow (zero infinite loops, 100% `pumpAndSettle`-safe).
/// - **Zero `saveLayer` tinting** via `Image.asset(color:, colorBlendMode:)`.
/// - **Tactile press physics** via [IconPressScope].
/// - **Reduced-motion respectful** (`MotionSettings.reduce(context)`).
class Icon3d extends StatefulWidget {
  const Icon3d(
    this.icon, {
    super.key,
    this.size = 52,
    this.tintColor,
    this.ambientGlow,
    this.fallback,
    this.animate = true,
    this.showShadow = true,
    this.delay = Duration.zero,
    this.motionTrigger,
  });

  final SiratiIcon3d icon;
  final double size;
  final Color? tintColor;

  /// Optional soft radial aura behind the floating 3D object (no square box).
  final Color? ambientGlow;
  final IconData? fallback;
  final bool animate;
  final bool showShadow;

  /// Optional stagger delay before the mount levitation wave begins (e.g.
  /// `Duration(milliseconds: index * 60)` in grids so icons cascade organically).
  final Duration delay;

  /// Changing this value replays a joyful spring float cycle (e.g. when
  /// switching folder icon or color in the picker).
  final Object? motionTrigger;

  @override
  State<Icon3d> createState() => _Icon3dState();
}

class _Icon3dState extends State<Icon3d> with TickerProviderStateMixin {
  late final AnimationController _floatCtrl;
  late final AnimationController _pressCtrl;
  ValueListenable<bool>? _pressListenable;
  Timer? _delayTimer;
  bool _mountPlayed = false;

  @override
  void initState() {
    super.initState();
    _floatCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1900),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          _floatCtrl.value = 0;
        }
      });

    _pressCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextPress = IconPressScope.maybeOf(context);
    if (nextPress != _pressListenable) {
      _pressListenable?.removeListener(_onPressChanged);
      _pressListenable = nextPress;
      _pressListenable?.addListener(_onPressChanged);
    }
    if (!_mountPlayed && widget.animate && !MotionSettings.reduce(context)) {
      _mountPlayed = true;
      _scheduleFloat(widget.delay);
    }
  }

  @override
  void didUpdateWidget(covariant Icon3d oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.motionTrigger != oldWidget.motionTrigger &&
        widget.animate &&
        !MotionSettings.reduce(context)) {
      _scheduleFloat(Duration.zero);
    }
  }

  void _scheduleFloat(Duration delay) {
    _delayTimer?.cancel();
    if (delay == Duration.zero) {
      _floatCtrl.forward(from: 0);
    } else {
      _delayTimer = Timer(delay, () {
        if (mounted) _floatCtrl.forward(from: 0);
      });
    }
  }

  void _onPressChanged() {
    if (!mounted || MotionSettings.reduce(context)) return;
    final pressed = _pressListenable?.value ?? false;
    if (pressed) {
      _pressCtrl.animateTo(1, curve: Curves.easeOutCubic);
    } else {
      _pressCtrl.animateBack(0, curve: Curves.elasticOut);
    }
  }

  @override
  void dispose() {
    _delayTimer?.cancel();
    _pressListenable?.removeListener(_onPressChanged);
    _floatCtrl.dispose();
    _pressCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final isDark = c.surface.computeLuminance() < 0.5;
    final reduce = MotionSettings.reduce(context);

    // Clamp light-mode lift to 0.18 so warm hues (amber/rose) keep rich
    // ceramic chroma while preserving sculpted 3D bevel highlights.
    final effectiveTint = widget.tintColor == null
        ? null
        : isDark
            ? Color.lerp(widget.tintColor!, c.onPrimary, 0.14)!
            : Color.lerp(widget.tintColor!, c.onPrimary, 0.18)!;

    final image = Image.asset(
      widget.icon.assetPath,
      width: widget.size,
      height: widget.size,
      fit: BoxFit.contain,
      color: effectiveTint,
      colorBlendMode: effectiveTint != null ? BlendMode.modulate : null,
      filterQuality: FilterQuality.high,
      isAntiAlias: true,
      excludeFromSemantics: true,
      errorBuilder: (context, _, __) => Icon(
        widget.fallback ?? Icons.widgets_outlined,
        size: widget.size * 0.65,
        color: widget.tintColor ?? IconTheme.of(context).color,
      ),
    );

    final glowColor = widget.ambientGlow ?? widget.tintColor;

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: Listenable.merge([_floatCtrl, _pressCtrl]),
        builder: (context, child) {
          final t = reduce ? 0.0 : _floatCtrl.value;
          final p = reduce ? 0.0 : _pressCtrl.value;

          // Smooth single-wave levitation (0 -> peak -> 0) + subtle 3D rock
          final wave = math.sin(t * math.pi);
          final liftY = -wave * (widget.size * 0.065) + p * 2.5;
          final tiltZ = math.sin(t * math.pi * 2) * 0.032 - p * 0.045;
          final scale = 1.0 + wave * 0.035 - p * 0.10;

          // Dynamic floor contact shadow responds to levitation height
          final shadowScale = (1.0 - wave * 0.16 + p * 0.08).clamp(0.75, 1.15);
          final shadowInk = isDark ? c.background : c.textPrimary;
          final shadowOpacity =
              ((isDark ? 0.55 : 0.14) * (1.0 - wave * 0.30)).clamp(0.05, 0.60);

          return SizedBox(
            width: widget.size + 6,
            height: widget.size + (widget.showShadow ? 8 : 4),
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                if (glowColor != null || widget.showShadow)
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _Icon3dBackdropPainter(
                        glowColor: glowColor?.withValues(
                          alpha: isDark ? 0.22 : 0.14,
                        ),
                        shadowColor: widget.showShadow
                            ? shadowInk.withValues(alpha: shadowOpacity)
                            : null,
                        shadowScale: shadowScale,
                        iconSize: widget.size,
                      ),
                    ),
                  ),
                Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..translateByDouble(0.0, liftY, 0.0, 1.0)
                    ..rotateZ(tiltZ)
                    ..scaleByDouble(scale, scale, 1.0, 1.0),
                  child: child,
                ),
              ],
            ),
          );
        },
        child: image,
      ),
    );
  }
}

class _Icon3dBackdropPainter extends CustomPainter {
  const _Icon3dBackdropPainter({
    required this.glowColor,
    required this.shadowColor,
    required this.shadowScale,
    required this.iconSize,
  });

  final Color? glowColor;
  final Color? shadowColor;
  final double shadowScale;
  final double iconSize;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    if (glowColor != null) {
      final glowPaint = Paint()
        ..color = glowColor!
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, iconSize * 0.28);
      canvas.drawCircle(center, iconSize * 0.34, glowPaint);
    }
    if (shadowColor != null) {
      final shadowW = iconSize * 0.56 * shadowScale;
      final shadowH = math.max(4.0, iconSize * 0.10);
      final rect = Rect.fromCenter(
        center: Offset(center.dx, size.height - shadowH * 0.65),
        width: shadowW,
        height: shadowH,
      );
      final shadowPaint = Paint()
        ..color = shadowColor!
        ..maskFilter = MaskFilter.blur(
          BlurStyle.normal,
          math.max(3.5, iconSize * 0.08),
        );
      canvas.drawOval(rect, shadowPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _Icon3dBackdropPainter old) =>
      old.glowColor != glowColor ||
      old.shadowColor != shadowColor ||
      old.shadowScale != shadowScale ||
      old.iconSize != iconSize;
}
