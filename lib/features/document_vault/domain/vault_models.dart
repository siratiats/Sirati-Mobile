import 'package:flutter/material.dart';

/// Unified access policy for Document Vault controls.
enum VaultAccessPolicy {
  /// Active Pro subscription: full create, upload, scan, rename, download, delete.
  pro,

  /// Expired Pro subscription within 365-day retention window:
  /// download/upload/create/rename locked (`402`), manual delete allowed.
  frozen,

  /// Never subscribed: vault writes & downloads locked (`402`); pinned My CVs
  /// system folder remains accessible per standard CV rules.
  free;

  bool get canWrite => this == pro;
  bool get canDownload => this == pro;
  bool get canDelete => this == pro || this == frozen;

  static VaultAccessPolicy fromServer(String? raw) => switch (raw) {
        'pro' => pro,
        'frozen' => frozen,
        _ => free,
      };
}

class VaultFolder {
  const VaultFolder({
    required this.id,
    required this.isSystem,
    required this.systemKey,
    required this.name,
    required this.nameAr,
    required this.nameEn,
    required this.icon,
    required this.color,
    required this.filesCount,
    required this.sortOrder,
  });

  final int? id;
  final bool isSystem;
  final String? systemKey;
  final String name;
  final String? nameAr;
  final String? nameEn;
  final String icon;
  final String color;
  final int filesCount;
  final int sortOrder;

  String localizedName({required bool english}) {
    if (isSystem) {
      return english ? (nameEn ?? 'My CVs') : (nameAr ?? 'سيرتي الذاتية');
    }
    return name;
  }

  factory VaultFolder.fromJson(Map<String, dynamic> json) {
    final isSys = json['is_system'] == true;
    return VaultFolder(
      id: json['id'] is int ? json['id'] as int : int.tryParse('${json['id']}'),
      isSystem: isSys,
      systemKey: json['system_key']?.toString(),
      name: (json['name'] ?? json['name_ar'] ?? '').toString(),
      nameAr: json['name_ar']?.toString(),
      nameEn: json['name_en']?.toString(),
      icon: (json['icon'] ?? 'folder').toString(),
      color: (json['color'] ?? 'teal').toString(),
      filesCount: (json['files_count'] as num?)?.toInt() ?? 0,
      sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
    );
  }

  static IconData iconDataFor(String key) => switch (key) {
        'certificate' => Icons.workspace_premium_outlined,
        'graduation' => Icons.school_outlined,
        'briefcase' => Icons.work_outline_rounded,
        'id_card' => Icons.badge_outlined,
        'trophy' => Icons.emoji_events_outlined,
        'document' => Icons.description_outlined,
        'star' => Icons.star_outline_rounded,
        'layers' => Icons.layers_outlined,
        _ => Icons.folder_outlined,
      };

  static const availableIcons = <String>[
    'folder',
    'certificate',
    'graduation',
    'briefcase',
    'id_card',
    'trophy',
    'document',
    'star',
    'layers',
  ];

  static const availableColors = <String>[
    'teal',
    'green',
    'blue',
    'purple',
    'amber',
    'rose',
    'slate',
  ];
}

class VaultFile {
  const VaultFile({
    required this.id,
    required this.folderId,
    required this.displayName,
    required this.originalFilename,
    required this.mimeType,
    required this.extension,
    required this.sizeBytes,
    required this.source,
    this.createdAt,
  });

  final int id;
  final int folderId;
  final String displayName;
  final String originalFilename;
  final String mimeType;
  final String extension;
  final int sizeBytes;
  final String source;
  final DateTime? createdAt;

  String get formattedSize {
    if (sizeBytes < 1024) return '$sizeBytes B';
    if (sizeBytes < 1024 * 1024) {
      return '${(sizeBytes / 1024).toStringAsFixed(0)} KB';
    }
    return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  factory VaultFile.fromJson(Map<String, dynamic> json) => VaultFile(
        id: (json['id'] as num).toInt(),
        folderId: (json['folder_id'] as num).toInt(),
        displayName: (json['display_name'] ?? '').toString(),
        originalFilename: (json['original_filename'] ?? '').toString(),
        mimeType: (json['mime_type'] ?? 'application/octet-stream').toString(),
        extension: (json['extension'] ?? 'pdf').toString(),
        sizeBytes: (json['size_bytes'] as num?)?.toInt() ?? 0,
        source: (json['source'] ?? 'upload').toString(),
        createdAt: json['created_at'] is String
            ? DateTime.tryParse(json['created_at'] as String)
            : null,
      );
}

class VaultOverview {
  const VaultOverview({
    required this.accessPolicy,
    required this.usedBytes,
    required this.quotaBytes,
    required this.maxFileBytes,
    required this.filesCount,
    required this.maxFiles,
    required this.foldersCount,
    required this.maxFolders,
    required this.retentionDays,
    required this.systemFolder,
    required this.folders,
    this.frozenSince,
    this.deleteAfter,
  });

  final VaultAccessPolicy accessPolicy;
  final int usedBytes;
  final int quotaBytes;
  final int maxFileBytes;
  final int filesCount;
  final int maxFiles;
  final int foldersCount;
  final int maxFolders;
  final int retentionDays;
  final VaultFolder systemFolder;
  final List<VaultFolder> folders;
  final DateTime? frozenSince;
  final DateTime? deleteAfter;

  double get usedFraction =>
      quotaBytes <= 0 ? 0 : (usedBytes / quotaBytes).clamp(0.0, 1.0);

  int? get daysUntilAutoDelete {
    final target = deleteAfter;
    if (target == null) return null;
    final diff = target.difference(DateTime.now().toUtc()).inDays;
    return diff < 0 ? 0 : diff;
  }

  factory VaultOverview.fromJson(Map<String, dynamic> json) {
    final sysRaw = json['system_folder'];
    final foldersRaw = json['folders'];
    return VaultOverview(
      accessPolicy: VaultAccessPolicy.fromServer(json['access_state']?.toString()),
      usedBytes: (json['used_bytes'] as num?)?.toInt() ?? 0,
      quotaBytes: (json['quota_bytes'] as num?)?.toInt() ?? 150 * 1024 * 1024,
      maxFileBytes: (json['max_file_bytes'] as num?)?.toInt() ?? 10 * 1024 * 1024,
      filesCount: (json['files_count'] as num?)?.toInt() ?? 0,
      maxFiles: (json['max_files'] as num?)?.toInt() ?? 100,
      foldersCount: (json['folders_count'] as num?)?.toInt() ?? 0,
      maxFolders: (json['max_folders'] as num?)?.toInt() ?? 20,
      retentionDays: (json['retention_days'] as num?)?.toInt() ?? 365,
      frozenSince: json['frozen_since'] is String
          ? DateTime.tryParse(json['frozen_since'] as String)
          : null,
      deleteAfter: json['delete_after'] is String
          ? DateTime.tryParse(json['delete_after'] as String)
          : null,
      systemFolder: sysRaw is Map<String, dynamic>
          ? VaultFolder.fromJson(sysRaw)
          : const VaultFolder(
              id: null,
              isSystem: true,
              systemKey: 'my_cvs',
              name: 'سيرتي الذاتية',
              nameAr: 'سيرتي الذاتية',
              nameEn: 'My CVs',
              icon: 'document',
              color: 'teal',
              filesCount: 0,
              sortOrder: -1,
            ),
      folders: foldersRaw is List
          ? foldersRaw
              .whereType<Map<String, dynamic>>()
              .map(VaultFolder.fromJson)
              .toList()
          : const [],
    );
  }
}
