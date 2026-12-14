import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sirati/core/network/api_config.dart';
import 'package:sirati/core/routing/app_routes.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/core/utils/safe_url.dart';
import 'package:sirati/features/dashboard/application/premium_gate_controller.dart';
import 'package:sirati/features/dashboard/domain/subscription_offer.dart';
import 'package:sirati/features/dashboard/presentation/premium_unlocked_mark.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/premium/premium_feature.dart';
import 'package:sirati/shared/services/auth_api_service_provider.dart';
import 'package:sirati/shared/services/purchases/store_purchases.dart';
import 'package:sirati/shared/services/session_cache.dart';
import 'package:sirati/shared/services/session_user_provider.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/app_list_section.dart';
import 'package:sirati/shared/widgets/components/app_icon_badge.dart';
import 'package:sirati/shared/widgets/components/glass_app_bar.dart';
import 'package:sirati/shared/widgets/components/glass_surface.dart';
import 'package:sirati/shared/widgets/components/premium_gold_rosette.dart';
import 'package:sirati/shared/widgets/icons/icon_3d.dart';
import 'package:sirati/shared/widgets/loading/app_skeleton.dart';
import 'package:sirati/shared/widgets/motion.dart';
import 'package:sirati/shared/widgets/motion/ai_specular_pass.dart';

/// Apple's standard licence agreement, linked as the paywall's Terms of Use on iOS.
const appleStandardEulaUrl =
    'https://www.apple.com/legal/internet-services/itunes/dev/stdeula/';

/// Siratie's Terms of Service, linked as the paywall's Terms of Use off iOS.
const siratieTermsUrl = 'https://siratie.com/terms/';

/// Paywall Terms of Use URL for [platform].
String paywallTermsUrlFor(TargetPlatform platform) =>
    platform == TargetPlatform.iOS ? appleStandardEulaUrl : siratieTermsUrl;

/// Premium gate: benefits, server plans, App Store purchase and restore.
///
/// When this build cannot sell ([StorePurchases.isAvailable] is false) the
/// plans are informational. Access is only ever granted by the server
/// (`/auth/me` → `subscription.is_subscribed`), which learns about App Store
/// purchases from the RevenueCat webhook.
class PremiumGateScreen extends ConsumerStatefulWidget {
  const PremiumGateScreen({
    super.key,
    this.feature = PremiumFeature.general,
    this.confirmDelay = const Duration(seconds: 2),
    this.confirmAttempts = 4,
  });

  /// What the user tapped to get here: it sets the headline and which
  /// benefit is listed first.
  final PremiumFeature feature;

  /// Pause between server checks after a purchase (the webhook is async).
  final Duration confirmDelay;
  final int confirmAttempts;

  static const refreshKey = ValueKey('premium-refresh');
  static const notNowKey = ValueKey('premium-not-now');
  static const privacyKey = ValueKey('premium-privacy');
  static const termsKey = ValueKey('premium-terms');
  static const restoreKey = ValueKey('premium-restore');
  static const buyKey = ValueKey('premium-buy');
  static const storeRetryKey = ValueKey('premium-store-retry');
  static const successKey = ValueKey('premium-success');
  static const retryKey = ValueKey('premium-plans-retry');
  static const continueKey = ValueKey('premium-continue');
  static const checkAgainKey = ValueKey('premium-check-again');
  static const supportKey = ValueKey('premium-support');
  static const noticeKey = ValueKey('premium-notice');
  static const benefitsKey = ValueKey('premium-benefits');
  static const heroKey = ValueKey('premium-hero');
  static const trialNoticeKey = ValueKey('premium-trial-notice');
  static Key planKey(String key) => ValueKey('premium-plan-$key');
  static Key trialBadgeKey(String key) =>
      ValueKey('premium-plan-trial-badge-$key');

  @override
  ConsumerState<PremiumGateScreen> createState() => _PremiumGateScreenState();
}

enum _GateNotice {
  notFound,
  refreshFailed,
  purchaseFailed,
  purchasePending,
  otherAccount,
}

class _PremiumGateScreenState extends ConsumerState<PremiumGateScreen> {
  bool _refreshing = false;
  bool _purchasing = false;
  bool? _activated;
  _GateNotice? _notice;
  String? _selectedPlan;

  /// Set after a completed purchase or restore; true once the server agrees.
  bool? _successConfirmed;

  /// The account a purchase, restore or confirmation runs for. Every result
  /// is applied only while that account is still the one signed in; a
  /// session change resets the flow.
  int? _flowUser;

  bool get _busy => _refreshing || _purchasing;

  /// Re-reads access for the account signed in now. A reply that arrives
  /// after the session changed belongs to another account and is dropped.
  Future<void> _refresh() async {
    if (_busy) return;
    final askedFor = SessionCache.instance.user.value?.id;
    setState(() {
      _refreshing = true;
      _notice = null;
    });
    _GateNotice? notice;
    bool? active;
    var stale = false;
    try {
      final user = await ref.read(authApiServiceProvider).me();
      stale = !_refreshStillCurrent(askedFor, user?.id);
      active = isSubscriptionActive(user?.subscription);
      if (!active) notice = _GateNotice.notFound;
    } catch (_) {
      stale = !_refreshStillCurrent(askedFor, null);
      notice = _GateNotice.refreshFailed;
    }
    if (!mounted) return;
    setState(() {
      _refreshing = false;
      if (stale) return;
      // A failed check proves nothing: keep what was last known.
      if (active != null) _activated = active;
      _notice = notice;
    });
  }

  /// Whether a refresh answer may be shown: the session has not moved to
  /// another account (or signed out) since [askedFor] asked, and the answer
  /// is not for an account other than the one signed in now. A session that
  /// was not known yet when the refresh started does not count as a change.
  bool _refreshStillCurrent(int? askedFor, int? answeredFor) {
    final now = SessionCache.instance.user.value?.id;
    if (askedFor != null && now != askedFor) return false;
    if (answeredFor != null && now != null && now != answeredFor) return false;
    return true;
  }

  /// True while [userId] is still the account signed in on this device.
  bool _stillSignedIn(int userId) =>
      mounted && SessionCache.instance.user.value?.id == userId;

  /// Results of a flow for an account that is no longer current are dropped.
  bool _flowIsCurrent(int userId) =>
      _flowUser == userId && _stillSignedIn(userId);

  /// The signed-in account, confirmed by the server and by the session the
  /// app holds now (a reply for a previous account does not count).
  Future<int?> _confirmedUserId() async {
    final id = (await ref.read(authApiServiceProvider).me())?.id;
    return id != null && _stillSignedIn(id) ? id : null;
  }

  void _resetFlow() {
    setState(() {
      _flowUser = null;
      _successConfirmed = null;
      _purchasing = false;
      _refreshing = false;
      _activated = null;
      _notice = null;
    });
  }

  /// Asks the server to re-read [userId] from RevenueCat (repairs a lost
  /// webhook), then polls until the server reports access for that same
  /// account. Any other account's answer never confirms this flow.
  Future<bool> _serverConfirms(int userId) async {
    if (_flowIsCurrent(userId)) {
      try {
        await ref.read(subscriptionPlansRepositoryProvider).syncWithStore();
      } catch (_) {
        // Polling below still sees a webhook that arrives on its own.
      }
    }
    for (var attempt = 0; attempt < widget.confirmAttempts; attempt++) {
      if (attempt > 0) await Future<void>.delayed(widget.confirmDelay);
      if (!_flowIsCurrent(userId)) return false;
      try {
        final user = await ref.read(authApiServiceProvider).me();
        if (user?.id != userId || !_flowIsCurrent(userId)) return false;
        if (isSubscriptionActive(user?.subscription)) return true;
      } catch (_) {
        // Keep polling; the view says when the account lags.
      }
    }
    return false;
  }

  Future<void> _showSuccess(int userId) async {
    final confirmed = await _serverConfirms(userId);
    if (!mounted || !_flowIsCurrent(userId)) return;
    setState(() {
      _purchasing = false;
      _refreshing = false;
      _successConfirmed = confirmed;
    });
  }

  /// Re-runs the server check from the "payment received" view.
  Future<void> _checkAgain() async {
    final userId = _flowUser;
    if (_busy || userId == null) return;
    setState(() => _refreshing = true);
    await _showSuccess(userId);
  }

  Future<void> _buy(StoreCatalog catalog, String planKey) async {
    if (_busy) return;
    setState(() {
      _purchasing = true;
      _notice = null;
    });
    StorePurchaseOutcome outcome;
    int? userId;
    try {
      // The catalogue may belong to an account that has since signed out:
      // buy only for the account signed in now, and only while it stays so.
      userId = await _confirmedUserId();
      if (userId == null || userId != catalog.userId) {
        ref.invalidate(storeCatalogProvider);
        outcome = const StorePurchaseFailed();
      } else {
        final buyer = userId;
        _flowUser = buyer;
        outcome = await ref.read(storePurchasesProvider).purchase(
              userId: buyer,
              planKey: planKey,
              isCurrent: () => _flowIsCurrent(buyer),
            );
      }
    } catch (_) {
      outcome = const StorePurchaseFailed();
    }
    if (!mounted) return;
    if (userId != null && !_stillSignedIn(userId)) {
      // The session changed meanwhile: drop this account's result.
      _resetFlow();
      return;
    }
    if (outcome is StorePurchaseCompleted && userId != null) {
      return _showSuccess(userId);
    }
    setState(() {
      _purchasing = false;
      _flowUser = null;
      _notice = switch (outcome) {
        StorePurchasePending() => _GateNotice.purchasePending,
        StorePurchaseOtherAccount() => _GateNotice.otherAccount,
        StorePurchaseFailed() => _GateNotice.purchaseFailed,
        _ => null,
      };
    });
  }

  /// Needs only the signed-in account, not the sales catalogue, so a
  /// subscriber can recover access while prices fail to load.
  Future<void> _restore() async {
    if (_busy) return;
    setState(() {
      _refreshing = true;
      _notice = null;
    });
    StoreRestoreOutcome? outcome;
    int? userId;
    try {
      userId = await _confirmedUserId();
      if (userId != null) {
        final owner = userId;
        _flowUser = owner;
        outcome = await ref.read(storePurchasesProvider).restore(
              userId: owner,
              isCurrent: () => _flowIsCurrent(owner),
            );
      }
    } catch (_) {
      outcome = null;
    }
    if (!mounted) return;
    if (userId != null && !_stillSignedIn(userId)) {
      // The session changed meanwhile: drop this account's result.
      _resetFlow();
      return;
    }
    if (outcome == StoreRestoreOutcome.active && userId != null) {
      return _showSuccess(userId);
    }
    setState(() {
      _refreshing = false;
      _flowUser = null;
      _notice = switch (outcome) {
        StoreRestoreOutcome.none => _GateNotice.notFound,
        StoreRestoreOutcome.otherAccount => _GateNotice.otherAccount,
        _ => _GateNotice.refreshFailed,
      };
    });
  }

  void _leave() {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    } else {
      navigator.pushNamedAndRemoveUntil(AppRoutes.home, (route) => false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int?>(sessionUserIdProvider, (previous, next) {
      final flowUser = _flowUser;
      if (flowUser != null) {
        if (next != flowUser) _resetFlow();
      } else if (previous != null &&
          next != previous &&
          (_activated != null || _notice != null)) {
        // A session that only became known (null -> id) is not a change,
        // as in _refreshStillCurrent.
        // A refresh result shown for the previous account is not this one's.
        _resetFlow();
      }
    });
    final l = AppLocalizations.of(context);
    final offer = ref.watch(subscriptionOfferProvider);
    final storeAvailable = ref.watch(storePurchasesProvider).isAvailable;
    final active = _activated ?? (offer.value?.subscribed ?? false);
    const padding = EdgeInsets.fromLTRB(
      AppSpacing.lg,
      AppSpacing.md,
      AppSpacing.lg,
      AppSpacing.xxl,
    );

    final List<Widget> children;
    if (_successConfirmed != null) {
      children = [
        _SuccessView(
          key: PremiumGateScreen.successKey,
          confirmed: _successConfirmed!,
          checking: _refreshing,
          onCheckAgain: _checkAgain,
          onContinue: _leave,
        ),
      ];
    } else if (storeAvailable) {
      children = _storeChildren(context, offer, active);
    } else {
      children = _informationalChildren(context, offer, active);
    }

    final buyDock = (_successConfirmed == null && storeAvailable && !active)
        ? _storeBuyDock(context, offer)
        : null;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final textScale =
        (MediaQuery.textScalerOf(context).scale(16) / 16).clamp(1.0, 2.5);
    final listPadding = buyDock == null
        ? padding
        : EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.xxl + (80 * textScale) + bottomInset,
          );

    // Grouped grey page: benefits are an inset-grouped section, plans and
    // notices borderless fills. extendBody lets content scroll behind the
    // frosted-glass buy dock so its BackdropFilter genuinely blurs cards.
    return GroupedSurface(
      child: Scaffold(
        extendBody: buyDock != null,
        appBar: GlassAppBar(title: Text(l.premiumGateAppBar)),
        bottomNavigationBar: buyDock,
        body: SafeArea(
          bottom: buyDock == null,
          child: ListView(
            padding: listPadding,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Sticky frosted-glass subscribe dock so the primary CTA stays above the
  /// fold on 360x800 Android phones while users compare plans.
  Widget? _storeBuyDock(
    BuildContext context,
    AsyncValue<SubscriptionOffer> offerAsync,
  ) {
    final storeCatalogAsync = ref.watch(storeCatalogProvider);
    if (offerAsync.hasError || storeCatalogAsync.hasError) return null;
    final offer = offerAsync.value;
    final catalog = storeCatalogAsync.value;
    if (offer == null || catalog == null) return null;
    final plans = [
      for (final plan in offer.plans)
        if (catalog.offers.containsKey(plan.key)) plan,
    ];
    if (plans.isEmpty) return null;

    String keyOr(String? wanted, String fallback) =>
        plans.any((p) => p.key == wanted) ? wanted! : fallback;
    final selectedKey =
        keyOr(_selectedPlan, keyOr(offer.defaultPlan?.key, plans.first.key));
    final selectedPlan = plans.firstWhere((p) => p.key == selectedKey);
    final selectedOffer = catalog.offers[selectedKey]!;
    final trial = _effectiveTrial(selectedPlan, selectedOffer);
    final l = AppLocalizations.of(context);
    final c = context.sirati;
    final reduceMotion = MotionSettings.reduce(context);
    final ctaLabel = MotionMorph(
      morphKey: trial != null,
      pop: false,
      child: Text(
        trial != null ? l.premiumGateStartTrial : l.premiumGateSubscribe,
        textAlign: TextAlign.center,
      ),
    );

    return RepaintBoundary(
      child: GlassSurface(
        elevated: false,
        showBorder: false,
        borderRadius: BorderRadius.zero,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.sm,
              AppSpacing.lg,
              AppSpacing.sm,
            ),
            child: ElevatedButton(
              key: PremiumGateScreen.buyKey,
              style: ElevatedButton.styleFrom(
                animationDuration: Duration.zero,
                disabledBackgroundColor: c.surface,
                disabledForegroundColor: c.textSecondary,
              ),
              onPressed: _busy ? null : () => _buy(catalog, selectedKey),
              child: _purchasing
                  ? _BusyLabel(l.premiumGatePurchasing)
                  : reduceMotion
                      ? ctaLabel
                      : AnimatedSize(
                          duration: MotionDurations.medium,
                          curve: MotionCurves.enter,
                          child: ctaLabel,
                        ),
            ),
          ),
        ),
      ),
    );
  }

  /// This build cannot sell: plans are information plus a server refresh.
  List<Widget> _informationalChildren(
    BuildContext context,
    AsyncValue<SubscriptionOffer> offer,
    bool active,
  ) {
    final l = AppLocalizations.of(context);
    final c = context.sirati;
    return [
      _Hero(feature: widget.feature),
      const SizedBox(height: AppSpacing.lg),
      if (active) ...[
        _ActiveCard(onContinue: _leave),
        const SizedBox(height: AppSpacing.lg),
      ],
      _Benefits(feature: widget.feature),
      const SizedBox(height: AppSpacing.md),
      _Notice(
        tone: _Tone.info,
        message: '${l.premiumGateAvailabilityNote}\n${l.premiumGatePriceNote}',
      ),
      if (!active) ...[
        const SizedBox(height: AppSpacing.lg),
        _plans(context, offer),
        if (_notice != null) ...[
          const SizedBox(height: AppSpacing.md),
          _noticeFor(context, _notice!),
        ],
        const SizedBox(height: AppSpacing.lg),
      ],
      ElevatedButton(
        key: PremiumGateScreen.refreshKey,
        style: ElevatedButton.styleFrom(
          animationDuration: Duration.zero,
          disabledBackgroundColor: c.surface,
          disabledForegroundColor: c.textSecondary,
        ),
        onPressed: _refreshing ? null : _refresh,
        child: _refreshing
            ? _BusyLabel(l.premiumGateRefreshing)
            : Text(l.premiumGateRefresh, textAlign: TextAlign.center),
      ),
      const SizedBox(height: AppSpacing.xs),
      Center(
        child: TextButton(
          key: PremiumGateScreen.notNowKey,
          onPressed: _leave,
          child: Text(l.premiumGateNotNow),
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      _Footer(
        onPrivacy: () => Navigator.of(context).pushNamed(AppRoutes.privacy),
      ),
    ];
  }

  /// This build sells through the App Store.
  List<Widget> _storeChildren(
    BuildContext context,
    AsyncValue<SubscriptionOffer> offer,
    bool active,
  ) {
    final l = AppLocalizations.of(context);
    final catalog = ref.watch(storeCatalogProvider);
    final offerValue = offer.value;
    return [
      _Hero(feature: widget.feature),
      const SizedBox(height: AppSpacing.lg),
      if (active) ...[
        _ActiveCard(onContinue: _leave),
        const SizedBox(height: AppSpacing.lg),
      ],
      _Benefits(feature: widget.feature),
      if (!active) ...[
        const SizedBox(height: AppSpacing.lg),
        if (offer.hasError || (offerValue != null && offerValue.plans.isEmpty))
          _plans(context, offer)
        else
          _storePlans(context, offerValue, catalog),
      ],
      // Outside the plans: Restore stays available to an active account,
      // and its result must be visible there too.
      if (_notice != null) ...[
        const SizedBox(height: AppSpacing.md),
        _noticeFor(context, _notice!),
      ],
      const SizedBox(height: AppSpacing.xs),
      Center(
        child: TextButton(
          key: PremiumGateScreen.notNowKey,
          style: _footerButtonStyle(context),
          onPressed: _busy ? null : _leave,
          child: Text(l.premiumGateNotNow),
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      _Footer(
        onPrivacy: () => Navigator.of(context).pushNamed(AppRoutes.privacy),
        onTerms: () =>
            launchSafeExternalUrl(paywallTermsUrlFor(defaultTargetPlatform)),
        onRestore: _busy ? null : _restore,
      ),
    ];
  }

  Widget _storePlans(
    BuildContext context,
    SubscriptionOffer? offer,
    AsyncValue<StoreCatalog?> catalog,
  ) {
    final l = AppLocalizations.of(context);
    final c = context.sirati;
    final english = AppLocale.isEnglish(context);
    final title = Text(
      l.premiumGateChoosePlan,
      style: AppTypography.of(context, AppTypography.titleLg),
    );
    final data = catalog.value;

    if (offer == null || (catalog.isLoading && !catalog.hasValue)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          title,
          const SizedBox(height: AppSpacing.md),
          // Plan-card shapes while the plans load, so nothing jumps.
          const _PlansSkeleton(),
        ],
      );
    }

    final plans = [
      for (final plan in offer.plans)
        if (data?.offers[plan.key] != null) plan,
    ];
    if (catalog.hasError || data == null || plans.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          title,
          const SizedBox(height: AppSpacing.sm),
          _Notice(
            tone: _Tone.error,
            message: l.premiumGateStorePricesFailed,
            action: TextButton(
              key: PremiumGateScreen.storeRetryKey,
              onPressed: () => ref.invalidate(storeCatalogProvider),
              style: TextButton.styleFrom(foregroundColor: c.onErrorContainer),
              child: Text(l.premiumGateRetry),
            ),
          ),
        ],
      );
    }

    String keyOr(String? wanted, String fallback) =>
        plans.any((p) => p.key == wanted) ? wanted! : fallback;
    final selectedKey =
        keyOr(_selectedPlan, keyOr(offer.defaultPlan?.key, plans.first.key));
    final selectedPlan = plans.firstWhere((p) => p.key == selectedKey);
    final selectedOffer = data.offers[selectedKey]!;
    final trial = _effectiveTrial(selectedPlan, selectedOffer);
    final period = _periodLabel(l, selectedPlan.periodMonths);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        title,
        const SizedBox(height: AppSpacing.sm),
        // A halo slides from the old choice to the new one.
        PlanSelectionHalo(
          selected: plans.indexWhere((p) => p.key == selectedKey),
          children: [
            for (final plan in plans)
              _PlanCard(
                key: PremiumGateScreen.planKey(plan.key),
                plan: plan,
                english: english,
                storeOffers: data.offers,
                storePrice: data.offers[plan.key]!.priceString,
                selected: plan.key == selectedKey,
                onSelect: _busy
                    ? null
                    : () {
                        if (plan.key != selectedKey) {
                          unawaited(HapticFeedback.selectionClick());
                        }
                        setState(() {
                          _selectedPlan = plan.key;
                          _notice = null;
                        });
                      },
              ),
          ],
        ),
        MotionExpandSlot(
          child: trial != null
              ? Padding(
                  key: ValueKey(
                      'trial-notice-${trial.unit.name}-${trial.count}'),
                  padding: const EdgeInsets.only(top: AppSpacing.xs),
                  child: Text(
                    l.premiumGateTrial(_trialDuration(l, trial)),
                    key: PremiumGateScreen.trialNoticeKey,
                    textAlign: TextAlign.center,
                    style: AppTypography.of(context, AppTypography.titleSm,
                        color: c.primaryInk),
                  ),
                )
              : const SizedBox.shrink(key: ValueKey('trial-notice-empty')),
        ),
        const SizedBox(height: AppSpacing.sm),
        MotionExpandSlot(
          child: Text(
            trial != null
                ? l.premiumGateRenewNoticeTrial(
                    selectedOffer.priceString, period)
                : l.premiumGateRenewNotice(selectedOffer.priceString, period),
            key: ValueKey('renew-notice-$selectedKey-${trial != null}'),
            textAlign: TextAlign.center,
            style: AppTypography.of(context, AppTypography.bodySm,
                color: c.textSecondary),
          ),
        ),
      ],
    );
  }

  Widget _plans(BuildContext context, AsyncValue<SubscriptionOffer> offer) {
    final l = AppLocalizations.of(context);
    final c = context.sirati;
    final english = AppLocale.isEnglish(context);
    final title = Text(
      l.premiumGatePlansTitle,
      style: AppTypography.of(context, AppTypography.titleLg),
    );

    if (offer.isLoading && !offer.hasValue) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          title,
          const SizedBox(height: AppSpacing.md),
          // Plan-card shapes while the plans load, so nothing jumps.
          const _PlansSkeleton(),
        ],
      );
    }

    final data = offer.value;
    if (offer.hasError || data == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          title,
          const SizedBox(height: AppSpacing.sm),
          _Notice(
            tone: _Tone.error,
            message: l.premiumGatePlansFailed,
            action: TextButton(
              key: PremiumGateScreen.retryKey,
              onPressed: () => ref.invalidate(subscriptionOfferProvider),
              style: TextButton.styleFrom(foregroundColor: c.onErrorContainer),
              child: Text(l.premiumGateRetry),
            ),
          ),
        ],
      );
    }

    if (data.plans.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          title,
          const SizedBox(height: AppSpacing.sm),
          _Notice(tone: _Tone.info, message: l.premiumGateNoPlans),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        title,
        const SizedBox(height: AppSpacing.sm),
        for (final plan in data.plans) ...[
          _PlanCard(
            key: PremiumGateScreen.planKey(plan.key),
            plan: plan,
            english: english,
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
      ],
    );
  }

  Widget _noticeFor(BuildContext context, _GateNotice notice) {
    final l = AppLocalizations.of(context);
    return KeyedSubtree(
      key: PremiumGateScreen.noticeKey,
      child: switch (notice) {
        _GateNotice.notFound => _Notice(
            tone: _Tone.warning,
            message: l.premiumGateNotFound,
          ),
        _GateNotice.refreshFailed => _Notice(
            tone: _Tone.error,
            message: l.premiumGateRefreshFailed,
          ),
        _GateNotice.purchaseFailed => _Notice(
            tone: _Tone.error,
            message: l.premiumGatePurchaseFailed,
          ),
        _GateNotice.purchasePending => _Notice(
            tone: _Tone.warning,
            message: l.premiumGatePurchasePending,
          ),
        _GateNotice.otherAccount => _Notice(
            tone: _Tone.warning,
            message: l.premiumGateOtherAccount(ApiConfig.supportEmail),
            action: TextButton(
              key: PremiumGateScreen.supportKey,
              style: TextButton.styleFrom(
                  foregroundColor: context.sirati.onWarningContainer),
              onPressed: () => launchMailto(
                ApiConfig.supportEmail,
                subject: l.premiumGateSupportSubject,
              ),
              child: Text(l.premiumGateContactSupport),
            ),
          ),
      },
    );
  }
}

/// Formats a price with Latin digits: whole amounts without decimals,
/// anything else with exactly two.
String formatPlanPrice(double value) {
  final cents = (value * 100).round();
  if (cents % 100 == 0) return '${cents ~/ 100}';
  return (cents / 100).toStringAsFixed(2);
}

String _currencyLabel(AppLocalizations l, String code) =>
    code.toUpperCase() == 'SAR' ? l.premiumGateCurrencySar : code;

String _periodLabel(AppLocalizations l, int months) =>
    months == 12 ? l.premiumGatePeriodYear : l.premiumGatePeriod(months);

/// Effective free trial for [plan] paired with its [storeOffer].
///
/// Plans with `trialDays <= 0` never advertise a free trial, even if the store
/// carries stale introductory-offer metadata. When a plan allows a trial, the
/// store's confirmed eligibility (`storeOffer.trial`) still governs whether the
/// signed-in account is eligible and supplies the store's own calendar unit.
StoreTrial? _effectiveTrial(SubscriptionPlan plan, StoreOffer storeOffer) =>
    plan.hasTrial ? storeOffer.trial : null;

/// The trial length in the store's own unit (a month is never "30 days").
String _trialDuration(AppLocalizations l, StoreTrial trial) =>
    switch (trial.unit) {
      StoreTrialUnit.day => l.premiumGateTrialDays(trial.count),
      StoreTrialUnit.week => l.premiumGateTrialWeeks(trial.count),
      StoreTrialUnit.month => l.premiumGateTrialMonths(trial.count),
      StoreTrialUnit.year => l.premiumGateTrialYears(trial.count),
    };

class _Hero extends StatelessWidget {
  const _Hero({required this.feature});

  final PremiumFeature feature;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = context.sirati;
    // Borderless, unshadowed, flat page fill (white on the grouped page in
    // light): no brand gradient. The page's call to action stays the theme's
    // teal capsule (Buy or Refresh) further down.
    return DecoratedBox(
      key: PremiumGateScreen.heroKey,
      decoration: BoxDecoration(
        color: PageSurface.fillOf(context),
        borderRadius: AppRadius.cardAll,
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const ExcludeSemantics(
              child: PremiumGoldRosette(
                size: 72,
                showGlow: true,
                animateSheen: true,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              feature.title(l),
              textAlign: TextAlign.center,
              style: AppTypography.of(
                context,
                AppTypography.headlineLg,
                color: c.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              feature.body(l),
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
    );
  }
}

class _Benefits extends StatelessWidget {
  const _Benefits({required this.feature});

  final PremiumFeature feature;

  /// Index of the benefit that matches [feature], listed first.
  int? get _leading => switch (feature) {
        PremiumFeature.download => 0,
        PremiumFeature.aiWriting => 1,
        PremiumFeature.fullAnalysis => 2,
        PremiumFeature.jobMatch => 3,
        PremiumFeature.dailyCvLimit || PremiumFeature.dailyAnalysisLimit => 4,
        PremiumFeature.general => null,
      };

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final items = <(IconData, SiratiIcon3d, AppIconBadgeTone, String, String)>[
      (
        Icons.picture_as_pdf_outlined,
        SiratiIcon3d.createCv,
        AppIconBadgeTone.blue,
        l.premiumGateBenefitPdf,
        l.premiumGateBenefitPdfBody,
      ),
      (
        Icons.auto_awesome_outlined,
        SiratiIcon3d.proRosette,
        AppIconBadgeTone.purple,
        l.premiumGateBenefitAi,
        l.premiumGateBenefitAiBody,
      ),
      (
        Icons.fact_check_outlined,
        SiratiIcon3d.atsScanner,
        AppIconBadgeTone.green,
        l.premiumGateBenefitAts,
        l.premiumGateBenefitAtsBody,
      ),
      (
        Icons.work_outline_rounded,
        SiratiIcon3d.jobMatch,
        AppIconBadgeTone.orange,
        l.premiumGateBenefitJobMatch,
        l.premiumGateBenefitJobMatchBody,
      ),
      (
        Icons.all_inclusive_rounded,
        SiratiIcon3d.vaultCabinet,
        AppIconBadgeTone.teal,
        l.premiumGateBenefitLimits,
        l.premiumGateBenefitLimitsBody,
      ),
    ];
    final lead = _leading;
    if (lead != null) items.insert(0, items.removeAt(lead));
    return Column(
      key: PremiumGateScreen.benefitsKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            l.premiumGateBenefitsTitle,
            style: AppTypography.of(context, AppTypography.titleLg),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        AppListSection(
          children: [
            for (final (icon, icon3d, tone, title, body) in items)
              _BenefitRow(
                icon: icon,
                icon3d: icon3d,
                tone: tone,
                title: title,
                body: body,
              ),
          ],
        ),
      ],
    );
  }
}

class _BenefitRow extends StatelessWidget {
  const _BenefitRow({
    required this.icon,
    required this.icon3d,
    required this.tone,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final SiratiIcon3d icon3d;
  final AppIconBadgeTone tone;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    // A flat row of the benefits section; the body is never truncated.
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: AppListSection.rowPadding,
          vertical: 12,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: AppIconBadge(
                icon: icon,
                tone: tone,
                size: AppListTileMetrics.groupedIcon + 8,
                softFill: true,
                glyph: Icon3d(
                  icon3d,
                  size: AppListTileMetrics.groupedIcon + 2,
                  fallback: icon,
                ),
              ),
            ),
            const SizedBox(width: AppListTileMetrics.gap),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: AppTypography.of(context, AppTypography.titleSm)),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    body,
                    style: AppTypography.of(
                      context,
                      AppTypography.bodySm,
                      color: c.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    super.key,
    required this.plan,
    required this.english,
    this.storePrice,
    this.storeOffers,
    this.selected,
    this.onSelect,
  });

  final SubscriptionPlan plan;
  final bool english;

  /// The App Store price; when set the card is a purchase choice.
  final String? storePrice;

  /// Store offers by plan id; when set, trial eligibility is confirmed by the store.
  final Map<String, StoreOffer>? storeOffers;

  /// Null for an informational card, else whether this plan is chosen.
  final bool? selected;
  final VoidCallback? onSelect;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = context.sirati;
    final SubscriptionPlan(key: planId) = plan;
    final currency = _currencyLabel(l, plan.currency);
    final badge = plan.badge(english: english);
    final period = _periodLabel(l, plan.periodMonths);
    final price =
        storePrice ?? l.premiumGatePrice(formatPlanPrice(plan.price), currency);
    final String? trialBadge;
    if (storeOffers != null) {
      final storeOffer = storeOffers![planId];
      final effectiveTrial =
          storeOffer != null ? _effectiveTrial(plan, storeOffer) : null;
      trialBadge = effectiveTrial != null
          ? l.premiumGateTrialBadge(_trialDuration(l, effectiveTrial))
          : null;
    } else {
      trialBadge = plan.hasTrial
          ? l.premiumGateTrialBadge(l.premiumGateTrialDays(plan.trialDays))
          : null;
    }
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xxs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(plan.name(english: english),
                style: AppTypography.of(context, AppTypography.titleMd)),
            if (badge != null) _Badge(badge),
            if (trialBadge != null)
              _TrialBadge(
                key: PremiumGateScreen.trialBadgeKey(planId),
                label: trialBadge,
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          '$price · $period',
          style: AppTypography.of(context, AppTypography.titleSm),
        ),
        // The per-month figure is in the catalogue currency, which may differ
        // from the store currency, so only informational cards show it.
        if (storePrice == null &&
            plan.pricePerMonth != null &&
            plan.periodMonths > 1) ...[
          const SizedBox(height: AppSpacing.xxs),
          Text(
            l.premiumGatePerMonth(
                formatPlanPrice(plan.pricePerMonth!), currency),
            style: AppTypography.of(context, AppTypography.bodySm,
                color: c.textSecondary),
          ),
        ],
      ],
    );
    final isSelected = selected;
    if (isSelected == null) return _Card(child: details);
    // Borderless fill: the choice reads through the radio mark and the halo
    // that [PlanSelectionHalo] draws around the selected card.
    final fill = PageSurface.fillOf(context);
    return Semantics(
      selected: isSelected,
      button: true,
      child: Material(
        color: fill,
        borderRadius: AppRadius.cardAll,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onSelect,
          splashFactory: NoSplash.splashFactory,
          highlightColor: c.pressOverlay(fill),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Row(
              children: [
                Expanded(child: details),
                const SizedBox(width: AppSpacing.sm),
                // The radio pops into its new state.
                MotionMorph(
                  morphKey: isSelected,
                  child: Icon(
                    isSelected
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: isSelected ? c.primaryInk : c.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.primaryLight,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xs,
          vertical: 2,
        ),
        child: Text(
          label,
          style: AppTypography.of(
            context,
            AppTypography.labelSm,
            color: c.primaryInk,
          ),
        ),
      ),
    );
  }
}

class _TrialBadge extends StatelessWidget {
  const _TrialBadge({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.successLight,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xs,
          vertical: 2,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(
              child: Icon(
                Icons.auto_awesome_rounded,
                size: 14,
                color: c.onSuccessContainer,
              ),
            ),
            const SizedBox(width: AppSpacing.xxs),
            Flexible(
              child: Text(
                label,
                style: AppTypography.of(
                  context,
                  AppTypography.labelSm,
                  color: c.onSuccessContainer,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActiveCard extends StatelessWidget {
  const _ActiveCard({required this.onContinue});

  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = context.sirati;
    return OneShotSpecularPass(
      borderRadius: AppRadius.cardAll,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: c.successLight,
          borderRadius: AppRadius.cardAll,
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.verified_rounded, color: c.onSuccessContainer),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      l.premiumGateActiveTitle,
                      style: AppTypography.of(
                        context,
                        AppTypography.titleMd,
                        color: c.onSuccessContainer,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                l.premiumGateActiveBody,
                style: AppTypography.of(
                  context,
                  AppTypography.bodySm,
                  color: c.onSuccessContainer,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              OutlinedButton(
                key: PremiumGateScreen.continueKey,
                style: OutlinedButton.styleFrom(
                  foregroundColor: c.onSuccessContainer,
                  side: BorderSide(color: c.onSuccessContainer),
                ),
                onPressed: onContinue,
                child: Text(l.premiumGateContinue),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.onPrivacy, this.onTerms, this.onRestore});

  final VoidCallback onPrivacy;

  /// Set only when this build sells (Apple requires both links then).
  final VoidCallback? onTerms;
  final VoidCallback? onRestore;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = context.sirati;
    final selling = onTerms != null;
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (selling) ...[
          TextButton(
            key: PremiumGateScreen.restoreKey,
            style: _footerButtonStyle(context),
            onPressed: onRestore,
            child: Text(l.premiumGateRestore),
          ),
          TextButton(
            key: PremiumGateScreen.termsKey,
            onPressed: onTerms,
            child: Text(l.premiumGateTerms),
          ),
        ] else
          Icon(Icons.lock_outline_rounded, size: 16, color: c.textSecondary),
        TextButton(
          key: PremiumGateScreen.privacyKey,
          onPressed: onPrivacy,
          child: Text(l.premiumGatePrivacy),
        ),
      ],
    );
  }
}

/// Disabled while a purchase runs, yet still legible (AA contrast).
ButtonStyle _footerButtonStyle(BuildContext context) =>
    TextButton.styleFrom(disabledForegroundColor: context.sirati.textSecondary);

class _BusyLabel extends StatelessWidget {
  const _BusyLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox.square(
          dimension: 18,
          child: CircularProgressIndicator(strokeWidth: 2, color: c.primaryInk),
        ),
        const SizedBox(width: AppSpacing.xs),
        Flexible(child: Text(label)),
      ],
    );
  }
}

/// Shown after the store completed a purchase or restored one. Claims access
/// only once the server confirmed it; until then it says the payment was
/// received and offers a server re-check.
class _SuccessView extends StatelessWidget {
  const _SuccessView({
    super.key,
    required this.confirmed,
    required this.checking,
    required this.onCheckAgain,
    required this.onContinue,
  });

  /// False when the server has not seen the webhook yet.
  final bool confirmed;
  final bool checking;
  final VoidCallback onCheckAgain;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = context.sirati;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: AppSpacing.xxl),
        // "Premium unlocked" plays here once the server confirms; a paid
        // but unconfirmed purchase gets a calm hourglass instead.
        Center(child: PremiumUnlockedMark(confirmed: confirmed)),
        const SizedBox(height: AppSpacing.lg),
        MotionStateSwitcher(
          stateKey: confirmed,
          child: Text(
            confirmed ? l.premiumGateSuccessTitle : l.premiumGateSyncingTitle,
            textAlign: TextAlign.center,
            style: AppTypography.of(context, AppTypography.titleLg),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          confirmed ? l.premiumGateSuccessBody : l.premiumGateSuccessSyncing,
          textAlign: TextAlign.center,
          style: AppTypography.of(context, AppTypography.bodyMd,
              color: c.textSecondary),
        ),
        const SizedBox(height: AppSpacing.xl),
        if (confirmed)
          ElevatedButton(
            key: PremiumGateScreen.continueKey,
            onPressed: onContinue,
            child: Text(l.premiumGateContinue),
          )
        else ...[
          ElevatedButton(
            key: PremiumGateScreen.checkAgainKey,
            style: ElevatedButton.styleFrom(
              animationDuration: Duration.zero,
              disabledBackgroundColor: c.surface,
              disabledForegroundColor: c.textSecondary,
            ),
            onPressed: checking ? null : onCheckAgain,
            child: checking
                ? _BusyLabel(l.premiumGateRefreshing)
                : Text(l.premiumGateCheckAgain),
          ),
          const SizedBox(height: AppSpacing.xs),
          Center(
            child: TextButton(
              key: PremiumGateScreen.continueKey,
              style: _footerButtonStyle(context),
              onPressed: checking ? null : onContinue,
              child: Text(l.premiumGateContinue),
            ),
          ),
        ],
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Borderless, unshadowed page fill (white on the grouped page).
    return DecoratedBox(
      decoration: BoxDecoration(
        color: PageSurface.fillOf(context),
        borderRadius: AppRadius.cardAll,
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: child,
      ),
    );
  }
}

enum _Tone { info, warning, error }

class _Notice extends StatelessWidget {
  const _Notice({required this.tone, required this.message, this.action});

  final _Tone tone;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final (bg, fg, icon) = switch (tone) {
      _Tone.info => (c.infoLight, c.onInfoContainer, Icons.info_outline),
      _Tone.warning => (
          c.warningLight,
          c.onWarningContainer,
          Icons.hourglass_empty_rounded,
        ),
      _Tone.error => (c.errorLight, c.onErrorContainer, Icons.error_outline),
    };
    return DecoratedBox(
      decoration: BoxDecoration(color: bg, borderRadius: AppRadius.mdAll),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(icon, size: 18, color: fg),
            ),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    message,
                    style: AppTypography.of(
                      context,
                      AppTypography.bodySm,
                      color: fg,
                    ),
                  ),
                  if (action != null) action!,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Placeholder plan cards in the shape of the real ones.
class _PlansSkeleton extends StatelessWidget {
  const _PlansSkeleton();

  /// Key for tests.
  static const skeletonKey = ValueKey('premium-plans-skeleton');

  @override
  Widget build(BuildContext context) {
    return const AppSkeletonScope(
      child: Column(
        key: skeletonKey,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSkeleton(height: 84, radius: AppRadius.card),
          SizedBox(height: AppSpacing.sm),
          AppSkeleton(height: 84, radius: AppRadius.card),
          SizedBox(height: AppSpacing.sm),
          AppSkeleton(height: 84, radius: AppRadius.card),
        ],
      ),
    );
  }
}

/// Stacks plan cards with a gap and draws a soft halo around the selected
/// one. When the choice changes the halo slides to the new card (like the
/// bottom bar's pill), measured from the cards at paint time so it always
/// sits on them. Reduced motion moves it at once.
@visibleForTesting
class PlanSelectionHalo extends StatefulWidget {
  const PlanSelectionHalo({
    super.key,
    required this.selected,
    required this.children,
  });

  final int selected;
  final List<Widget> children;

  /// How far the halo sits outside the card.
  static const outset = 3.0;

  @override
  State<PlanSelectionHalo> createState() => PlanSelectionHaloState();
}

@visibleForTesting
class PlanSelectionHaloState extends State<PlanSelectionHalo>
    with SingleTickerProviderStateMixin {
  final _layerKey = GlobalKey();
  late List<GlobalKey> _cardKeys = _keys(widget.children.length);
  late final AnimationController _slide = AnimationController(
    vsync: this,
    duration: MotionDurations.navIndicator,
    value: 1,
  );
  Rect? _from;
  Rect? _painted;

  static List<GlobalKey> _keys(int n) =>
      [for (var i = 0; i < n; i++) GlobalKey()];

  /// The halo as last painted, in global coordinates, for tests.
  @visibleForTesting
  Rect? get paintedHalo {
    final box = _layerKey.currentContext?.findRenderObject();
    final r = _painted;
    if (r == null || box is! RenderBox) return null;
    return box.localToGlobal(r.topLeft) & r.size;
  }

  @override
  void didUpdateWidget(PlanSelectionHalo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.children.length != _cardKeys.length) {
      _cardKeys = _keys(widget.children.length);
      _from = null;
    }
    if (oldWidget.selected == widget.selected) return;
    if (MotionSettings.reduce(context) || _painted == null) {
      _from = null;
      _slide.value = 1;
      return;
    }
    _from = _painted;
    _slide.forward(from: 0);
  }

  Rect? _target() {
    final i = widget.selected;
    if (i < 0 || i >= _cardKeys.length) return null;
    final layer = _layerKey.currentContext?.findRenderObject();
    final card = _cardKeys[i].currentContext?.findRenderObject();
    if (layer is! RenderBox || card is! RenderBox || !card.hasSize) return null;
    final topLeft = card.localToGlobal(Offset.zero, ancestor: layer);
    return (topLeft & card.size).inflate(PlanSelectionHalo.outset);
  }

  Rect? _haloNow() {
    final to = _target();
    final from = _from;
    if (to == null) return null;
    if (from == null || _slide.value >= 1) return to;
    return Rect.lerp(from, to, MotionCurves.standard.transform(_slide.value));
  }

  @override
  void dispose() {
    _slide.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    return Stack(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, card) in widget.children.indexed) ...[
              KeyedSubtree(key: _cardKeys[i], child: card),
              const SizedBox(height: AppSpacing.sm),
            ],
          ],
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              key: _layerKey,
              painter: _HaloPainter(
                halo: this,
                color: c.primary.withValues(alpha: .35),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _HaloPainter extends CustomPainter {
  _HaloPainter({required this.halo, required this.color})
      : super(repaint: halo._slide);

  final PlanSelectionHaloState halo;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = halo._haloNow();
    halo._painted = rect;
    if (rect == null) return;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        rect,
        const Radius.circular(AppRadius.card + PlanSelectionHalo.outset),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = color,
    );
  }

  // The cards may have moved even when nothing here changed.
  @override
  bool shouldRepaint(_HaloPainter old) => true;
}
