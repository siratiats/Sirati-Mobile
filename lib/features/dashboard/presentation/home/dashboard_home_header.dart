import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/dashboard/presentation/home/home_glass_header.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/auth_session.dart';
import 'package:sirati/shared/premium/premium_ui.dart';
import 'package:sirati/shared/services/session_cache.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/components/glass_surface.dart';
import 'package:sirati/shared/widgets/components/premium_gold_rosette.dart';
import 'package:sirati/shared/widgets/lively_icon.dart';
import 'package:sirati/shared/widgets/motion.dart';
import 'package:sirati/shared/widgets/profile_photo.dart';
import 'package:sirati/shared/widgets/rolling_number.dart';

/// The pinned bar at the top of Home: a floating pill on the end side with
/// the profile and the notifications bell, a clickable Free/Premium plan
/// badge beside it, and a small title (the greeting) that fades in once the
/// large title (HomeLargeTitle) has scrolled under the bar.
class DashboardHomeHeader extends StatelessWidget {
  const DashboardHomeHeader({
    super.key,
    required this.name,
    required this.unreadCount,
    required this.onNotifications,
    required this.onAvatarTap,
    this.onPlanTap,
  });

  /// The profile button in the pill (one 48dp target).
  static const avatarKey = ValueKey('home-header-avatar');
  static const bellKey = ValueKey('home-header-bell');
  static const pillKey = ValueKey('home-header-pill');
  static const planKey = ValueKey('home-header-plan');

  /// The small title's fade, for tests.
  static const compactTitleKey = ValueKey('home-header-compact-title');

  static const _pillPadding = 4.0;

  final String name;
  final int unreadCount;
  final VoidCallback onNotifications;
  final VoidCallback onAvatarTap;
  final VoidCallback? onPlanTap;

  @override
  Widget build(BuildContext context) {
    final gutter = AppSpacing.pageGutter(MediaQuery.sizeOf(context).width);

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(gutter, AppSpacing.sm, gutter, 0),
        child: Row(
          children: [
            Expanded(
              child: RepaintBoundary(
                child: _CompactHeaderTitle(name: name),
              ),
            ),
            Flexible(
              flex: 0,
              child: _Pill(
                name: name,
                unreadCount: unreadCount,
                onNotifications: onNotifications,
                onAvatarTap: onAvatarTap,
                onPlanTap: onPlanTap ?? () => unawaited(openPremium(context)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Inline subscription segment integrated inside the single floating Liquid
/// Glass header capsule (Idea B — Apple Control Bar style), separated from
/// the profile & notifications buttons by a 1px hairline divider.
class _InlinePlanSegment extends StatelessWidget {
  const _InlinePlanSegment({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final english = AppLocale.isEnglish(context);
    final c = context.sirati;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final iconOnly = screenWidth < 340 && textScale >= 1.8;

    return SubscriptionBuilder(
      builder: (context, status) {
        if (!status.isPremium && !status.isFreeTier) {
          return const SizedBox.shrink();
        }
        final l10n = AppLocalizations.of(context);
        final isPremium = status.isPremium;
        final label = isPremium
            ? (english ? 'Pro' : 'بريميوم')
            : l10n.subscriptionFreePlan;
        final semanticLabel = isPremium
            ? (english
                ? 'Premium plan — manage subscription'
                : 'باقة بريميوم — إدارة الاشتراك')
            : (english
                ? 'Free plan — tap to upgrade to Premium'
                : 'الخطة المجانية — اضغط للترقية إلى بريميوم');
        final accentInk = isPremium ? c.onWarningContainer : c.textSecondary;

        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              button: true,
              label: semanticLabel,
              excludeSemantics: true,
              onTap: onTap,
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  key: DashboardHomeHeader.planKey,
                  onTap: onTap,
                  borderRadius: AppRadius.capsuleAll,
                  splashFactory: NoSplash.splashFactory,
                  highlightColor: accentInk.withValues(alpha: .10),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: AppTouchTarget.min,
                      maxWidth: (screenWidth - 152).clamp(64.0, 156.0),
                    ),
                    child: Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(
                        12,
                        0,
                        10,
                        0,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isPremium)
                            const PremiumGoldRosette(
                              size: 20,
                              showGlow: false,
                              animateSheen: true,
                              sheenDelay: Duration(seconds: 2),
                              sheenRest: Duration(seconds: 7),
                            )
                          else
                            Icon(
                              Icons.verified_rounded,
                              size: 18,
                              color: c.textSecondary,
                            ),
                          if (!iconOnly) ...[
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: accentInk,
                                  fontSize: 12.5,
                                  fontWeight: isPremium
                                      ? FontWeight.w800
                                      : FontWeight.w700,
                                  height: 1.2,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            ExcludeSemantics(
              child: Container(
                width: 1,
                height: 20,
                margin: const EdgeInsetsDirectional.only(end: 2),
                color: c.glassBarHairline,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _CompactHeaderTitle extends StatelessWidget {
  const _CompactHeaderTitle({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final progress = HomeGlassHeader.progressOf(context).clamp(0.0, 1.0);
    final reduce = MotionSettings.reduce(context);
    final opacity = reduce ? (progress >= 0.5 ? 1.0 : 0.0) : progress;
    final dy = reduce ? 0.0 : 4.0 * (1.0 - progress);
    final visible = opacity > 0.5;

    return AnimatedOpacity(
      key: DashboardHomeHeader.compactTitleKey,
      opacity: opacity,
      duration: Duration.zero,
      // Hidden, it is not read: the large title is.
      child: IgnorePointer(
        ignoring: !visible,
        child: ExcludeSemantics(
          excluding: !visible,
          child: Transform.translate(
            offset: Offset(0, dy),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
              ),
              child: Text(
                AppLocale.timedGreeting(name, context),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: AppTypography.of(context, AppTypography.headline),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The unified floating glass capsule: optional Upgrade/Pro segment, profile,
/// and notifications.
class _Pill extends StatelessWidget {
  const _Pill({
    required this.name,
    required this.unreadCount,
    required this.onNotifications,
    required this.onAvatarTap,
    required this.onPlanTap,
  });

  final String name;
  final int unreadCount;
  final VoidCallback onNotifications;
  final VoidCallback onAvatarTap;
  final VoidCallback onPlanTap;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final l10n = AppLocalizations.of(context);

    return GlassSurface(
      key: DashboardHomeHeader.pillKey,
      variant: GlassVariant.floating,
      borderRadius: AppRadius.capsuleAll,
      elevated: true,
      showBorder: true,
      child: Padding(
        padding: const EdgeInsets.all(DashboardHomeHeader._pillPadding),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _InlinePlanSegment(onTap: onPlanTap),
            Semantics(
              button: true,
              label: l10n.homeProfileOpen,
              excludeSemantics: true,
              onTap: onAvatarTap,
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  key: DashboardHomeHeader.avatarKey,
                  customBorder: const CircleBorder(),
                  onTap: onAvatarTap,
                  child: SizedBox.square(
                    dimension: AppTouchTarget.min,
                    child: Center(
                      child: ValueListenableBuilder<AuthUser?>(
                        valueListenable: SessionCache.instance.user,
                        builder: (context, user, _) => ProfilePhoto(
                          url: user?.avatarUrl,
                          name: name,
                          size: 34,
                          premium: user?.subscriptionStatus.isPremium ?? false,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Semantics(
              button: true,
              label: unreadCount > 0
                  ? l10n.dashboardHeaderNotificationsUnread(unreadCount)
                  : l10n.sharedNotifications,
              excludeSemantics: true,
              // The excluded InkWell's action, so screen readers can open it.
              onTap: onNotifications,
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  key: DashboardHomeHeader.bellKey,
                  customBorder: const CircleBorder(),
                  onTap: onNotifications,
                  child: SizedBox.square(
                    dimension: AppTouchTarget.min,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Center(
                          // Rings once when there is something new to read,
                          // never again while it waits.
                          child: UnreadBell(
                            unreadCount: unreadCount,
                            color: c.textPrimary,
                          ),
                        ),
                        if (unreadCount > 0)
                          PositionedDirectional(
                            top: 4,
                            end: 4,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: c.error,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minWidth: 16,
                                  minHeight: 16,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 1,
                                  ),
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
          ],
        ),
      ),
    );
  }
}

/// The notification bell: it rings once (two soft swings) when there is
/// unread news on arrival, and again only when the unread count goes *up*.
/// Reading notifications (the count going down) never rings it, and it does
/// not repeat by itself.
class UnreadBell extends StatefulWidget {
  const UnreadBell({super.key, required this.unreadCount, required this.color});

  final int unreadCount;
  final Color color;

  @override
  State<UnreadBell> createState() => UnreadBellState();
}

@visibleForTesting
class UnreadBellState extends State<UnreadBell> {
  /// How many times new news arrived since this bell appeared.
  int _rises = 0;

  /// The number of rings asked for, for tests.
  @visibleForTesting
  int get rises => _rises;

  @override
  void didUpdateWidget(UnreadBell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.unreadCount > oldWidget.unreadCount) _rises++;
  }

  @override
  Widget build(BuildContext context) => LivelyIcon(
        Icons.notifications_none_rounded,
        color: widget.color,
        life: IconLife.ring,
        plays: widget.unreadCount > 0 ? 1 : 0,
        // Changes only when the count rises, so only a rise rings again.
        trigger: _rises,
      );
}
