import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sirati/core/network/api_exception.dart';
import 'package:sirati/core/routing/app_routes.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/document_vault/data/vault_api_service.dart';
import 'package:sirati/features/document_vault/domain/vault_models.dart';
import 'package:sirati/features/document_vault/presentation/create_folder_sheet.dart';
import 'package:sirati/features/document_vault/presentation/vault_folder_screen.dart';
import 'package:sirati/shared/premium/premium_feature.dart';
import 'package:sirati/shared/premium/premium_ui.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/theme/vault_folder_palette.dart';
import 'package:sirati/shared/widgets/app_snack_bar.dart';
import 'package:sirati/shared/widgets/components/app_dialog.dart';
import 'package:sirati/shared/widgets/components/premium_gold_rosette.dart';
import 'package:sirati/shared/widgets/icons/icon_3d.dart';
import 'package:sirati/shared/widgets/motion.dart';
import 'package:sirati/shared/widgets/sirati_refresh_indicator.dart';

enum _FolderSort { defaultOrder, name, mostFiles }

/// Sirati Document Vault («مخزن الملفات»):
/// Pinned, undeletable «سيرتي الذاتية» system folder + customizable Pro folders.
class DocumentVaultScreen extends ConsumerStatefulWidget {
  const DocumentVaultScreen({super.key});

  static const systemFolderKey = ValueKey('vault-system-folder-my-cvs');
  static const createFolderButtonKey = ValueKey('vault-create-folder-button');
  static const frozenBannerKey = ValueKey('vault-frozen-retention-banner');

  @override
  ConsumerState<DocumentVaultScreen> createState() =>
      _DocumentVaultScreenState();
}

class _DocumentVaultScreenState extends ConsumerState<DocumentVaultScreen> {
  VaultOverview? _overview;
  bool _loading = true;
  Object? _error;
  _FolderSort _sort = _FolderSort.defaultOrder;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load({bool showSpinner = false}) async {
    if (showSpinner && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final overview = await ref.read(vaultApiServiceProvider).getOverview();
      if (!mounted) return;
      setState(() {
        _overview = overview;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<void> _openUpgrade() async {
    final unlocked =
        await openPremium(context, feature: PremiumFeature.general);
    if (unlocked && mounted) {
      await _load();
    }
  }

  Future<void> _createFolder() async {
    final overview = _overview;
    if (overview == null) return;
    if (!overview.accessPolicy.canWrite) {
      final unlocked =
          await PremiumPromptSheet.show(context, PremiumFeature.general);
      if (unlocked && mounted) await _load();
      return;
    }

    final result = await CreateFolderSheet.show(context);
    if (result == null || !mounted) return;

    try {
      await ref.read(vaultApiServiceProvider).createFolder(
            name: result.name,
            icon: result.icon,
            color: result.color,
          );
      if (!mounted) return;
      await _load();
    } catch (error) {
      if (!mounted) return;
      if (PremiumPromptSheet.handle(context, error, onUnlocked: _load)) return;
      _reportError(error);
    }
  }

  Future<void> _editFolder(VaultFolder folder) async {
    final folderId = folder.id;
    if (folderId == null || folder.isSystem) return;
    final overview = _overview;
    if (overview != null && !overview.accessPolicy.canWrite) {
      final unlocked =
          await PremiumPromptSheet.show(context, PremiumFeature.general);
      if (unlocked && mounted) await _load();
      return;
    }

    final result = await CreateFolderSheet.show(context, initialFolder: folder);
    if (result == null || !mounted) return;

    try {
      await ref.read(vaultApiServiceProvider).updateFolder(
            folderId,
            name: result.name,
            icon: result.icon,
            color: result.color,
          );
      if (!mounted) return;
      await _load();
    } catch (error) {
      if (!mounted) return;
      if (PremiumPromptSheet.handle(context, error, onUnlocked: _load)) return;
      _reportError(error);
    }
  }

  Future<void> _deleteFolder(VaultFolder folder) async {
    final folderId = folder.id;
    if (folderId == null || folder.isSystem) return;
    final english = AppLocale.isEnglish(context);
    final confirmed = await showSiratiSheetDialog<bool>(
      context: context,
      title: english ? 'Delete Folder?' : 'حذف المجلد؟',
      body: english
          ? 'This will permanently delete "${folder.name}" and all files inside it.'
          : 'سيتم حذف المجلد «${folder.name}» وجميع الملفات بداخله نهائياً.',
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
      await ref.read(vaultApiServiceProvider).deleteFolder(folderId);
      if (!mounted) return;
      await _load();
    } catch (error) {
      if (!mounted) return;
      _reportError(error);
    }
  }

  void _openSystemFolder() {
    unawaited(() async {
      await Navigator.of(context).pushNamed(AppRoutes.savedCvsFolder);
      if (mounted) await _load();
    }());
  }

  void _openCustomFolder(VaultFolder folder) {
    final overview = _overview;
    if (overview == null || folder.id == null) return;
    unawaited(() async {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => VaultFolderScreen(
            folder: folder,
            accessPolicy: overview.accessPolicy,
            daysUntilAutoDelete: overview.daysUntilAutoDelete,
          ),
        ),
      );
      if (mounted) await _load();
    }());
  }

  void _cycleSort() {
    setState(() {
      _sort = switch (_sort) {
        _FolderSort.defaultOrder => _FolderSort.name,
        _FolderSort.name => _FolderSort.mostFiles,
        _FolderSort.mostFiles => _FolderSort.defaultOrder,
      };
    });
  }

  List<VaultFolder> _sortedCustomFolders(List<VaultFolder> folders) {
    final copy = List<VaultFolder>.from(folders);
    switch (_sort) {
      case _FolderSort.defaultOrder:
        return copy;
      case _FolderSort.name:
        copy.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
        return copy;
      case _FolderSort.mostFiles:
        copy.sort((a, b) => b.filesCount.compareTo(a.filesCount));
        return copy;
    }
  }

  void _reportError(Object error) {
    if (error is ApiException) {
      AppSnackBar.fromException(context, error);
    } else {
      final english = AppLocale.isEnglish(context);
      AppSnackBar.error(
        context,
        english ? 'Something went wrong. Please try again.' : 'حدث خطأ، حاول مرة أخرى.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final english = AppLocale.isEnglish(context);

    return Scaffold(
      backgroundColor: c.pageBackground,
      appBar: AppBar(
        title: Text(english ? 'Document Vault' : 'مخزن الملفات'),
        centerTitle: true,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator.adaptive())
          : _error != null && _overview == null
              ? _ErrorView(
                  english: english,
                  onRetry: () => _load(showSpinner: true),
                )
              : _buildBody(context, _overview!, english),
    );
  }

  Widget _buildBody(
    BuildContext context,
    VaultOverview overview,
    bool english,
  ) {
    final c = context.sirati;
    final customFolders = _sortedCustomFolders(overview.folders);
    final allFolders = [overview.systemFolder, ...customFolders];

    return LayoutBuilder(
      builder: (context, constraints) {
        final gutter = AppSpacing.pageGutter(constraints.maxWidth);
        final columns = constraints.maxWidth >= 780 ? 3 : 2;

        return SiratiRefreshIndicator(
          onRefresh: _load,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  gutter,
                  AppSpacing.md,
                  gutter,
                  AppSpacing.xl,
                ),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    _VaultHeroBanner(
                      overview: overview,
                      english: english,
                      onUpgrade: _openUpgrade,
                    ),
                    if (overview.accessPolicy == VaultAccessPolicy.frozen) ...[
                      const SizedBox(height: AppSpacing.md),
                      _FrozenRetentionBanner(
                        key: DocumentVaultScreen.frozenBannerKey,
                        daysRemaining: overview.daysUntilAutoDelete,
                        english: english,
                        onRenew: _openUpgrade,
                      ),
                    ],
                    const SizedBox(height: AppSpacing.md),
                    PressScale(
                      child: FilledButton.icon(
                        key: DocumentVaultScreen.createFolderButtonKey,
                        onPressed: () {
                          if (!MotionSettings.reduce(context)) {
                            unawaited(HapticFeedback.selectionClick());
                          }
                          unawaited(_createFolder());
                        },
                        icon: const Icon(Icons.create_new_folder_outlined),
                        label: Text(
                          english ? 'Create New Folder' : 'إنشاء مجلد جديد',
                        ),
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
                            english ? 'My Folders' : 'مجلداتي',
                            style: AppTypography.of(
                              context,
                              AppTypography.titleLg,
                              color: c.textPrimary,
                            ),
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: _cycleSort,
                          icon: const Icon(Icons.sort_rounded, size: 18),
                          label: Text(_sortLabel(english)),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: c.textPrimary,
                            minimumSize: const Size(0, 40),
                            side: BorderSide(color: c.border),
                            shape: const StadiumBorder(),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ]),
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(gutter, 0, gutter, AppSpacing.xxl),
                sliver: SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    mainAxisSpacing: AppSpacing.sm,
                    crossAxisSpacing: AppSpacing.sm,
                    childAspectRatio: 1.08,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final folder = allFolders[index];
                      return _VaultFolderCard(
                        key: folder.isSystem
                            ? DocumentVaultScreen.systemFolderKey
                            : ValueKey('vault-folder-${folder.id}'),
                        folder: folder,
                        staggerIndex: index,
                        english: english,
                        accessPolicy: overview.accessPolicy,
                        onTap: folder.isSystem
                            ? _openSystemFolder
                            : () => _openCustomFolder(folder),
                        onEdit: folder.isSystem
                            ? null
                            : () => unawaited(_editFolder(folder)),
                        onDelete: folder.isSystem
                            ? null
                            : () => unawaited(_deleteFolder(folder)),
                      );
                    },
                    childCount: allFolders.length,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  String _sortLabel(bool english) => switch (_sort) {
        _FolderSort.defaultOrder => english ? 'Sort' : 'ترتيب',
        _FolderSort.name => english ? 'A-Z' : 'أبجدي',
        _FolderSort.mostFiles => english ? 'Most files' : 'الأكثر ملفات',
      };
}

class _VaultHeroBanner extends StatelessWidget {
  const _VaultHeroBanner({
    required this.overview,
    required this.english,
    required this.onUpgrade,
  });

  final VaultOverview overview;
  final bool english;
  final VoidCallback onUpgrade;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final usedMb = (overview.usedBytes / (1024 * 1024)).toStringAsFixed(1);
    final quotaMb = (overview.quotaBytes / (1024 * 1024)).round();

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: c.cardFill,
        borderRadius: AppRadius.cardAll,
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon3d(
                SiratiIcon3d.vaultCabinet,
                size: 66,
                ambientGlow: c.primary,
                fallback: Icons.inventory_2_outlined,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      english ? 'Document Vault' : 'مخزن الملفات',
                      style: AppTypography.of(
                        context,
                        AppTypography.titleMd,
                        color: c.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      english
                          ? 'Keep your CVs, certificates, and career files organized.'
                          : 'خزن جميع ملفاتك وشهاداتك المهمة هنا بأمان.',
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
          const SizedBox(height: AppSpacing.md),
          if (overview.accessPolicy == VaultAccessPolicy.pro) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  english
                      ? '$usedMb MB of $quotaMb MB used'
                      : 'المستخدم $usedMb MB من $quotaMb MB',
                  style: AppTypography.of(
                    context,
                    AppTypography.labelMd,
                    color: c.textSecondary,
                  ),
                ),
                Text(
                  english
                      ? '${overview.filesCount}/${overview.maxFiles} files'
                      : '${overview.filesCount}/${overview.maxFiles} ملف',
                  style: AppTypography.of(
                    context,
                    AppTypography.labelSm,
                    color: c.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: overview.usedFraction,
                minHeight: 7,
                backgroundColor: c.surfaceLow,
                valueColor: AlwaysStoppedAnimation<Color>(c.primary),
              ),
            ),
          ] else if (overview.accessPolicy == VaultAccessPolicy.free) ...[
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm + 4,
                vertical: AppSpacing.sm,
              ),
              decoration: BoxDecoration(
                color: c.surfaceLow,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  const PremiumGoldRosette(size: 28, animateSheen: false),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      english
                          ? 'Premium feature: 150 MB private storage & document scanner'
                          : 'ميزة سيرتي المميز: تخزين 150 MB وماسح مستندات',
                      style: AppTypography.of(
                        context,
                        AppTypography.labelMd,
                        color: c.textPrimary,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: onUpgrade,
                    child: Text(english ? 'Upgrade' : 'اشترك'),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _FrozenRetentionBanner extends StatelessWidget {
  const _FrozenRetentionBanner({
    super.key,
    required this.daysRemaining,
    required this.english,
    required this.onRenew,
  });

  final int? daysRemaining;
  final bool english;
  final VoidCallback onRenew;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final daysText = daysRemaining != null
        ? (english
            ? 'Files are safely kept for $daysRemaining more days before auto-deletion.'
            : 'ملفاتك محفوظة لمدة $daysRemaining يوماً إضافياً قبل الحذف التلقائي.')
        : (english
            ? 'Files are kept for 1 year after subscription ends before auto-deletion.'
            : 'تُحفظ ملفاتك لمدة سنة كاملة بعد انتهاء الاشتراك قبل الحذف التلقائي.');

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: c.warningLight,
        borderRadius: AppRadius.cardAll,
        border: Border.all(color: c.warning),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.lock_clock_outlined, color: c.warning, size: 22),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  english ? 'Vault Paused (Subscription Ended)' : 'المخزن مجمّد (انتهى الاشتراك)',
                  style: AppTypography.of(
                    context,
                    AppTypography.titleSm,
                    color: c.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '$daysText ${english ? "Renew Premium to download or upload files." : "جدّد الاشتراك للتحميل أو إضافة ملفات جديدة."}',
            style: AppTypography.of(
              context,
              AppTypography.bodySm,
              color: c.textSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton(
              onPressed: onRenew,
              style: FilledButton.styleFrom(
                backgroundColor: c.primary,
                foregroundColor: c.onPrimary,
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                shape: const StadiumBorder(),
              ),
              child: Text(english ? 'Renew Premium' : 'جدّد الاشتراك'),
            ),
          ),
        ],
      ),
    );
  }
}

class _VaultFolderCard extends StatelessWidget {
  const _VaultFolderCard({
    super.key,
    required this.folder,
    required this.staggerIndex,
    required this.english,
    required this.accessPolicy,
    required this.onTap,
    this.onEdit,
    this.onDelete,
  });

  final VaultFolder folder;
  final int staggerIndex;
  final bool english;
  final VaultAccessPolicy accessPolicy;
  final VoidCallback onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final isDark = c.surface.computeLuminance() < 0.5;
    final palette = VaultFolderPalette.colorsFor(folder.color, isDark: isDark);

    return PressScale(
      child: Material(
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    folder.isSystem
                        ? Icon3d(
                            SiratiIcon3d.myCvsFolder,
                            size: 56,
                            ambientGlow: palette.fg,
                            delay: Duration(
                                milliseconds: (staggerIndex % 6) * 60),
                            fallback: Icons.description_outlined,
                          )
                        : Icon3d(
                            SiratiIcon3d.forVaultIconKey(folder.icon),
                            size: 52,
                            tintColor: palette.fg,
                            ambientGlow: palette.fg,
                            delay: Duration(
                                milliseconds: (staggerIndex % 6) * 60),
                            fallback: VaultFolder.iconDataFor(folder.icon),
                          ),
                    const Spacer(),
                    if (folder.isSystem)
                      Tooltip(
                        message: english ? 'Pinned system folder' : 'مجلد أساسي ثابت',
                        child: Icon(
                          Icons.push_pin_outlined,
                          size: 18,
                          color: c.textSecondary,
                        ),
                      )
                    else
                      PopupMenuButton<String>(
                        key: ValueKey('vault-folder-menu-${folder.id}'),
                        padding: EdgeInsets.zero,
                        icon: Icon(
                          Icons.more_vert_rounded,
                          size: 20,
                          color: c.textSecondary,
                        ),
                        onSelected: (value) {
                          if (value == 'edit') onEdit?.call();
                          if (value == 'delete') onDelete?.call();
                        },
                        itemBuilder: (_) => [
                          PopupMenuItem(
                            value: 'edit',
                            child: Text(english ? 'Edit folder' : 'تعديل المجلد'),
                          ),
                          if (accessPolicy.canDelete)
                            PopupMenuItem(
                              value: 'delete',
                              child: Text(
                                english ? 'Delete folder' : 'حذف المجلد',
                                style: TextStyle(color: c.error),
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
                const Spacer(),
                Text(
                  folder.localizedName(english: english),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.of(
                    context,
                    AppTypography.titleSm,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(
                      Icons.description_outlined,
                      size: 14,
                      color: c.textSecondary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _filesCountLabel(folder.filesCount, english),
                      style: AppTypography.of(
                        context,
                        AppTypography.bodySm,
                        color: c.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _filesCountLabel(int count, bool english) {
    if (english) return count == 1 ? '1 file' : '$count files';
    if (count == 0) return 'لا توجد ملفات';
    if (count == 1) return 'ملف واحد';
    if (count == 2) return 'ملفان';
    if (count <= 10) return '$count ملفات';
    return '$count ملف';
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.english, required this.onRetry});

  final bool english;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off_outlined, size: 42, color: c.textSecondary),
            const SizedBox(height: AppSpacing.md),
            Text(
              english ? 'Could not load Document Vault' : 'تعذّر تحميل مخزن الملفات',
              textAlign: TextAlign.center,
              style: AppTypography.of(context, AppTypography.titleMd),
            ),
            const SizedBox(height: AppSpacing.md),
            FilledButton(
              onPressed: onRetry,
              child: Text(english ? 'Retry' : 'إعادة المحاولة'),
            ),
          ],
        ),
      ),
    );
  }
}
