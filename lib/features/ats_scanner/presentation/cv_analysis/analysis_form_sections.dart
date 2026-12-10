import 'package:flutter/material.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/lively_icon.dart';
import 'package:sirati/shared/widgets/motion.dart';

/// Card title used by every section of the analysis form.
class AnalysisSectionTitle extends StatelessWidget {
  const AnalysisSectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Text(
        text,
        textAlign: TextAlign.start,
        style: AppTextStyles.titleSm(context.sirati),
      );
}

/// Collapsible "Job description (optional)" header with a one-line hint
/// while collapsed. Collapsed by default so the Analyze button stays above
/// the fold on small phones (SIRATI-94).
class CollapsibleSection extends StatelessWidget {
  const CollapsibleSection({
    super.key,
    required this.title,
    required this.collapsedHint,
    required this.expanded,
    required this.onToggle,
    required this.child,
  });

  final String title;
  final String collapsedHint;
  final bool expanded;
  final VoidCallback onToggle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.sirati;
    final reduce = MotionSettings.reduce(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          button: true,
          expanded: expanded,
          child: InkWell(
            onTap: onToggle,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(child: AnalysisSectionTitle(title)),
                  AnimatedRotation(
                    turns: expanded ? 0.5 : 0,
                    duration: reduce
                        ? Duration.zero
                        : const Duration(milliseconds: 180),
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        AnimatedCrossFade(
          duration:
              reduce ? Duration.zero : const Duration(milliseconds: 200),
          crossFadeState:
              expanded ? CrossFadeState.showSecond : CrossFadeState.showFirst,
          firstChild: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              collapsedHint,
              textAlign: TextAlign.start,
              style: TextStyle(fontSize: 12, color: colors.textSecondary),
            ),
          ),
          secondChild: child,
        ),
      ],
    );
  }
}

/// Formats a resume file size in bytes using Latin digits (e.g. `248 KB`, `1.4 MB`).
String formatUploadFileSize(int bytes) {
  if (bytes <= 0) return '0 B';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) {
    final kb = (bytes / 1024).round();
    return '$kb KB';
  }
  final mb = bytes / (1024 * 1024);
  return '${mb.toStringAsFixed(1)} MB';
}

/// Tap target for choosing a resume file.
class UploadDropZone extends StatelessWidget {
  const UploadDropZone({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.sirati;
    final reduce = MotionSettings.reduce(context);
    final radius = AppRadius.cardAll;
    final content = SizedBox(
      width: double.infinity,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
        child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: colors.primaryLight,
                shape: BoxShape.circle,
              ),
              child: Center(
                child: LivelyIcon(
                  Icons.upload_file_rounded,
                  size: 26,
                  color: colors.primaryInk,
                  life: IconLife.float,
                  plays: 1,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            AppLocalizations.of(context).atsUploadTapHint,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            AppLocalizations.of(context).atsUploadMaxSize,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: colors.textSecondary,
            ),
          ),
        ],
        ),
      ),
    );
    return Semantics(
      button: true,
      child: Material(
        type: MaterialType.transparency,
        borderRadius: radius,
        child: reduce
            ? GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onTap,
                child: content,
              )
            : InkWell(
                onTap: onTap,
                borderRadius: radius,
                child: content,
              ),
      ),
    );
  }
}

/// The chosen file, with a control to remove it.
class SelectedFileTile extends StatelessWidget {
  const SelectedFileTile({
    super.key,
    required this.fileName,
    required this.onRemove,
    this.fileSizeBytes,
  });

  final String fileName;
  final int? fileSizeBytes;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = context.sirati;
    final sizeBytes = fileSizeBytes;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 8, 14),
      child: Row(
        children: [
          ExcludeSemantics(
            child: Icon(
              Icons.check_circle_rounded,
              color: colors.success,
              size: 24,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  BidiText.isolateLtr(fileName),
                  textAlign: TextAlign.start,
                  textDirection: TextDirection.ltr,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: colors.textPrimary,
                  ),
                ),
                if (sizeBytes != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    BidiText.isolateLtr(formatUploadFileSize(sizeBytes)),
                    textAlign: TextAlign.start,
                    textDirection: TextDirection.ltr,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          IconButton(
            tooltip: AppLocalizations.of(context).atsRemoveFile,
            icon: Icon(Icons.close, size: 20, color: colors.error),
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }
}

/// "OR" separator between the upload and paste options.
class OrDivider extends StatelessWidget {
  const OrDivider({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.sirati;
    return Row(
      children: [
        Expanded(child: Divider(thickness: 0.5, color: colors.separator)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: PageSurface.fillOf(context),
              borderRadius: BorderRadius.circular(AppRadius.capsule),
            ),
            child: Text(
              AppLocalizations.of(context).atsOr,
              style: TextStyle(fontSize: 12, color: colors.textSecondary),
            ),
          ),
        ),
        Expanded(child: Divider(thickness: 0.5, color: colors.separator)),
      ],
    );
  }
}
