import 'package:flutter/material.dart';

import 'package:sirati/core/network/api_config.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/app_list_section.dart';
import 'package:sirati/shared/widgets/components/glass_app_bar.dart';
import 'package:sirati/shared/widgets/language_toggle.dart';

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    final topInset = MediaQuery.paddingOf(context).top + kToolbarHeight;

    // iOS 26 grouped page: each policy part is a grouped section.
    return GroupedSurface(
        child: Scaffold(
      extendBodyBehindAppBar: true,
      appBar: GlassAppBar(
        title: Text(l10n.settingsPrivacyTitle),
        actions: const [
          Padding(
            padding: EdgeInsetsDirectional.only(end: 12),
            child: LanguageToggle(),
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(20, topInset + 20, 20, 32),
        children: [
          _Section(
            title: l10n.settingsPrivacyCollectTitle,
            body: l10n.settingsPrivacyCollectBody,
          ),
          _Section(
            title: l10n.settingsPrivacyUseTitle,
            body: l10n.settingsPrivacyUseBody,
          ),
          _Section(
            title: l10n.settingsPrivacyProcessorsTitle,
            body: l10n.settingsPrivacyProcessorsBody,
          ),
          _Section(
            title: l10n.settingsPrivacyRetentionTitle,
            body: l10n.settingsPrivacyRetentionBody,
          ),
          _Section(
            title: l10n.settingsPrivacyContactTitle,
            body: l10n.settingsPrivacyContactBody(ApiConfig.supportEmail),
          ),
        ],
      ),
    ));
  }
}

class _Section extends StatelessWidget {
  final String title;
  final String body;

  const _Section({required this.title, required this.body});

  @override
  Widget build(BuildContext context) {
    // The header is announced as a heading by AppListSection.
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: AppListSection(
        header: title,
        children: [
          Padding(
            padding: const EdgeInsets.all(AppListSection.rowPadding),
            child: Text(
              body,
              textAlign: TextAlign.start,
              style: TextStyle(
                fontSize: 15,
                height: 1.7,
                color: context.sirati.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
