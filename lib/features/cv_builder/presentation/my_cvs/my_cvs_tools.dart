import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/components/app_icon_badge.dart';
import 'package:sirati/shared/widgets/components/glass_surface.dart';
import 'package:sirati/shared/widgets/empty_state.dart';
import 'package:sirati/shared/widgets/icons/icon_3d.dart';
import 'package:sirati/shared/widgets/lively_icon.dart';
import 'package:sirati/shared/widgets/motion.dart';
import 'package:sirati/shared/widgets/rolling_number.dart';

/// Top of My CVs (iOS 26 large title, the Home pattern): the title in the
/// large title style on the plain page, the one-line hint under it and the
/// notifications bell on the end side. It scrolls with the list; once its
/// top row leaves, [MyCvsSlimHeader] shows the same title in the bar.
class MyCvsHeader extends StatelessWidget {
  const MyCvsHeader({
    super.key,
    required this.title,
    required this.unreadCount,
    required this.onNotifications,
  });

  static const bellKey = ValueKey('my-cvs-header-bell');

  /// Space above the title row (and the bell), below the status bar.
  static const topPadding = AppSpacing.md;

  final String title;
  final int unreadCount;
  final VoidCallback onNotifications;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final l10n = AppLocalizations.of(context);
    final gutter = AppSpacing.pageGutter(MediaQuery.sizeOf(context).width);

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(gutter, topPadding, gutter, 0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.of(
                        context,
                        AppTypography.largeTitle,
                        color: c.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    l10n.myCvsHeaderSubtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.of(
                      context,
                      AppTypography.bodyMd,
                      color: c.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            _HeaderBell(
              unreadCount: unreadCount,
              onTap: onNotifications,
            ),
          ],
        ),
      ),
    );
  }
}

/// The bar at the top of My CVs once the large title's top row has scrolled
/// out: the same title as a small centred title, and the bell. Its fill is
/// the app bar's scrolled-under fill (glass tint over the page), opaque so
/// the title keeps its contrast whatever scrolls under it.
class MyCvsSlimHeader extends StatelessWidget {
  const MyCvsSlimHeader({
    super.key,
    required this.title,
    required this.unreadCount,
    required this.onNotifications,
  });

  static const bellKey = ValueKey('my-cvs-slim-header-bell');

  /// Height below the status bar.
  static const barHeight = 56.0;

  /// The large title's top row (title and bell) starts to leave the screen
  /// once the list has scrolled past its top padding; the bar takes over
  /// from there.
  static const showAfter = MyCvsHeader.topPadding;

  final String title;
  final int unreadCount;
  final VoidCallback onNotifications;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final gutter = AppSpacing.pageGutter(MediaQuery.sizeOf(context).width);
    return RepaintBoundary(
      child: GlassSurface(
        elevated: false,
        showBorder: false,
        borderRadius: BorderRadius.zero,
        child: SafeArea(
          bottom: false,
          child: SizedBox(
            height: barHeight,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: gutter),
              child: Row(
                children: [
                  // Balances the bell, so the title sits in the middle.
                  const SizedBox(width: AppTouchTarget.min),
                  Expanded(
                    child: Padding(
                      padding:
                          const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                      child: Semantics(
                        header: true,
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: AppTypography.of(
                            context,
                            AppTypography.headline,
                            color: c.textPrimary,
                          ),
                        ),
                      ),
                    ),
                  ),
                  _HeaderBell(
                    bellKey: bellKey,
                    unreadCount: unreadCount,
                    onTap: onNotifications,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HeaderBell extends StatelessWidget {
  const _HeaderBell({
    required this.unreadCount,
    required this.onTap,
    this.bellKey = MyCvsHeader.bellKey,
  });

  final int unreadCount;
  final VoidCallback onTap;
  final Key bellKey;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final l10n = AppLocalizations.of(context);
    final ink = c.textPrimary;
    return PressScale(
      child: Semantics(
        button: true,
        label: unreadCount > 0
            ? l10n.sharedNotificationsUnread(unreadCount)
            : l10n.sharedNotifications,
        excludeSemantics: true,
        child: GlassSurface(
          borderRadius: AppRadius.capsuleAll,
          variant: GlassVariant.floating,
          elevated: true,
          showBorder: true,
          child: Material(
            type: MaterialType.transparency,
            shape: const CircleBorder(),
            child: InkWell(
              key: bellKey,
              customBorder: const CircleBorder(),
              onTap: () {
                if (!MotionSettings.reduce(context)) {
                  unawaited(HapticFeedback.selectionClick());
                }
                onTap();
              },
              child: SizedBox.square(
                dimension: AppTouchTarget.min,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Center(
                      child: LivelyIcon(
                        Icons.notifications_none_rounded,
                        color: ink,
                      ),
                    ),
                    if (unreadCount > 0)
                      PositionedDirectional(
                        top: 6,
                        end: 6,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: c.error,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                                minWidth: 16, minHeight: 16),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 4, vertical: 1),
                              // Gated pair: onError on error.
                              child: RollingNumber(
                                value: unreadCount,
                                cap: 9,
                                textAlign: TextAlign.center,
                                style: AppTypography.of(
                                  context,
                                  AppTypography.labelSm,
                                  color: c.onError,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Tools" card: create (the hero tile), scan and target a job.
class MyCvsToolsCard extends StatelessWidget {
  const MyCvsToolsCard({
    super.key,
    required this.onCreate,
    required this.onScan,
    required this.onTarget,
  });

  static const createKey = ValueKey('my-cvs-tool-create');
  static const scanKey = ValueKey('my-cvs-tool-scan');
  static const targetKey = ValueKey('my-cvs-tool-target');

  final VoidCallback onCreate;
  final VoidCallback onScan;
  final VoidCallback onTarget;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);

    Widget pair(Widget a, Widget b) => IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: a),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: b),
            ],
          ),
        );

    // iOS 26: a section title on the page and borderless grey tiles, like
    // the support-tools grid; no card around them.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l.myCvsToolsTitle,
          style: AppTypography.of(context, AppTypography.titleMd),
        ),
        const SizedBox(height: AppSpacing.md),
        _ToolTile(
          key: createKey,
          icon: Icons.note_add_outlined,
          icon3d: SiratiIcon3d.createCv,
          tone: AppIconBadgeTone.teal,
          title: l.myCvsToolCreateTitle,
          body: l.myCvsToolCreateBody,
          wide: true,
          onTap: onCreate,
        ),
        const SizedBox(height: AppSpacing.sm),
        pair(
          _ToolTile(
            key: scanKey,
            icon: Icons.document_scanner_outlined,
            icon3d: SiratiIcon3d.atsScanner,
            tone: AppIconBadgeTone.purple,
            title: l.myCvsToolScanTitle,
            body: l.myCvsToolScanBody,
            onTap: onScan,
          ),
          _ToolTile(
            key: targetKey,
            icon: Icons.track_changes_rounded,
            icon3d: SiratiIcon3d.jobMatch,
            tone: AppIconBadgeTone.orange,
            title: l.myCvsToolTargetTitle,
            body: l.myCvsToolTargetBody,
            onTap: onTarget,
          ),
        ),
      ],
    );
  }
}

class _ToolTile extends StatelessWidget {
  const _ToolTile({
    super.key,
    required this.icon,
    this.icon3d,
    required this.tone,
    required this.title,
    required this.body,
    required this.onTap,
    this.wide = false,
  });

  final IconData icon;
  final SiratiIcon3d? icon3d;
  final AppIconBadgeTone tone;
  final String title;
  final String body;
  final VoidCallback onTap;

  /// Full-width horizontal hero layout.
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final ink = c.textPrimary;
    final muted = c.textSecondary;
    const radius = BorderRadius.all(Radius.circular(AppRadius.card));
    final fill = c.cardFill;

    final iconBox = AppIconBadge(
      icon: icon,
      tone: tone,
      size: icon3d != null ? 62 : 48,
      radius: 16,
      softFill: icon3d != null,
      glyph: icon3d != null
          ? Icon3d(
              icon3d!,
              size: 54,
              ambientGlow: c.primary,
              fallback: icon,
            )
          : null,
    );
    final titleText = Text(
      title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: AppTypography.of(
        context,
        AppTypography.titleSm,
        color: ink,
      ),
    );
    final bodyText = Text(
      body,
      maxLines: 3,
      overflow: TextOverflow.ellipsis,
      style: AppTypography.of(
        context,
        AppTypography.bodySm,
        color: muted,
      ),
    );

    return PressScale(
      child: Semantics(
        button: true,
        child: Material(
          color: fill,
          shape: const RoundedRectangleBorder(borderRadius: radius),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              if (!MotionSettings.reduce(context)) {
                unawaited(HapticFeedback.selectionClick());
              }
              onTap();
            },
            highlightColor: c.pressOverlay(fill),
            splashFactory: NoSplash.splashFactory,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md - 2),
              child: wide
                  ? Row(
                      children: [
                        iconBox,
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              titleText,
                              const SizedBox(height: 2),
                              bodyText,
                            ],
                          ),
                        ),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        iconBox,
                        const SizedBox(height: AppSpacing.md),
                        titleText,
                        const SizedBox(height: 4),
                        bodyText,
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Prominent "Document Vault" entry card on the shortened My CVs tab.
class MyCvsVaultCard extends StatelessWidget {
  const MyCvsVaultCard({
    super.key,
    required this.onTap,
    this.cvCount = 0,
  });

  static const cardKey = ValueKey('my-cvs-vault-entry');

  final VoidCallback onTap;
  final int cvCount;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final english = Localizations.localeOf(context).languageCode == 'en';
    const radius = BorderRadius.all(Radius.circular(AppRadius.card));

    return PressScale(
      child: Semantics(
        button: true,
        child: Material(
          key: cardKey,
          color: c.cardFill,
          shape: const RoundedRectangleBorder(borderRadius: radius),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              if (!MotionSettings.reduce(context)) {
                unawaited(HapticFeedback.selectionClick());
              }
              onTap();
            },
            highlightColor: c.pressOverlay(c.cardFill),
            splashFactory: NoSplash.splashFactory,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: [
                  AppIconBadge(
                    icon: Icons.inventory_2_outlined,
                    tone: AppIconBadgeTone.teal,
                    size: 64,
                    radius: 17,
                    softFill: true,
                    glyph: Icon3d(
                      SiratiIcon3d.vaultCabinet,
                      size: 56,
                      ambientGlow: c.primary,
                      fallback: Icons.inventory_2_outlined,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          english ? 'Document Vault' : 'مخزن الملفات',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.of(
                            context,
                            AppTypography.titleSm,
                            color: c.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          english
                              ? 'Store your CVs, certificates, and career files here.'
                              : 'خزن جميع ملفاتك وسيرك الذاتية المهمة هنا.',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.of(
                            context,
                            AppTypography.bodySm,
                            color: c.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: c.textSecondary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "My CVs" heading above the list, with how many CVs there are.
class MyCvsListHeading extends StatelessWidget {
  const MyCvsListHeading({super.key, required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final l = AppLocalizations.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            l.myCvsListTitle,
            style: AppTypography.of(context, AppTypography.titleLg),
          ),
        ),
        if (count > 0)
          Text(
            l.cvCount(count),
            style: AppTypography.of(
              context,
              AppTypography.bodySm,
              color: c.textSecondary,
            ),
          ),
      ],
    );
  }
}

/// No saved CVs yet: frosted glass card with a calm living document icon,
/// a create button and an upload button.
class MyCvsEmptyCard extends StatelessWidget {
  const MyCvsEmptyCard({
    super.key,
    required this.onCreate,
    required this.onUpload,
  });

  static const glassKey = ValueKey('my-cvs-empty-glass');
  static const createKey = ValueKey('my-cvs-empty-create');
  static const uploadKey = ValueKey('my-cvs-empty-upload');

  final VoidCallback onCreate;
  final VoidCallback onUpload;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final l = AppLocalizations.of(context);
    final reduce = MotionSettings.reduce(context);

    void triggerHaptic() {
      if (!reduce) {
        unawaited(HapticFeedback.selectionClick());
      }
    }

    return GlassSurface(
      key: glassKey,
      borderRadius: AppRadius.cardAll,
      elevated: false,
      showBorder: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.xl,
        ),
        child: Semantics(
          container: true,
          label: l.cvListEmptyTitle,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: AppStateIcon.size,
                      height: AppStateIcon.size,
                      decoration: BoxDecoration(
                        color: c.primary,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Center(
                        child: LivelyIcon(
                          Icons.description_outlined,
                          size: 34,
                          color: c.onPrimary,
                          life: IconLife.float,
                          plays: 2,
                        ),
                      ),
                    ),
                    PositionedDirectional(
                      top: -4,
                      end: -4,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: c.primaryLight,
                          shape: BoxShape.circle,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: Icon(
                            Icons.auto_awesome_rounded,
                            size: 16,
                            color: c.primaryInk,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md + 2),
              ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppEmptyState.textMaxWidth,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l.cvListEmptyTitle,
                      // The card's semantic label already announces the title.
                      semanticsLabel: '',
                      textAlign: TextAlign.center,
                      style: AppTypography.of(
                        context,
                        AppTypography.titleLg,
                        color: c.textPrimary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      l.myCvsEmptyBody,
                      textAlign: TextAlign.center,
                      style: AppTypography.of(
                        context,
                        AppTypography.bodyMd,
                        color: c.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              SizedBox(
                width: double.infinity,
                child: PressScale(
                  child: FilledButton.icon(
                    key: createKey,
                    onPressed: () {
                      triggerHaptic();
                      onCreate();
                    },
                    icon: const LivelyIcon(Icons.add_rounded, size: 18),
                    label: Text(l.myCvsEmptyCreate),
                    style: FilledButton.styleFrom(
                      backgroundColor: c.primary,
                      foregroundColor: c.onPrimary,
                      minimumSize: const Size(0, AppTouchTarget.min),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 22,
                        vertical: 12,
                      ),
                      shape: const StadiumBorder(),
                      textStyle:
                          AppTypography.of(context, AppTypography.labelLg),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              PressScale(
                child: TextButton.icon(
                  key: uploadKey,
                  onPressed: () {
                    triggerHaptic();
                    onUpload();
                  },
                  icon: const LivelyIcon(Icons.document_scanner_outlined, size: 18),
                  label: Text(l.myCvsEmptyUpload),
                  style: TextButton.styleFrom(
                    foregroundColor: c.primaryInk,
                    minimumSize: const Size(0, AppTouchTarget.min),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    shape: const StadiumBorder(),
                    textStyle: AppTypography.of(context, AppTypography.labelLg),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
