import 'package:flutter/material.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/widgets/components/app_dialog.dart';

enum WizardExitAction { cancel, discard, saveDraft }

/// Edit mode: confirm throwing away unsaved edits. Returns true to discard.
Future<bool> confirmDiscardEdits(BuildContext context) {
  final l10n = AppLocalizations.of(context);
  return showSiratiSheetDialog<bool>(
    context: context,
    title: l10n.cvDiscardChangesTitle,
    body: l10n.cvDiscardChangesBody,
    actions: [
      SiratiDialogAction(
        label: l10n.cancel,
        value: false,
        tone: SiratiDialogActionTone.neutral,
      ),
      SiratiDialogAction(
        label: l10n.cvDiscard,
        value: true,
        tone: SiratiDialogActionTone.destructive,
      ),
    ],
  ).then((value) => value ?? false);
}

/// Create mode: save a local draft, discard, or stay.
Future<WizardExitAction> askSaveDraft(BuildContext context) {
  final l10n = AppLocalizations.of(context);
  return showSiratiSheetDialog<WizardExitAction>(
    context: context,
    title: l10n.cvSaveProgressTitle,
    body: l10n.cvSaveProgressBody,
    stackedActions: true,
    actions: [
      SiratiDialogAction(
        label: l10n.cvSaveDraft,
        value: WizardExitAction.saveDraft,
        tone: SiratiDialogActionTone.primary,
      ),
      SiratiDialogAction(
        label: l10n.cvDiscard,
        value: WizardExitAction.discard,
        tone: SiratiDialogActionTone.destructive,
      ),
      SiratiDialogAction(
        label: l10n.cancel,
        value: WizardExitAction.cancel,
        tone: SiratiDialogActionTone.neutral,
      ),
    ],
  ).then((value) => value ?? WizardExitAction.cancel);
}
