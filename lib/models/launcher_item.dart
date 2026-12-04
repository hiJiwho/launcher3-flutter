import 'package:material_ui/material_ui.dart';

/// AOSP Launcher3 Favorites constants mirrored on the Dart side.
abstract final class AospFavorites {
  static const int itemTypeApplication = 0;
  static const int itemTypeFolder = 2;
  static const int itemTypeAppWidget = 4;
  static const int itemTypeCustomAppWidget = 5;
  static const int itemTypeDeepShortcut = 6;

  static const int containerDesktop = -100;
  static const int containerHotseat = -101;
}

/// Logical item categories rendered by Flutter widgets.
enum LauncherItemType {
  app,
  folder,
  webWidget,
  webShortcut,
}

/// Identifies which runtime is executing the verbatim AOSP Java/Kotlin engine.
enum EngineBackend {
  androidJava('AOSP Engine · Android Java'),
  jvmStdio('AOSP Engine · JVM'),
  standaloneFallback('Standalone Preview');

  const EngineBackend(this.label);
  final String label;
}

/// Represents a Launcher3 ItemInfo / FolderInfo synchronized with the Java engine.
class LauncherItem {
  const LauncherItem({
    required this.id,
    required this.title,
    required this.itemType,
    this.container = AospFavorites.containerDesktop,
    this.screenId = 0,
    this.cellX = 0,
    this.cellY = 0,
    this.spanX = 1,
    this.spanY = 1,
    this.minSpanX = 1,
    this.minSpanY = 1,
    this.rank = 0,
    this.packageName,
    this.url,
    this.iconBase64,
    this.iconData,
    this.colorValue = 0xFF4285F4,
    this.badgeCount = 0,
    this.folderItems = const [],
    this.previewItemIds = const [],
    this.folderCountX = 2,
    this.folderCountY = 2,
  });

  final int id;
  final String title;
  final int itemType;
  final int container;
  final int screenId;
  final int cellX;
  final int cellY;
  final int spanX;
  final int spanY;
  final int minSpanX;
  final int minSpanY;
  final int rank;
  final String? packageName;
  final String? url;
  final String? iconBase64;
  final IconData? iconData;
  final int colorValue;

  /// Placeholder for future Android NotificationListenerService badge counts.
  final int badgeCount;

  final List<LauncherItem> folderItems;
  final List<int> previewItemIds;
  final int folderCountX;
  final int folderCountY;

  LauncherItemType get type {
    switch (itemType) {
      case AospFavorites.itemTypeApplication:
        return LauncherItemType.app;
      case AospFavorites.itemTypeFolder:
        return LauncherItemType.folder;
      case AospFavorites.itemTypeAppWidget:
      case AospFavorites.itemTypeCustomAppWidget:
        return LauncherItemType.webWidget;
      case AospFavorites.itemTypeDeepShortcut:
      default:
        return LauncherItemType.webShortcut;
    }
  }

  Color get accentColor => Color(colorValue);

  IconData get resolvedIcon {
    if (iconData != null) {
      return iconData!;
    }
    switch (type) {
      case LauncherItemType.app:
        return Icons.android;
      case LauncherItemType.folder:
        return Icons.folder_rounded;
      case LauncherItemType.webWidget:
        return Icons.widgets_rounded;
      case LauncherItemType.webShortcut:
        return Icons.public_rounded;
    }
  }

  factory LauncherItem.fromJson(Map<String, dynamic> json) {
    final rawChildren = json['folderItems'] as List<dynamic>? ?? const [];
    final rawPreview = json['previewItemIds'] as List<dynamic>? ?? const [];
    return LauncherItem(
      id: (json['id'] as num?)?.toInt() ?? -1,
      title: (json['title'] as String?) ?? '',
      itemType:
          (json['itemType'] as num?)?.toInt() ?? AospFavorites.itemTypeDeepShortcut,
      container: (json['container'] as num?)?.toInt() ??
          AospFavorites.containerDesktop,
      screenId: (json['screenId'] as num?)?.toInt() ?? 0,
      cellX: (json['cellX'] as num?)?.toInt() ?? 0,
      cellY: (json['cellY'] as num?)?.toInt() ?? 0,
      spanX: (json['spanX'] as num?)?.toInt() ?? 1,
      spanY: (json['spanY'] as num?)?.toInt() ?? 1,
      minSpanX: (json['minSpanX'] as num?)?.toInt() ?? 1,
      minSpanY: (json['minSpanY'] as num?)?.toInt() ?? 1,
      rank: (json['rank'] as num?)?.toInt() ?? 0,
      packageName: json['packageName'] as String?,
      url: json['url'] as String?,
      iconBase64: json['iconBase64'] as String?,
      colorValue: (json['colorValue'] as num?)?.toInt() ?? 0xFF4285F4,
      badgeCount: (json['badgeCount'] as num?)?.toInt() ?? 0,
      folderItems: rawChildren
          .map((e) => LauncherItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      previewItemIds: rawPreview.map((e) => (e as num).toInt()).toList(),
      folderCountX: (json['folderCountX'] as num?)?.toInt() ?? 2,
      folderCountY: (json['folderCountY'] as num?)?.toInt() ?? 2,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'itemType': itemType,
      'container': container,
      'screenId': screenId,
      'cellX': cellX,
      'cellY': cellY,
      'spanX': spanX,
      'spanY': spanY,
      'minSpanX': minSpanX,
      'minSpanY': minSpanY,
      'rank': rank,
      'packageName': packageName,
      'url': url,
      'iconBase64': iconBase64,
      'colorValue': colorValue,
      'badgeCount': badgeCount,
    };
  }

  LauncherItem copyWith({
    int? id,
    String? title,
    int? itemType,
    int? container,
    int? screenId,
    int? cellX,
    int? cellY,
    int? spanX,
    int? spanY,
    int? minSpanX,
    int? minSpanY,
    int? rank,
    String? packageName,
    String? url,
    String? iconBase64,
    IconData? iconData,
    int? colorValue,
    int? badgeCount,
    List<LauncherItem>? folderItems,
    List<int>? previewItemIds,
    int? folderCountX,
    int? folderCountY,
  }) {
    return LauncherItem(
      id: id ?? this.id,
      title: title ?? this.title,
      itemType: itemType ?? this.itemType,
      container: container ?? this.container,
      screenId: screenId ?? this.screenId,
      cellX: cellX ?? this.cellX,
      cellY: cellY ?? this.cellY,
      spanX: spanX ?? this.spanX,
      spanY: spanY ?? this.spanY,
      minSpanX: minSpanX ?? this.minSpanX,
      minSpanY: minSpanY ?? this.minSpanY,
      rank: rank ?? this.rank,
      packageName: packageName ?? this.packageName,
      url: url ?? this.url,
      iconBase64: iconBase64 ?? this.iconBase64,
      iconData: iconData ?? this.iconData,
      colorValue: colorValue ?? this.colorValue,
      badgeCount: badgeCount ?? this.badgeCount,
      folderItems: folderItems ?? this.folderItems,
      previewItemIds: previewItemIds ?? this.previewItemIds,
      folderCountX: folderCountX ?? this.folderCountX,
      folderCountY: folderCountY ?? this.folderCountY,
    );
  }
}

/// Snapshot returned by the AOSP Java/Kotlin engine.
class EngineWorkspaceState {
  const EngineWorkspaceState({
    required this.countX,
    required this.countY,
    required this.cellWidth,
    required this.cellHeight,
    required this.screenOrder,
    required this.items,
    required this.hotseatItems,
    required this.backend,
  });

  final int countX;
  final int countY;
  final int cellWidth;
  final int cellHeight;
  final List<int> screenOrder;
  final List<LauncherItem> items;
  final List<LauncherItem> hotseatItems;
  final EngineBackend backend;

  factory EngineWorkspaceState.fromJson(
    Map<String, dynamic> json,
    EngineBackend backend,
  ) {
    final rawScreens = json['screenOrder'] as List<dynamic>? ?? const [0];
    final rawItems = json['items'] as List<dynamic>? ?? const [];
    final rawHotseat = json['hotseatItems'] as List<dynamic>? ?? const [];

    return EngineWorkspaceState(
      countX: (json['countX'] as num?)?.toInt() ?? 4,
      countY: (json['countY'] as num?)?.toInt() ?? 5,
      cellWidth: (json['cellWidth'] as num?)?.toInt() ?? 96,
      cellHeight: (json['cellHeight'] as num?)?.toInt() ?? 110,
      screenOrder: rawScreens.map((e) => (e as num).toInt()).toList(),
      items: rawItems
          .map((e) => LauncherItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      hotseatItems: rawHotseat
          .map((e) => LauncherItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      backend: backend,
    );
  }

  List<LauncherItem> itemsForScreen(int screenId) {
    return items.where((item) => item.screenId == screenId).toList();
  }
}

/// Placement preview computed by AOSP ReorderAlgorithm during drag hover.
class ReorderPreviewResult {
  const ReorderPreviewResult({
    required this.isSolution,
    this.targetCellX = -1,
    this.targetCellY = -1,
    this.targetSpanX = 1,
    this.targetSpanY = 1,
    this.placements = const {},
  });

  final bool isSolution;
  final int targetCellX;
  final int targetCellY;
  final int targetSpanX;
  final int targetSpanY;
  final Map<int, ({int cellX, int cellY, int spanX, int spanY})> placements;

  factory ReorderPreviewResult.fromJson(Map<String, dynamic> json) {
    final isSol = (json['isSolution'] as bool?) ?? false;
    if (!isSol) {
      return const ReorderPreviewResult(isSolution: false);
    }
    final map = <int, ({int cellX, int cellY, int spanX, int spanY})>{};
    final rawList = json['placements'] as List<dynamic>? ?? const [];
    for (final entry in rawList) {
      final m = Map<String, dynamic>.from(entry as Map);
      final id = (m['id'] as num).toInt();
      map[id] = (
        cellX: (m['cellX'] as num).toInt(),
        cellY: (m['cellY'] as num).toInt(),
        spanX: (m['spanX'] as num).toInt(),
        spanY: (m['spanY'] as num).toInt(),
      );
    }
    return ReorderPreviewResult(
      isSolution: true,
      targetCellX: (json['targetCellX'] as num?)?.toInt() ?? 0,
      targetCellY: (json['targetCellY'] as num?)?.toInt() ?? 0,
      targetSpanX: (json['targetSpanX'] as num?)?.toInt() ?? 1,
      targetSpanY: (json['targetSpanY'] as num?)?.toInt() ?? 1,
      placements: map,
    );
  }
}
