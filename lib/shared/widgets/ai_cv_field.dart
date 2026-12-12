import 'package:flutter/material.dart';
import 'package:sirati/core/utils/bidi_text.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/premium/premium_ui.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/loading/ai_field_loading_overlay.dart';
import 'package:sirati/shared/widgets/submit_button.dart';

class AiCvField extends StatelessWidget {
  const AiCvField({
    super.key,
    required this.field,
    required this.controller,
    required this.english,
    required this.isLoading,
    required this.helperText,
    required this.child,
    required this.onEnhance,
    required this.onDismissResult,
    this.result,
    this.minimumCharacters,
    this.leadingHint,
    this.previewText,
    this.onAcceptPreview,
    this.onRejectPreview,
    this.onUndo,
    this.canUndo = false,
  });

  final String field;
  final TextEditingController controller;
  final bool english;
  final bool isLoading;
  final String helperText;
  final Widget child;
  final VoidCallback onEnhance;
  final VoidCallback onDismissResult;
  final Map<String, dynamic>? result;
  final int? minimumCharacters;
  final Widget? leadingHint;
  final String? previewText;
  final VoidCallback? onAcceptPreview;
  final VoidCallback? onRejectPreview;
  final VoidCallback? onUndo;
  final bool canUndo;

  /// Default character threshold representing more than a single text line on mobile screens.
  static const int defaultMinimumCharacters = 40;

  /// Determines whether the input text contains sufficient context (more than a line)
  /// so the AI can generate accurate, grounded enhancements rather than guessing.
  static bool isSufficientForEnhancement(String text, {int? customMinimum}) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return false;

    if (customMinimum != null) {
      return trimmed.length >= customMinimum;
    }

    if (trimmed.length >= defaultMinimumCharacters) {
      return true;
    }

    // Check if the user entered multiple lines with line breaks.
    final lines = trimmed
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();

    return lines.length >= 2 && trimmed.length >= 20;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final displayHelper =
        english ? helperText : BidiText.protectLatinTokens(helperText);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (leadingHint != null) ...[leadingHint!, const SizedBox(height: 10)],
        AiFieldLoadingOverlay(
          key: Key('ai_overlay_$field'),
          isLoading: isLoading,
          statusMessages:
              AiFieldLoadingOverlay.localizedStatusMessages(context),
          semanticsLabel: l10n.sharedAiEnhancingField(field),
          child: AbsorbPointer(absorbing: isLoading, child: child),
        ),
        const SizedBox(height: 7),
        Text(
          displayHelper,
          textAlign: TextAlign.start,
          style: AppTypography.of(context, AppTypography.bodySm,
              color: context.sirati.textSecondary),
        ),
        if (minimumCharacters != null) ...[
          const SizedBox(height: 8),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (context, value, _) {
              final count = value.text.trim().length;
              final minimum = minimumCharacters!;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LinearProgressIndicator(
                    key: Key('character_progress_$field'),
                    minHeight: 4,
                    value: (count / minimum).clamp(0, 1),
                    color: count >= minimum
                        ? context.sirati.success
                        : context.sirati.primaryInk,
                    // Hairline track: the count below carries the value.
                    backgroundColor: context.sirati.separator,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    l10n.sharedAiCharacterCount(count, minimum),
                    key: Key('character_count_$field'),
                    // The bar carries the met state in colour; the count is
                    // body ink, which holds AA on every page and card fill
                    // (success green is 4.48:1 on the grouped page).
                    style: AppTypography.of(context, AppTypography.bodySm,
                        color: context.sirati.textSecondary),
                  ),
                ],
              );
            },
          ),
        ],
        const SizedBox(height: 10),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (context, value, _) {
            final enabled = isSufficientForEnhancement(
                  value.text,
                  customMinimum: minimumCharacters,
                ) &&
                !isLoading;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // AI writing is Premium: free accounts see the chip on the
                // button before they tap it.
                SubscriptionBuilder(
                  builder: (context, status) => Row(
                    children: [
                      Expanded(
                        child: SubmitButton(
                          key: Key('enhance_$field'),
                          label: l10n.sharedAiEnhance,
                          loadingLabel: l10n.sharedAiEnhancing,
                          isLoading: isLoading,
                          outlined: true,
                          height: AppTouchTarget.min,
                          icon: Icons.auto_fix_high_rounded,
                          onPressed: enabled ? onEnhance : null,
                        ),
                      ),
                      if (status.aiWritingLocked) ...[
                        const SizedBox(width: AppSpacing.xs),
                        const PremiumChip(),
                      ],
                    ],
                  ),
                ),
                // Always say why the button is off — an empty field included —
                // so a disabled Enhance never looks broken.
                if (!enabled && !isLoading) ...[
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 13,
                        color: context.sirati.textSecondary,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          key: Key('enhance_hint_$field'),
                          l10n.sharedAiEnhanceMinimumHint(
                            minimumCharacters ?? defaultMinimumCharacters,
                          ),
                          style: AppTypography.of(context, AppTypography.bodySm,
                              color: context.sirati.textSecondary),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            );
          },
        ),
        if (previewText != null && previewText!.trim().isNotEmpty) ...[
          const SizedBox(height: 12),
          _AiPreviewCard(
            field: field,
            previewText: previewText!,
            english: english,
            onAccept: onAcceptPreview,
            onReject: onRejectPreview,
          ),
        ],
        if (canUndo && onUndo != null && previewText == null) ...[
          const SizedBox(height: 6),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: Key('ai_undo_$field'),
              onPressed: onUndo,
              icon: const Icon(Icons.undo_rounded, size: 16),
              label: Text(l10n.cvAiUndo),
            ),
          ),
        ],
        if (result != null) ...[
          const SizedBox(height: 12),
          _EnhancementResultCard(
            field: field,
            result: result!,
            english: english,
            onDismiss: onDismissResult,
          ),
        ],
      ],
    );
  }
}

class _EnhancementResultCard extends StatelessWidget {
  const _EnhancementResultCard({
    required this.field,
    required this.result,
    required this.english,
    required this.onDismiss,
  });

  final String field;
  final Map<String, dynamic> result;
  final bool english;
  final VoidCallback onDismiss;

  List<String> _strings(String key) => (result[key] as List? ?? const [])
      .map((item) => item.toString().trim())
      .where((item) => item.isNotEmpty)
      .toList();

  List<Map<String, String>> _claims() =>
      (result['unverified_claims'] as List? ?? const [])
          .whereType<Map>()
          .map(
            (claim) => {
              'text': claim['text']?.toString().trim() ?? '',
              'kind': claim['kind']?.toString() ?? '',
            },
          )
          .where((claim) => claim['text']!.isNotEmpty)
          .toList();

  @override
  Widget build(BuildContext context) {
    final changes = _strings('changes_made');
    final missing = _strings('missing_facts');
    final keywords = _strings('ats_keywords_added');
    final claims = _claims();
    final c = context.sirati;
    final l10n = AppLocalizations.of(context);

    return Container(
      key: Key('enhancement_result_$field'),
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      // Borderless card in the page's card fill (iOS 26 restyle).
      decoration: BoxDecoration(
        color: PageSurface.fillOf(context),
        borderRadius: AppRadius.cardAll,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.auto_awesome_rounded, size: 18, color: c.primaryInk),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.sharedAiWhatImproved,
                  style: AppTypography.of(context, AppTypography.titleSm),
                ),
              ),
              IconButton(
                tooltip: l10n.sharedDismiss,
                onPressed: onDismiss,
                icon: const Icon(Icons.close_rounded, size: 18),
              ),
            ],
          ),
          if (changes.isNotEmpty)
            ...changes.map(
              (item) => _ResultLine(
                icon: Icons.check_rounded,
                text: item,
                color: c.success,
              ),
            ),
          if (missing.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              key: Key('missing_facts_$field'),
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: c.warningLight,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.sharedAiCompleteFacts,
                    style: AppTypography.of(context, AppTypography.titleSm),
                  ),
                  const SizedBox(height: 6),
                  ...missing.map(
                    (item) => _ResultLine(
                      icon: Icons.check_box_outline_blank_rounded,
                      text: item,
                      color: c.onWarningContainer,
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (claims.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              key: Key('unverified_claims_$field'),
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: c.warningLight,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: c.warning.withValues(alpha: 0.35)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.sharedAiVerifyDetails,
                    style: AppTypography.of(context, AppTypography.titleSm),
                  ),
                  const SizedBox(height: 7),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: claims
                        .map(
                          (claim) => Chip(
                            key: Key(
                              'unverified_${field}_${claim['kind']}_${claim['text']}',
                            ),
                            avatar: Icon(
                              switch (claim['kind']) {
                                'date' => Icons.event_outlined,
                                'metric' => Icons.analytics_outlined,
                                _ => Icons.business_outlined,
                              },
                              size: 16,
                              color: c.onWarningContainer,
                            ),
                            label: Text(
                              BidiText.protectLatinTokens(claim['text']!),
                            ),
                            backgroundColor: PageSurface.fillOf(context),
                            side: BorderSide(color: c.warning),
                          ),
                        )
                        .toList(),
                  ),
                ],
              ),
            ),
          ],
          if (keywords.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: keywords
                  .map(
                    (keyword) => Chip(
                      key: Key('ats_keyword_${field}_$keyword'),
                      label: Text(
                        BidiText.looksLatin(keyword)
                            ? BidiText.isolateLtr(keyword)
                            : keyword,
                      ),
                      backgroundColor: c.primaryLight,
                      side: BorderSide.none,
                    ),
                  )
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }
}

class _ResultLine extends StatelessWidget {
  const _ResultLine({
    required this.icon,
    required this.text,
    required this.color,
  });

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              BidiText.protectLatinTokens(text),
              textAlign: TextAlign.start,
              style: AppTypography.of(context, AppTypography.bodySm,
                  color: context.sirati.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

class _AiPreviewCard extends StatelessWidget {
  const _AiPreviewCard({
    required this.field,
    required this.previewText,
    required this.english,
    this.onAccept,
    this.onReject,
  });

  final String field;
  final String previewText;
  final bool english;
  final VoidCallback? onAccept;
  final VoidCallback? onReject;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final l10n = AppLocalizations.of(context);
    return Container(
      key: Key('ai_preview_$field'),
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PageSurface.fillOf(context),
        borderRadius: AppRadius.cardAll,
        border: Border.all(color: c.primaryInk.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.auto_awesome_rounded, size: 18, color: c.primaryInk),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.cvAiPreviewTitle,
                  style: AppTypography.of(context, AppTypography.titleSm),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            english ? previewText : BidiText.protectLatinTokens(previewText),
            textAlign: TextAlign.start,
            textDirection: english ? TextDirection.ltr : TextDirection.rtl,
            style: AppTypography.of(
              context,
              AppTypography.bodyMd,
              color: c.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              if (onReject != null)
                Expanded(
                  child: OutlinedButton(
                    key: Key('ai_preview_discard_$field'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(AppTouchTarget.min),
                    ),
                    onPressed: onReject,
                    child: Text(l10n.cvAiDiscard),
                  ),
                ),
              if (onReject != null && onAccept != null)
                const SizedBox(width: 10),
              if (onAccept != null)
                Expanded(
                  child: FilledButton(
                    key: Key('ai_preview_accept_$field'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(AppTouchTarget.min),
                    ),
                    onPressed: onAccept,
                    child: Text(l10n.cvAiAccept),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
