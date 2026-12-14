import 'package:flutter/material.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/document_vault/domain/vault_models.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/theme/vault_folder_palette.dart';
import 'package:sirati/shared/widgets/components/app_sheet.dart';
import 'package:sirati/shared/widgets/icons/icon_3d.dart';
import 'package:sirati/shared/widgets/motion.dart';

class FolderFormResult {
  const FolderFormResult({
    required this.name,
    required this.icon,
    required this.color,
  });

  final String name;
  final String icon;
  final String color;
}

/// Modal bottom sheet to create or edit a Document Vault folder
/// (name, icon, and color swatch with live preview).
class CreateFolderSheet extends StatefulWidget {
  const CreateFolderSheet({
    super.key,
    this.initialFolder,
  });

  final VaultFolder? initialFolder;

  static Future<FolderFormResult?> show(
    BuildContext context, {
    VaultFolder? initialFolder,
  }) {
    return showGlassBottomSheet<FolderFormResult>(
      context: context,
      isScrollControlled: true,
      builder: (_) => CreateFolderSheet(initialFolder: initialFolder),
    );
  }

  @override
  State<CreateFolderSheet> createState() => _CreateFolderSheetState();
}

class _CreateFolderSheetState extends State<CreateFolderSheet> {
  late final TextEditingController _nameController;
  late String _selectedIcon;
  late String _selectedColor;
  String? _errorText;

  bool get _isEditing => widget.initialFolder != null;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: widget.initialFolder?.name ?? '',
    );
    _selectedIcon = widget.initialFolder?.icon ?? 'folder';
    _selectedColor = widget.initialFolder?.color ?? 'teal';
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _submit() {
    final trimmed = _nameController.text.trim();
    final english = AppLocale.isEnglish(context);
    if (trimmed.isEmpty) {
      setState(() {
        _errorText = english
            ? 'Please enter a folder name'
            : 'الرجاء إدخال اسم المجلد';
      });
      return;
    }
    Navigator.of(context).pop(
      FolderFormResult(
        name: trimmed,
        icon: _selectedIcon,
        color: _selectedColor,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final isDark = c.surface.computeLuminance() < 0.5;
    final english = AppLocale.isEnglish(context);
    final previewPalette =
        VaultFolderPalette.colorsFor(_selectedColor, isDark: isDark);
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.xs,
          AppSpacing.lg,
          AppSpacing.lg + keyboardInset,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Icon3d(
                SiratiIcon3d.forVaultIconKey(_selectedIcon),
                size: 76,
                tintColor: previewPalette.fg,
                ambientGlow: previewPalette.fg,
                motionTrigger: '$_selectedIcon-$_selectedColor',
                fallback: VaultFolder.iconDataFor(_selectedIcon),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              _isEditing
                  ? (english ? 'Edit Folder' : 'تعديل المجلد')
                  : (english ? 'Create New Folder' : 'إنشاء مجلد جديد'),
              textAlign: TextAlign.center,
              style: AppTypography.of(
                context,
                AppTypography.titleLg,
                color: c.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              english
                  ? 'Organize and keep your important career files safe'
                  : 'أنشئ مجلداً لتنظيم وحفظ ملفاتك بسهولة',
              textAlign: TextAlign.center,
              style: AppTypography.of(
                context,
                AppTypography.bodySm,
                color: c.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              english ? 'Folder Name' : 'اسم المجلد',
              style: AppTypography.of(
                context,
                AppTypography.labelLg,
                color: c.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            TextField(
              key: const ValueKey('vault-folder-name-field'),
              controller: _nameController,
              maxLength: 80,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              onChanged: (_) {
                if (_errorText != null) setState(() => _errorText = null);
              },
              decoration: InputDecoration(
                hintText: english ? 'e.g. Certificates' : 'مثال: الشهادات، الدورات',
                errorText: _errorText,
                counterText: '',
                prefixIcon: Icon(
                  VaultFolder.iconDataFor(_selectedIcon),
                  color: previewPalette.fg,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              english ? 'Choose Color' : 'اختر اللون',
              style: AppTypography.of(
                context,
                AppTypography.labelLg,
                color: c.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final colorKey in VaultFolder.availableColors)
                  _ColorSwatch(
                    colorKey: colorKey,
                    selected: _selectedColor == colorKey,
                    isDark: isDark,
                    onTap: () => setState(() => _selectedColor = colorKey),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              english ? 'Choose Icon' : 'اختر الأيقونة',
              style: AppTypography.of(
                context,
                AppTypography.labelLg,
                color: c.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final iconKey in VaultFolder.availableIcons)
                  _IconChoice(
                    iconKey: iconKey,
                    selected: _selectedIcon == iconKey,
                    previewPalette: previewPalette,
                    onTap: () => setState(() => _selectedIcon = iconKey),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.xl),
            PressScale(
              child: FilledButton(
                key: const ValueKey('vault-folder-submit'),
                onPressed: _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: c.primary,
                  foregroundColor: c.onPrimary,
                  minimumSize: const Size(double.infinity, 52),
                  shape: const StadiumBorder(),
                  textStyle: AppTypography.of(context, AppTypography.labelLg),
                ),
                child: Text(
                  _isEditing
                      ? (english ? 'Save Changes' : 'حفظ التغييرات')
                      : (english ? 'Create Folder' : 'إنشاء المجلد'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ColorSwatch extends StatelessWidget {
  const _ColorSwatch({
    required this.colorKey,
    required this.selected,
    required this.isDark,
    required this.onTap,
  });

  final String colorKey;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final palette = VaultFolderPalette.colorsFor(colorKey, isDark: isDark);
    return Semantics(
      button: true,
      selected: selected,
      label: colorKey,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 44,
          height: 44,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? c.textPrimary : c.border,
              width: selected ? 2.2 : 1,
            ),
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: palette.fg,
              shape: BoxShape.circle,
            ),
            child: selected
                ? Icon(Icons.check_rounded, size: 18, color: palette.bg)
                : null,
          ),
        ),
      ),
    );
  }
}

class _IconChoice extends StatelessWidget {
  const _IconChoice({
    required this.iconKey,
    required this.selected,
    required this.previewPalette,
    required this.onTap,
  });

  final String iconKey;
  final bool selected;
  final ({Color bg, Color fg}) previewPalette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    return Semantics(
      button: true,
      selected: selected,
      label: iconKey,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: selected ? previewPalette.bg : c.surfaceLow,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? previewPalette.fg : c.border,
              width: selected ? 1.8 : 1,
            ),
          ),
          child: Icon(
            VaultFolder.iconDataFor(iconKey),
            size: 22,
            color: selected ? previewPalette.fg : c.textSecondary,
          ),
        ),
      ),
    );
  }
}
