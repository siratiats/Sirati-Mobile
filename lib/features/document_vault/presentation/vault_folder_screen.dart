import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:share_plus/share_plus.dart';
import 'package:sirati/core/network/api_exception.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/document_vault/application/document_scanner_service.dart';
import 'package:sirati/features/document_vault/data/vault_api_service.dart';
import 'package:sirati/features/document_vault/domain/vault_models.dart';
import 'package:sirati/features/document_vault/domain/vault_share_name.dart';
import 'package:sirati/features/document_vault/presentation/create_folder_sheet.dart';
import 'package:sirati/shared/premium/premium_feature.dart';
import 'package:sirati/shared/premium/premium_ui.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/theme/vault_folder_palette.dart';
import 'package:sirati/shared/widgets/app_snack_bar.dart';
import 'package:sirati/shared/widgets/components/app_dialog.dart';
import 'package:sirati/shared/widgets/components/app_sheet.dart';
import 'package:sirati/shared/widgets/icons/icon_3d.dart';
import 'package:sirati/shared/widgets/motion.dart';
import 'package:sirati/shared/widgets/sirati_refresh_indicator.dart';

/// Injectable OS share-sheet launcher for Document Vault files (overridden in
/// widget tests to assert filename/bytes/gate invariants without native channels).
typedef VaultShareFiles = Future<void> Function(
  List<XFile> files, {
  required List<String> fileNameOverrides,
  String? subject,
  Rect? sharePositionOrigin,
});

Future<void> _systemVaultShare(
  List<XFile> files, {
  required List<String> fileNameOverrides,
  String? subject,
  Rect? sharePositionOrigin,
}) =>
    Share.shareXFiles(
      files,
      fileNameOverrides: fileNameOverrides,
      subject: subject,
      sharePositionOrigin: sharePositionOrigin,
    );

final vaultShareProvider = Provider<VaultShareFiles>((_) => _systemVaultShare);

/// Inside a custom Document Vault folder:
/// list files, add via camera document scanner (PDF) or device picker,
/// download/share (Pro-gated), rename (Pro-gated), or delete (Pro & Frozen).
class VaultFolderScreen extends ConsumerStatefulWidget {
  const VaultFolderScreen({
    super.key,
    required this.folder,
    required this.accessPolicy,
    this.daysUntilAutoDelete,
  });

  final VaultFolder folder;
  final VaultAccessPolicy accessPolicy;
  final int? daysUntilAutoDelete;

  static const addFileButtonKey = ValueKey('vault-add-file-button');

  @override
  ConsumerState<VaultFolderScreen> createState() => _VaultFolderScreenState();
}

class _VaultFolderScreenState extends ConsumerState<VaultFolderScreen> {
  late VaultFolder _folder;
  late VaultAccessPolicy _accessPolicy;
  List<VaultFile> _files = const [];
  bool _loading = true;
  bool _busy = false;
  String _sort = 'newest';
  final _scanner = CameraDocumentScanner();

  @override
  void initState() {
    super.initState();
    _folder = widget.folder;
    _accessPolicy = widget.accessPolicy;
    unawaited(_loadFiles());
  }

  Future<void> _loadFiles() async {
    final folderId = _folder.id;
    if (folderId == null) return;
    try {
      final result = await ref
          .read(vaultApiServiceProvider)
          .listFiles(folderId, sort: _sort);
      if (!mounted) return;
      setState(() {
        _files = result.files;
        if (result.canUseVault) {
          _accessPolicy = VaultAccessPolicy.pro;
        }
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      _reportError(error);
    }
  }

  Future<void> _openAddFileSheet() async {
    if (!_accessPolicy.canWrite) {
      final unlocked =
          await PremiumPromptSheet.show(context, PremiumFeature.general);
      if (unlocked && mounted) await _loadFiles();
      return;
    }

    final english = AppLocale.isEnglish(context);
    final choice = await showGlassBottomSheet<String>(
      context: context,
      builder: (sheetContext) => _AddFileSheet(english: english),
    );
    if (!mounted || choice == null) return;

    if (choice == 'scan') {
      await _scanDocumentAndUpload();
    } else if (choice == 'device') {
      await _pickDeviceFileAndUpload();
    }
  }

  Future<void> _scanDocumentAndUpload() async {
    final english = AppLocale.isEnglish(context);
    final pages = <Uint8List>[];

    while (mounted) {
      final captured = await _scanner.capturePage(fromGallery: false);
      if (captured == null) {
        if (pages.isEmpty) return;
        break;
      }
      pages.add(captured);
      if (!mounted) return;

      final addMore = await showSiratiSheetDialog<bool>(
        context: context,
        title: english
            ? 'Scanned ${pages.length} page(s)'
            : 'تم مسح ${pages.length} صفحة',
        body: english
            ? 'Would you like to scan another page into this PDF?'
            : 'هل تريد مسح صفحة إضافية ودمجها في نفس ملف الـ PDF؟',
        actions: [
          SiratiDialogAction<bool>(
            label: english ? 'Save as PDF' : 'حفظ كـ PDF',
            value: false,
            tone: SiratiDialogActionTone.primary,
          ),
          SiratiDialogAction<bool>(
            label: english ? 'Add Page' : 'إضافة صفحة',
            value: true,
            tone: SiratiDialogActionTone.neutral,
          ),
        ],
      );
      if (addMore != true) break;
    }

    if (pages.isEmpty || !mounted) return;

    final name = await _promptFileName(
      initial: english ? 'Scanned Document' : 'مستند ممسوح ضوئياً',
    );
    if (name == null || !mounted) return;

    setState(() => _busy = true);
    try {
      final pdfBytes = await _scanner.scanToPdf(pageImages: pages);
      if (pdfBytes == null || !mounted) return;

      if (pdfBytes.length > 10 * 1024 * 1024) {
        AppSnackBar.warning(
          context,
          english
              ? 'Scanned PDF exceeds 10 MB limit. Try fewer pages.'
              : 'حجم الملف يتجاوز 10 MB. جرّب عدداً أقل من الصفحات.',
        );
        return;
      }

      final multipart = http.MultipartFile.fromBytes(
        'file',
        pdfBytes,
        filename: '${name.trim()}.pdf',
      );
      await ref.read(vaultApiServiceProvider).uploadFile(
            folderId: _folder.id!,
            file: multipart,
            displayName: name.trim(),
            source: 'scan',
          );
      if (!mounted) return;
      AppSnackBar.success(
        context,
        english ? 'Document saved to vault' : 'تم حفظ المستند في المخزن',
      );
      await _loadFiles();
    } catch (error) {
      if (!mounted) return;
      if (PremiumPromptSheet.handle(context, error, onUnlocked: _loadFiles)) {
        return;
      }
      _reportError(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickDeviceFileAndUpload() async {
    final english = AppLocale.isEnglish(context);
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png', 'webp', 'docx'],
      withData: kIsWeb,
    );
    if (result == null || result.files.isEmpty || !mounted) return;
    final picked = result.files.single;

    if (picked.size > 10 * 1024 * 1024) {
      AppSnackBar.warning(
        context,
        english ? 'Maximum file size is 10 MB.' : 'الحد الأقصى لحجم الملف هو 10 MB.',
      );
      return;
    }

    setState(() => _busy = true);
    try {
      final http.MultipartFile multipart;
      if (picked.bytes != null) {
        multipart = http.MultipartFile.fromBytes(
          'file',
          picked.bytes!,
          filename: picked.name,
        );
      } else if (picked.path != null) {
        multipart = await http.MultipartFile.fromPath(
          'file',
          picked.path!,
          filename: picked.name,
        );
      } else {
        return;
      }

      final baseName = picked.name.contains('.')
          ? picked.name.substring(0, picked.name.lastIndexOf('.'))
          : picked.name;

      await ref.read(vaultApiServiceProvider).uploadFile(
            folderId: _folder.id!,
            file: multipart,
            displayName: baseName,
            source: 'upload',
          );
      if (!mounted) return;
      AppSnackBar.success(
        context,
        english ? 'File uploaded successfully' : 'تم رفع الملف بنجاح',
      );
      await _loadFiles();
    } catch (error) {
      if (!mounted) return;
      if (PremiumPromptSheet.handle(context, error, onUnlocked: _loadFiles)) {
        return;
      }
      _reportError(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Rect _anchorRectFor(BuildContext anchorContext) {
    final renderObject = anchorContext.findRenderObject();
    if (renderObject is RenderBox &&
        renderObject.hasSize &&
        !renderObject.size.isEmpty) {
      return renderObject.localToGlobal(Offset.zero) & renderObject.size;
    }
    final size = MediaQuery.sizeOf(context);
    return Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: 1,
      height: 1,
    );
  }

  Future<void> _downloadAndShare(
    VaultFile file, {
    required BuildContext anchorContext,
  }) async {
    if (_busy) return;
    if (!_accessPolicy.canDownload) {
      final unlocked =
          await PremiumPromptSheet.show(context, PremiumFeature.download);
      if (unlocked && mounted) await _loadFiles();
      return;
    }

    // Capture the tapped row's rect BEFORE any async gap so iPadOS popovers
    // point accurately to the tapped row.
    final origin = _anchorRectFor(anchorContext);

    setState(() => _busy = true);
    try {
      final bytes =
          await ref.read(vaultApiServiceProvider).downloadFileBytes(file.id);
      if (!mounted) return;
      if (!isValidVaultDownloadBytes(bytes, extension: file.extension)) {
        final english = AppLocale.isEnglish(context);
        AppSnackBar.error(
          context,
          english
              ? 'Could not open this file. Please try again.'
              : 'تعذّر فتح هذا الملف، حاول مرة أخرى.',
        );
        return;
      }

      final filename = vaultShareFilename(file);
      await ref.read(vaultShareProvider)(
        [
          XFile.fromData(
            bytes,
            mimeType: file.mimeType,
            name: filename,
          ),
        ],
        fileNameOverrides: [filename],
        subject: file.displayName,
        sharePositionOrigin: origin,
      );
    } catch (error) {
      if (!mounted) return;
      if (PremiumPromptSheet.handle(context, error, onUnlocked: _loadFiles)) {
        return;
      }
      _reportError(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _renameFile(VaultFile file) async {
    if (!_accessPolicy.canWrite) {
      final unlocked =
          await PremiumPromptSheet.show(context, PremiumFeature.general);
      if (unlocked && mounted) await _loadFiles();
      return;
    }

    final newName = await _promptFileName(initial: file.displayName);
    if (newName == null || newName.trim().isEmpty || !mounted) return;

    try {
      await ref
          .read(vaultApiServiceProvider)
          .renameFile(file.id, newName.trim());
      if (!mounted) return;
      await _loadFiles();
    } catch (error) {
      if (!mounted) return;
      if (PremiumPromptSheet.handle(context, error, onUnlocked: _loadFiles)) {
        return;
      }
      _reportError(error);
    }
  }

  Future<void> _deleteFile(VaultFile file) async {
    final english = AppLocale.isEnglish(context);
    final confirmed = await showSiratiSheetDialog<bool>(
      context: context,
      title: english ? 'Delete File?' : 'حذف الملف؟',
      body: english
          ? 'Permanently delete "${file.displayName}"?'
          : 'هل تريد حذف «${file.displayName}» نهائياً؟',
      actions: [
        SiratiDialogAction<bool>(
          label: english ? 'Cancel' : 'إلغاء',
          value: false,
          tone: SiratiDialogActionTone.neutral,
        ),
        SiratiDialogAction<bool>(
          label: english ? 'Delete' : 'حذف',
          value: true,
          tone: SiratiDialogActionTone.destructive,
        ),
      ],
    );
    if (confirmed != true || !mounted) return;

    try {
      await ref.read(vaultApiServiceProvider).deleteFile(file.id);
      if (!mounted) return;
      await _loadFiles();
    } catch (error) {
      if (!mounted) return;
      _reportError(error);
    }
  }

  Future<void> _editThisFolder() async {
    if (!_accessPolicy.canWrite) {
      final unlocked =
          await PremiumPromptSheet.show(context, PremiumFeature.general);
      if (unlocked && mounted) await _loadFiles();
      return;
    }
    final result =
        await CreateFolderSheet.show(context, initialFolder: _folder);
    if (result == null || !mounted) return;

    try {
      final updated = await ref.read(vaultApiServiceProvider).updateFolder(
            _folder.id!,
            name: result.name,
            icon: result.icon,
            color: result.color,
          );
      if (!mounted) return;
      setState(() => _folder = updated);
    } catch (error) {
      if (!mounted) return;
      _reportError(error);
    }
  }

  Future<String?> _promptFileName({required String initial}) async {
    final english = AppLocale.isEnglish(context);
    final controller = TextEditingController(text: initial);
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(english ? 'File Name' : 'اسم الملف'),
        content: TextField(
          controller: controller,
          maxLength: 120,
          autofocus: true,
          decoration: InputDecoration(
            hintText: english ? 'Enter file name' : 'أدخل اسم الملف',
            counterText: '',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(english ? 'Cancel' : 'إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
            child: Text(english ? 'Save' : 'حفظ'),
          ),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  void _cycleSort() {
    setState(() {
      _sort = switch (_sort) {
        'newest' => 'name',
        'name' => 'size',
        _ => 'newest',
      };
    });
    unawaited(_loadFiles());
  }

  void _reportError(Object error) {
    if (error is ApiException) {
      AppSnackBar.fromException(context, error);
    } else {
      final english = AppLocale.isEnglish(context);
      AppSnackBar.error(
        context,
        english ? 'Something went wrong.' : 'حدث خطأ، حاول مرة أخرى.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final isDark = c.surface.computeLuminance() < 0.5;
    final english = AppLocale.isEnglish(context);
    final palette = VaultFolderPalette.colorsFor(_folder.color, isDark: isDark);

    return Scaffold(
      backgroundColor: c.pageBackground,
      appBar: AppBar(
        title: Text(_folder.name),
        centerTitle: true,
        actions: [
          IconButton(
            onPressed: _editThisFolder,
            icon: const Icon(Icons.edit_outlined),
            tooltip: english ? 'Edit folder' : 'تعديل المجلد',
          ),
        ],
      ),
      body: Stack(
        children: [
          SiratiRefreshIndicator(
            onRefresh: _loadFiles,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.xxl,
              ),
              children: [
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: c.cardFill,
                    borderRadius: AppRadius.cardAll,
                    border: Border.all(color: c.border),
                  ),
                  child: Row(
                    children: [
                      Icon3d(
                        SiratiIcon3d.forVaultIconKey(_folder.icon),
                        size: 54,
                        tintColor: palette.fg,
                        ambientGlow: palette.fg,
                        fallback: VaultFolder.iconDataFor(_folder.icon),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _folder.name,
                              style: AppTypography.of(
                                context,
                                AppTypography.titleMd,
                                color: c.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              english
                                  ? '${_files.length} files stored securely'
                                  : '${_files.length} ملف محفوظ بأمان',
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
                const SizedBox(height: AppSpacing.md),
                PressScale(
                  child: FilledButton.icon(
                    key: VaultFolderScreen.addFileButtonKey,
                    onPressed: _busy
                        ? null
                        : () {
                            if (!MotionSettings.reduce(context)) {
                              unawaited(HapticFeedback.selectionClick());
                            }
                            unawaited(_openAddFileSheet());
                          },
                    icon: const Icon(Icons.add_rounded),
                    label: Text(english ? 'Add File' : 'إضافة ملف'),
                    style: FilledButton.styleFrom(
                      backgroundColor: c.primary,
                      foregroundColor: c.onPrimary,
                      minimumSize: const Size(double.infinity, 52),
                      shape: const StadiumBorder(),
                      textStyle:
                          AppTypography.of(context, AppTypography.labelLg),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        english
                            ? 'Files (${_files.length})'
                            : 'الملفات (${_files.length})',
                        style: AppTypography.of(
                          context,
                          AppTypography.titleMd,
                          color: c.textPrimary,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: _cycleSort,
                      icon: const Icon(Icons.sort_rounded),
                      tooltip: english ? 'Sort files' : 'ترتيب الملفات',
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: AppSpacing.xl),
                    child: Center(child: CircularProgressIndicator.adaptive()),
                  )
                else if (_files.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    decoration: BoxDecoration(
                      color: c.cardFill,
                      borderRadius: AppRadius.cardAll,
                      border: Border.all(color: c.border),
                    ),
                    child: Column(
                      children: [
                        Icon(
                          Icons.folder_open_outlined,
                          size: 40,
                          color: c.textSecondary,
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          english
                              ? 'No files in this folder yet'
                              : 'لا توجد ملفات في هذا المجلد بعد',
                          textAlign: TextAlign.center,
                          style: AppTypography.of(
                            context,
                            AppTypography.titleSm,
                            color: c.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          english
                              ? 'Scan a document with your camera or upload from your device.'
                              : 'امسح مستنداً بالكاميرا أو أضف ملفاً من جهازك.',
                          textAlign: TextAlign.center,
                          style: AppTypography.of(
                            context,
                            AppTypography.bodySm,
                            color: c.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  for (final file in _files) ...[
                    Builder(
                      builder: (rowContext) => _VaultFileRow(
                        file: file,
                        english: english,
                        accessPolicy: _accessPolicy,
                        onTap: () => unawaited(
                          _downloadAndShare(file, anchorContext: rowContext),
                        ),
                        onRename: () => unawaited(_renameFile(file)),
                        onDelete: () => unawaited(_deleteFile(file)),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
              ],
            ),
          ),
          if (_busy)
            const Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: LinearProgressIndicator(minHeight: 3),
            ),
        ],
      ),
    );
  }
}

class _VaultFileRow extends StatelessWidget {
  const _VaultFileRow({
    required this.file,
    required this.english,
    required this.accessPolicy,
    required this.onTap,
    required this.onRename,
    required this.onDelete,
  });

  final VaultFile file;
  final bool english;
  final VaultAccessPolicy accessPolicy;
  final VoidCallback onTap;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ext = file.extension.toUpperCase();
    final colorKey = switch (file.extension.toLowerCase()) {
      'pdf' => 'rose',
      'docx' => 'blue',
      _ => 'teal',
    };
    final palette = VaultFolderPalette.colorsFor(colorKey, isDark: isDark);

    return Material(
      color: c.cardFill,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.cardAll,
        side: BorderSide(color: c.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: palette.bg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Center(
                  child: Text(
                    ext.length > 4 ? ext.substring(0, 4) : ext,
                    style: AppTypography.of(
                      context,
                      AppTypography.labelSm,
                      color: palette.fg,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      file.displayName,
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
                      '${file.formattedSize} · $ext${file.source == 'scan' ? (english ? ' · Scanned' : ' · ممسوح') : ''}',
                      style: AppTypography.of(
                        context,
                        AppTypography.bodySm,
                        color: c.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                icon: Icon(Icons.more_vert_rounded, color: c.textSecondary),
                onSelected: (value) {
                  if (value == 'download') onTap();
                  if (value == 'rename') onRename();
                  if (value == 'delete') onDelete();
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'download',
                    child: Text(english ? 'Download / Share' : 'تحميل / مشاركة'),
                  ),
                  PopupMenuItem(
                    value: 'rename',
                    child: Text(english ? 'Rename' : 'إعادة تسمية'),
                  ),
                  if (accessPolicy.canDelete)
                    PopupMenuItem(
                      value: 'delete',
                      child: Text(
                        english ? 'Delete' : 'حذف',
                        style: TextStyle(color: c.error),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddFileSheet extends StatelessWidget {
  const _AddFileSheet({required this.english});

  final bool english;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final teal = VaultFolderPalette.colorsFor('teal', isDark: isDark);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              english ? 'Add File' : 'إضافة ملف',
              textAlign: TextAlign.center,
              style: AppTypography.of(
                context,
                AppTypography.titleLg,
                color: c.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            _SheetOptionTile(
              key: const ValueKey('vault-option-scan'),
              icon: Icons.document_scanner_outlined,
              palette: teal,
              title: english ? 'Scan Document' : 'سكان لملف من التطبيق',
              subtitle: english
                  ? 'Capture with camera and convert to PDF'
                  : 'مسح المستند بالكاميرا وتحويله إلى ملف PDF',
              onTap: () => Navigator.of(context).pop('scan'),
            ),
            const SizedBox(height: AppSpacing.sm),
            _SheetOptionTile(
              key: const ValueKey('vault-option-device'),
              icon: Icons.folder_outlined,
              palette: teal,
              title: english ? 'Add File from Device' : 'إضافة ملف من الجهاز',
              subtitle: english
                  ? 'Pick PDF, image, or Word file (up to 10 MB)'
                  : 'اختيار ملف من ملفات جهازك (PDF، صور، DOCX)',
              onTap: () => Navigator.of(context).pop('device'),
            ),
            const SizedBox(height: AppSpacing.md),
            OutlinedButton(
              onPressed: () => Navigator.of(context).pop(),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(double.infinity, 48),
                shape: const StadiumBorder(),
                side: BorderSide(color: c.border),
              ),
              child: Text(english ? 'Cancel' : 'إلغاء'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SheetOptionTile extends StatelessWidget {
  const _SheetOptionTile({
    super.key,
    required this.icon,
    required this.palette,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final ({Color bg, Color fg}) palette;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    return Material(
      color: c.surfaceLow,
      borderRadius: AppRadius.cardAll,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: palette.bg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: palette.fg, size: 22),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppTypography.of(
                        context,
                        AppTypography.titleSm,
                        color: c.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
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
      ),
    );
  }
}
