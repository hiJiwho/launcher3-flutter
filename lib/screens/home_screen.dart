import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/launcher_item.dart';
import '../models/launcher_preferences.dart';
import '../services/launcher_engine_client.dart';
import '../services/platform_launcher_service.dart';
import '../theme/aosp_theme.dart';
import '../widgets/all_apps_drawer.dart';
import '../widgets/aosp_popups.dart';
import '../widgets/aosp_wallpaper.dart';
import '../widgets/drop_target_bar.dart';
import '../widgets/folder_dialog.dart';
import '../widgets/launcher_icon.dart';
import '../widgets/web_widget_card.dart';
import '../widgets/widgets_picker_sheet.dart';
import '../widgets/workspace_grid.dart';
import 'home_settings_screen.dart';

/// Authentic AOSP Launcher3 screen hierarchy (`res/layout/launcher.xml`):
/// Wallpaper -> Workspace PageView (`CellLayout`) -> `PageIndicatorDots` ->
/// Hotseat -> QSB Search Pill -> `DropTargetBar` overlay ->
/// `ScrimView` + `AllAppsDrawer` / `WidgetsPickerSheet`.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.launcherService,
    this.engineClient,
    this.initialSettings = const LauncherVisualSettings(),
    this.initialPreferences = const LauncherPreferences(),
    this.fixedClock,
  });

  final PlatformLauncherService? launcherService;
  final LauncherEngineClient? engineClient;
  final LauncherVisualSettings initialSettings;
  final LauncherPreferences initialPreferences;
  final DateTime? fixedClock;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with TickerProviderStateMixin {
  late final PlatformLauncherService _service;
  late final LauncherEngineClient _engine;
  late final PageController _pageController;
  late final AnimationController _allAppsController;
  late final AnimationController _widgetsSheetController;

  late LauncherVisualSettings _settings;
  late LauncherPreferences _preferences;
  EngineWorkspaceState? _workspaceState;
  List<LauncherItem> _installedApps = [];
  int _currentPageIndex = 0;

  // Workspace internal drag state
  int? _activeDraggedId;
  int? _resizingItemId;
  ReorderPreviewResult? _previewResult;
  DateTime _lastPreviewAt = DateTime.fromMillisecondsSinceEpoch(0);

  // External drag-to-Home state (from All Apps or Widgets Picker)
  LauncherItem? _externalDragItem;
  Offset? _externalDragPos;
  ({int cellX, int cellY, int spanX, int spanY})? _externalHoverCell;
  int? _externalHoverTargetId;
  bool _externalHoverCancel = false;
  bool _externalHoverAppInfo = false;

  bool _allAppsAutoFocusSearch = false;
  double _homeVerticalDragDelta = 0.0;

  final Map<int, GlobalKey> _gridKeys = {};
  final GlobalKey _removeTargetKey = GlobalKey();
  final GlobalKey _appInfoTargetKey = GlobalKey();

  late DateTime _now;
  Timer? _clockTimer;

  @override
  void initState() {
    super.initState();
    _service = widget.launcherService ?? PlatformLauncherService();
    _engine = widget.engineClient ?? LauncherEngineClient();
    _pageController = PageController();
    _allAppsController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
      reverseDuration: const Duration(milliseconds: 180),
    );
    _widgetsSheetController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
      reverseDuration: const Duration(milliseconds: 180),
    );
    _settings = widget.initialSettings;
    _preferences = widget.initialPreferences;
    _now = widget.fixedClock ?? DateTime.now();
    if (widget.fixedClock == null) {
      _clockTimer = Timer.periodic(const Duration(seconds: 30), (_) {
        if (mounted) {
          setState(() => _now = DateTime.now());
        }
      });
    }
    _bootstrap();
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _pageController.dispose();
    _allAppsController.dispose();
    _widgetsSheetController.dispose();
    if (widget.engineClient == null) {
      _engine.dispose();
    }
    super.dispose();
  }

  Future<void> _bootstrap() async {
    final state = await _engine.connect();
    final apps = await _service.getInstalledApps();
    final sortedApps = await _sortAppsWithAospComparator(apps);
    if (!mounted) return;
    final gridOption =
        LauncherGridOption.fromDimensions(state.countX, state.countY);
    setState(() {
      _workspaceState = state;
      _installedApps = sortedApps;
      _preferences = _preferences.copyWith(gridOption: gridOption);
      _settings = _settings.copyWith(
        gridColumns: state.countX,
        gridRows: state.countY,
      );
    });
  }

  Future<List<LauncherItem>> _sortAppsWithAospComparator(
    List<LauncherItem> apps,
  ) async {
    if (apps.length <= 1) return apps;
    try {
      final sortedLabels =
          await _engine.sortLabels(apps.map((a) => a.title).toList());
      final byTitle = <String, List<LauncherItem>>{};
      for (final app in apps) {
        byTitle.putIfAbsent(app.title, () => []).add(app);
      }
      final result = <LauncherItem>[];
      for (final label in sortedLabels) {
        final bucket = byTitle[label];
        if (bucket != null && bucket.isNotEmpty) {
          result.add(bucket.removeAt(0));
        }
      }
      for (final leftover in byTitle.values) {
        result.addAll(leftover);
      }
      return result;
    } catch (_) {
      return apps;
    }
  }

  int get _activeScreenId {
    final screens = _workspaceState?.screenOrder ?? const [0];
    if (_currentPageIndex >= 0 && _currentPageIndex < screens.length) {
      return screens[_currentPageIndex];
    }
    return screens.first;
  }

  bool get _isDragging =>
      _activeDraggedId != null || _externalDragItem != null;

  LauncherItem? get _currentDraggedItem {
    if (_externalDragItem != null) return _externalDragItem;
    if (_activeDraggedId != null) {
      return _workspaceState?.findItemById(_activeDraggedId!);
    }
    return null;
  }

  GlobalKey _gridKeyForScreen(int screenId) {
    return _gridKeys.putIfAbsent(screenId, () => GlobalKey());
  }

  // ---------------------------------------------------------------------------
  // Sheet open / close controls (AOSP All Apps & WidgetsFullSheet)
  // ---------------------------------------------------------------------------

  void _openAllAppsDrawer({bool autoFocusSearch = false}) {
    if (_resizingItemId != null) {
      setState(() => _resizingItemId = null);
    }
    if (_widgetsSheetController.value > 0) {
      _widgetsSheetController.reverse();
    }
    setState(() => _allAppsAutoFocusSearch = autoFocusSearch);
    _allAppsController.forward();
  }

  void _closeAllAppsDrawer() {
    FocusScope.of(context).unfocus();
    _allAppsController.reverse();
  }

  void _openWidgetsPickerSheet() {
    if (_resizingItemId != null) {
      setState(() => _resizingItemId = null);
    }
    if (_allAppsController.value > 0) {
      _allAppsController.reverse();
    }
    _widgetsSheetController.forward();
  }

  void _closeWidgetsPickerSheet() {
    FocusScope.of(context).unfocus();
    _widgetsSheetController.reverse();
  }

  // ---------------------------------------------------------------------------
  // Item interactions: Launch, Folder, App Info, Remove, Resize
  // ---------------------------------------------------------------------------

  Future<void> _handleTapItem(LauncherItem item) async {
    if (_resizingItemId != null) {
      setState(() => _resizingItemId = null);
      return;
    }
    if (item.isFolder) {
      await _openFolderDialog(item);
      return;
    }
    final launched = await _service.launchItem(item);
    if (!mounted || launched) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(item.title),
        duration: const Duration(milliseconds: 1400),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _handleAppInfo(LauncherItem item) async {
    final opened = await _service.openAppInfo(item.packageName);
    if (!mounted || opened) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: _settings.folderBackground,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AospThemeTokens.dialogCornerRadius),
        ),
        title: Row(
          children: [
            LauncherIcon(
              item: item,
              showLabel: false,
              iconSize: 40,
              isDarkSurface: _settings.isDarkSurface,
              onTap: () {},
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                item.title,
                style: TextStyle(
                  color: _settings.onSurface,
                  fontSize: 18,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'App info',
              style: TextStyle(
                color: _settings.primaryColor,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              item.packageName ?? item.url ?? 'com.android.launcher3',
              style: TextStyle(
                color: _settings.onSurfaceVariant,
                fontSize: 13,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _openFolderDialog(LauncherItem folder) async {
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (dialogContext) => FolderDialog(
        folder: folder,
        settings: _settings,
        showNotificationDots: _preferences.notificationDots,
        onLaunchItem: _handleTapItem,
        onRemoveChild: (child) async {
          final next = await _engine.removeItem(child.id);
          if (mounted) {
            setState(() => _workspaceState = next);
          }
        },
        onRenameFolder: (newTitle) async {
          final next = await _engine.renameFolder(
            folderId: folder.id,
            title: newTitle,
          );
          if (mounted) {
            setState(() => _workspaceState = next);
          }
        },
      ),
    );
  }

  Future<void> _removeItem(LauncherItem item) async {
    final next = await _engine.removeItem(item.id);
    if (!mounted) return;
    setState(() {
      _workspaceState = next;
      _activeDraggedId = null;
      _previewResult = null;
      if (_resizingItemId == item.id) {
        _resizingItemId = null;
      }
    });
  }

  Future<void> _resizeWidgetByDelta(
    LauncherItem item,
    int deltaX,
    int deltaY,
  ) async {
    final state = _workspaceState;
    if (state == null) return;
    final nextSpanX = (item.spanX + deltaX).clamp(item.minSpanX, state.countX);
    final nextSpanY = (item.spanY + deltaY).clamp(item.minSpanY, state.countY);
    if (nextSpanX == item.spanX && nextSpanY == item.spanY) {
      return;
    }
    final next = await _engine.resizeItem(
      itemId: item.id,
      spanX: nextSpanX,
      spanY: nextSpanY,
    );
    if (mounted) {
      setState(() => _workspaceState = next);
    }
  }

  // ---------------------------------------------------------------------------
  // Workspace drag-to-reorder & drag-to-folder
  // ---------------------------------------------------------------------------

  Future<void> _handleDragPreview(
    LauncherItem item,
    int screenId,
    int pixelX,
    int pixelY,
  ) async {
    final now = DateTime.now();
    if (now.difference(_lastPreviewAt).inMilliseconds < 40) {
      return;
    }
    _lastPreviewAt = now;
    final preview = await _engine.previewReorder(
      itemId: item.id,
      targetScreenId: screenId,
      pixelX: pixelX,
      pixelY: pixelY,
    );
    if (!mounted || _activeDraggedId != item.id) return;
    setState(() => _previewResult = preview);
  }

  Future<void> _handleDragCommit(
    LauncherItem item,
    int screenId,
    int pixelX,
    int pixelY,
  ) async {
    final next = await _engine.commitReorder(
      itemId: item.id,
      targetScreenId: screenId,
      pixelX: pixelX,
      pixelY: pixelY,
    );
    if (!mounted) return;
    setState(() {
      _workspaceState = next;
      _activeDraggedId = null;
      _previewResult = null;
    });
  }

  Future<void> _handleDropOnItem(
    LauncherItem targetItem,
    LauncherItem draggedItem,
  ) async {
    final next = await _engine.dropOnItem(
      targetItemId: targetItem.id,
      draggedItemId: draggedItem.id,
      title: targetItem.isFolder ? targetItem.title : 'Folder',
    );
    if (!mounted) return;
    setState(() {
      _workspaceState = next;
      _activeDraggedId = null;
      _previewResult = null;
    });
  }

  // ---------------------------------------------------------------------------
  // External Drag-to-Home (All Apps / Widgets Picker -> Workspace cell)
  // Mirrors AOSP Workspace.beginDragShared (ALL_APPS -> SPRING_LOADED).
  // ---------------------------------------------------------------------------

  void _startExternalDrag(LauncherItem item, Offset globalPos) {
    FocusScope.of(context).unfocus();
    // Immediately close All Apps / Widgets sheet (150ms SPRING_LOADED transition)
    _allAppsController.animateBack(
      0.0,
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOutCubic,
    );
    _widgetsSheetController.animateBack(
      0.0,
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOutCubic,
    );

    setState(() {
      _resizingItemId = null;
      _externalDragItem = item;
      _externalDragPos = globalPos;
      _externalHoverCancel = false;
      _externalHoverAppInfo = false;
    });
    _updateExternalDragHover(globalPos);
  }

  bool _isPointInsideKey(GlobalKey key, Offset globalPos) {
    final box = key.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return false;
    final topLeft = box.localToGlobal(Offset.zero);
    final rect = (topLeft & box.size).inflate(12);
    return rect.contains(globalPos);
  }

  void _updateExternalDragHover(Offset globalPos) {
    final dragged = _externalDragItem;
    final state = _workspaceState;
    if (dragged == null || state == null) return;

    final overCancel = _isPointInsideKey(_removeTargetKey, globalPos);
    final overAppInfo =
        !dragged.isWidget && _isPointInsideKey(_appInfoTargetKey, globalPos);

    ({int cellX, int cellY, int spanX, int spanY})? hoverCell;
    int? hoverTargetId;

    if (!overCancel && !overAppInfo) {
      final screenId = _activeScreenId;
      final gridBox =
          _gridKeyForScreen(screenId).currentContext?.findRenderObject()
              as RenderBox?;
      if (gridBox != null && gridBox.hasSize) {
        final local = gridBox.globalToLocal(globalPos);
        final rect = Offset.zero & gridBox.size;
        if (rect.inflate(16).contains(local)) {
          final countX = state.countX;
          final countY = state.countY;
          final spanX = dragged.spanX.clamp(1, countX);
          final spanY = dragged.spanY.clamp(1, countY);
          final cellW = gridBox.size.width / countX;
          final cellH = gridBox.size.height / countY;

          final rawX = (local.dx / cellW).floor().clamp(0, countX - spanX);
          final rawY = (local.dy / cellH).floor().clamp(0, countY - spanY);
          hoverCell = (cellX: rawX, cellY: rawY, spanX: spanX, spanY: spanY);

          // Check if dropping an app directly onto an existing icon or folder
          if (!dragged.isWidget && !dragged.isFolder) {
            for (final candidate in state.itemsForScreen(screenId)) {
              if (candidate.isWidget) continue;
              if (candidate.cellX == rawX && candidate.cellY == rawY) {
                final cx = (candidate.cellX + 0.5) * cellW;
                final cy = (candidate.cellY + 0.5) * cellH;
                if ((local.dx - cx).abs() <= cellW * 0.34 &&
                    (local.dy - cy).abs() <= cellH * 0.34) {
                  hoverTargetId = candidate.id;
                }
                break;
              }
            }
          }
        }
      }
    }

    setState(() {
      _externalDragPos = globalPos;
      _externalHoverCancel = overCancel;
      _externalHoverAppInfo = overAppInfo;
      _externalHoverCell = hoverCell;
      _externalHoverTargetId = hoverTargetId;
    });
  }

  Future<void> _finishExternalDrag(Offset globalPos) async {
    final dragged = _externalDragItem;
    if (dragged == null) return;

    _updateExternalDragHover(globalPos);
    final cancel = _externalHoverCancel;
    final openInfo = _externalHoverAppInfo;
    final targetId = _externalHoverTargetId;
    final cell = _externalHoverCell;
    final screenId = _activeScreenId;

    setState(() {
      _externalDragItem = null;
      _externalDragPos = null;
      _externalHoverCell = null;
      _externalHoverTargetId = null;
      _externalHoverCancel = false;
      _externalHoverAppInfo = false;
    });

    if (cancel) {
      return;
    }
    if (openInfo) {
      await _handleAppInfo(dragged);
      return;
    }

    if (targetId != null) {
      final target = _workspaceState?.findItemById(targetId);
      if (target != null && target.isFolder) {
        final next = await _engine.addToFolder(
          folderId: target.id,
          title: dragged.title,
          packageName: dragged.packageName,
          url: dragged.url,
          iconBase64: dragged.iconBase64,
          itemType: dragged.itemType,
          colorValue: dragged.colorValue,
        );
        if (mounted) setState(() => _workspaceState = next);
        return;
      }
      if (target != null && !target.isWidget) {
        final prevIds =
            (_workspaceState?.items ?? const []).map((e) => e.id).toSet();
        final addedState = await _engine.addItem(
          title: dragged.title,
          itemType: dragged.itemType,
          screenId: screenId,
          packageName: dragged.packageName,
          url: dragged.url,
          iconBase64: dragged.iconBase64,
          colorValue: dragged.colorValue,
        );
        final created = addedState.items
            .where((e) => !prevIds.contains(e.id))
            .fold<LauncherItem?>(
              null,
              (best, item) =>
                  best == null || item.id > best.id ? item : best,
            );
        if (created != null) {
          final folderState = await _engine.dropOnItem(
            targetItemId: target.id,
            draggedItemId: created.id,
            title: 'Folder',
          );
          if (mounted) setState(() => _workspaceState = folderState);
          return;
        }
        if (mounted) setState(() => _workspaceState = addedState);
        return;
      }
    }

    if (cell != null) {
      final next = await _engine.addItemAtCell(
        title: dragged.title,
        itemType: dragged.itemType,
        screenId: screenId,
        cellX: cell.cellX,
        cellY: cell.cellY,
        spanX: cell.spanX,
        spanY: cell.spanY,
        packageName: dragged.packageName,
        url: dragged.url,
        iconBase64: dragged.iconBase64,
        colorValue: dragged.colorValue,
      );
      if (mounted) setState(() => _workspaceState = next);
    }
  }

  void _cancelExternalDrag() {
    if (_externalDragItem == null) return;
    setState(() {
      _externalDragItem = null;
      _externalDragPos = null;
      _externalHoverCell = null;
      _externalHoverTargetId = null;
      _externalHoverCancel = false;
      _externalHoverAppInfo = false;
    });
  }

  // ---------------------------------------------------------------------------
  // Popups & Navigation (OptionsPopupView, PopupContainerWithArrow, Settings)
  // ---------------------------------------------------------------------------

  Future<void> _handleEmptySpaceMenu(Offset globalPos) async {
    if (_resizingItemId != null) {
      setState(() => _resizingItemId = null);
      return;
    }
    final action = await showHomeOptionsPopup(context, globalPos, _settings);
    if (!mounted || action == null) return;
    switch (action) {
      case HomeOptionAction.wallpaperAndStyle:
        _openWallpaperStyleSheet();
      case HomeOptionAction.widgets:
        _openWidgetsPickerSheet();
      case HomeOptionAction.homeSettings:
        _openHomeSettingsScreen();
    }
  }

  Future<void> _handleItemContextMenu(
    LauncherItem item,
    Offset globalPos,
  ) async {
    final action =
        await showItemContextPopup(context, globalPos, item, _settings);
    if (!mounted || action == null) return;
    switch (action) {
      case ItemOptionAction.appInfo:
        await _handleAppInfo(item);
      case ItemOptionAction.resize:
        setState(() => _resizingItemId = item.id);
      case ItemOptionAction.remove:
        await _removeItem(item);
    }
  }

  void _openWallpaperStyleSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => WallpaperStyleSheet(
        settings: _settings,
        onSettingsChanged: (updated) => setState(() => _settings = updated),
      ),
    );
  }

  Future<void> _openHomeSettingsScreen() async {
    final backend = _workspaceState?.backend ?? EngineBackend.standaloneFallback;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (routeContext) => HomeSettingsScreen(
          settings: _settings,
          preferences: _preferences,
          backend: backend,
          onPreferencesChanged: (updated) {
            if (mounted) {
              setState(() => _preferences = updated);
            }
          },
          onGridChanged: (cols, rows) async {
            final hotseatCount = cols >= 5 ? 5 : 4;
            final next = await _engine.initGrid(
              countX: cols,
              countY: rows,
              cellWidth: 96,
              cellHeight: 110,
              hotseatCount: hotseatCount,
            );
            if (!mounted) return;
            setState(() {
              _settings =
                  _settings.copyWith(gridColumns: cols, gridRows: rows);
              _preferences = _preferences.copyWith(
                gridOption: LauncherGridOption.fromDimensions(cols, rows),
              );
              _workspaceState = next;
              if (_currentPageIndex >= next.screenOrder.length) {
                _currentPageIndex = 0;
              }
            });
          },
          onOpenWallpaperStyle: () {
            Navigator.of(routeContext).pop();
            _openWallpaperStyleSheet();
          },
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Build (exact AOSP launcher.xml Z-order)
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final state = _workspaceState;
    final draggedItem = _currentDraggedItem;
    final showAppInfoTarget =
        draggedItem != null && !draggedItem.isWidget && !draggedItem.isFolder;

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerMove: (event) {
        if (_externalDragItem != null) {
          _updateExternalDragHover(event.position);
        }
      },
      onPointerUp: (event) {
        if (_externalDragItem != null) {
          _finishExternalDrag(event.position);
        }
      },
      onPointerCancel: (_) {
        if (_externalDragItem != null) {
          _cancelExternalDrag();
        }
      },
      child: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            // 1. Full-bleed AOSP Material You Wallpaper
            AospWallpaper(preset: _settings.wallpaper),

            // 2. Centered responsive AOSP Home Launcher column
            SafeArea(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onVerticalDragStart: (_) {
                  _homeVerticalDragDelta = 0.0;
                },
                onVerticalDragUpdate: (details) {
                  if (_isDragging) return;
                  _homeVerticalDragDelta += details.delta.dy;
                },
                onVerticalDragEnd: (details) {
                  final delta = _homeVerticalDragDelta;
                  _homeVerticalDragDelta = 0.0;
                  if (_isDragging) return;
                  final velocity = details.primaryVelocity ?? 0.0;
                  if (velocity < -260 || delta < -56) {
                    _openAllAppsDrawer();
                  }
                },
                onVerticalDragCancel: () {
                  _homeVerticalDragDelta = 0.0;
                },
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: AospThemeTokens.desktopWorkspaceMaxWidth,
                    ),
                    child: Stack(
                      children: [
                        Column(
                          children: [
                            const SizedBox(height: 12),
                            // Workspace PageView
                            Expanded(
                              child: state == null
                                  ? const Center(
                                      child: CircularProgressIndicator(),
                                    )
                                  : PageView.builder(
                                      controller: _pageController,
                                      onPageChanged: (index) => setState(() {
                                        _currentPageIndex = index;
                                        _resizingItemId = null;
                                      }),
                                      itemCount: state.screenOrder.length,
                                      itemBuilder: (context, index) {
                                        final screenId =
                                            state.screenOrder[index];
                                        final isCurrent =
                                            index == _currentPageIndex;
                                        return Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 4,
                                          ),
                                          child: WorkspaceGrid(
                                            screenId: screenId,
                                            countX: state.countX,
                                            countY: state.countY,
                                            engineCellWidth: state.cellWidth,
                                            engineCellHeight: state.cellHeight,
                                            items:
                                                state.itemsForScreen(screenId),
                                            settings: _settings,
                                            activeDraggedId: _activeDraggedId,
                                            resizingItemId: _resizingItemId,
                                            previewResult: isCurrent
                                                ? _previewResult
                                                : null,
                                            isSpringLoaded: _isDragging,
                                            showNotificationDots:
                                                _preferences.notificationDots,
                                            now: _now,
                                            gridKey:
                                                _gridKeyForScreen(screenId),
                                            externalHoverCell: isCurrent
                                                ? _externalHoverCell
                                                : null,
                                            externalHoverTargetId: isCurrent
                                                ? _externalHoverTargetId
                                                : null,
                                            onTapItem: _handleTapItem,
                                            onItemSecondaryTap:
                                                _handleItemContextMenu,
                                            onResizeDelta: _resizeWidgetByDelta,
                                            onExitResize: () => setState(
                                              () => _resizingItemId = null,
                                            ),
                                            onEmptySpaceMenu:
                                                _handleEmptySpaceMenu,
                                            onDragStart: (item) => setState(() {
                                              _activeDraggedId = item.id;
                                              _resizingItemId = null;
                                              _previewResult = null;
                                            }),
                                            onDragPreview: _handleDragPreview,
                                            onDragCommit: _handleDragCommit,
                                            onDropOnItem: _handleDropOnItem,
                                            onDragEnd: () => setState(() {
                                              _activeDraggedId = null;
                                              _previewResult = null;
                                            }),
                                          ),
                                        );
                                      },
                                    ),
                            ),
                            // PageIndicatorDots (24dp height)
                            _buildPageIndicatorDots(
                              state?.screenOrder.length ?? 1,
                            ),
                            // Hotseat + QSB Search Bar
                            _buildBottomHotseatAndQsb(state),
                          ],
                        ),

                        // 3. AOSP DropTargetBar overlay (top center, hidden until drag)
                        Positioned(
                          top: AospThemeTokens.dropTargetTopMargin,
                          left: 0,
                          right: 0,
                          child: DropTargetBar(
                            visible: _isDragging,
                            isNewDrag: _externalDragItem != null,
                            showAppInfo: showAppInfoTarget,
                            settings: _settings,
                            removeTargetKey: _removeTargetKey,
                            appInfoTargetKey: _appInfoTargetKey,
                            forceRemoveHovered: _externalHoverCancel,
                            forceAppInfoHovered: _externalHoverAppInfo,
                            onRemoveDrop: _removeItem,
                            onAppInfoDrop: (item) {
                              setState(() {
                                _activeDraggedId = null;
                                _previewResult = null;
                              });
                              _handleAppInfo(item);
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // 4. ScrimView + AllAppsDrawer (in root Stack for seamless Drag-to-Home)
            _buildAllAppsOverlay(),

            // 5. ScrimView + WidgetsPickerSheet (in root Stack for seamless Drag-to-Home)
            _buildWidgetsSheetOverlay(),

            // 6. Floating DragView under finger/cursor during external Drag-to-Home
            if (_externalDragItem != null && _externalDragPos != null)
              _buildExternalDragOverlay(
                _externalDragItem!,
                _externalDragPos!,
              ),
          ],
        ),
      ),
    );
  }

  /// Authentic AOSP PageIndicatorDots (`height=24dp`, `6dp` dots, `12dp` gap,
  /// active dot morphs to pill over `150ms`, inactive alpha `0.5`).
  Widget _buildPageIndicatorDots(int pageCount) {
    return SizedBox(
      height: AospThemeTokens.pageIndicatorHeight,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < pageCount; i++)
            GestureDetector(
              onTap: () {
                if (_pageController.hasClients) {
                  _pageController.animateToPage(
                    i,
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                  );
                }
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                curve: Curves.easeOutCubic,
                width: i == _currentPageIndex ? 14 : 6,
                height: 6,
                margin: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(3),
                  color: i == _currentPageIndex
                      ? Colors.white
                      : Colors.white.withValues(alpha: 0.5),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Authentic AOSP Hotseat (`hotseat.xml`, icons only, no box) +
  /// QSB Search Pill (`qsb_default_view.xml`, `48dp` height, `24dp` pill).
  Widget _buildBottomHotseatAndQsb(EngineWorkspaceState? state) {
    final hotseat = (state?.hotseatItems ?? const <LauncherItem>[])
        .take(_preferences.hotseatCount)
        .toList();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Hotseat row (clean circular adaptive icons, zero labels, zero fake buttons)
          SizedBox(
            height: 66,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final item in hotseat)
                  Expanded(
                    child: Center(
                      child: LauncherIcon(
                        item: item,
                        showLabel: false,
                        iconSize: _settings.iconSize,
                        showNotificationDots: _preferences.notificationDots,
                        isDarkSurface: _settings.isDarkSurface,
                        onTap: () => _handleTapItem(item),
                        onSecondaryTap: (details) =>
                            _handleItemContextMenu(item, details.globalPosition),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // Exact AOSP QSB Pill (`qsb_default_view.xml`)
          Material(
            color: _settings.surfaceContainerHigh.withValues(alpha: 0.94),
            borderRadius: BorderRadius.circular(24),
            elevation: 2,
            shadowColor: Colors.black38,
            child: InkWell(
              key: const Key('qsb_search_bar'),
              onTap: () => _openAllAppsDrawer(autoFocusSearch: true),
              borderRadius: BorderRadius.circular(24),
              child: SizedBox(
                height: AospThemeTokens.qsbBarHeight,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Icon(
                        Icons.search_rounded,
                        color: _settings.primaryColor,
                        size: 22,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Search',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: _settings.onSurfaceVariant,
                            fontSize: 16,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.mic_none_rounded,
                        color: _settings.onSurfaceVariant,
                        size: 20,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAllAppsOverlay() {
    final predicted = PlatformLauncherService.defaultPredictedApps();
    return AnimatedBuilder(
      animation: _allAppsController,
      builder: (context, child) {
        final t = CurvedAnimation(
          parent: _allAppsController,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        ).value;
        if (t <= 0.001) return const SizedBox.shrink();

        return Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              onTap: _closeAllAppsDrawer,
              child: Container(
                color: Colors.black.withValues(alpha: 0.42 * t),
              ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: FractionalTranslation(
                translation: Offset(0, 1.0 - t),
                child: FractionallySizedBox(
                  heightFactor: 0.94,
                  widthFactor: 1.0,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: AospThemeTokens.desktopWorkspaceMaxWidth,
                      ),
                      child: AllAppsDrawer(
                        apps: _installedApps,
                        predictedApps: predicted,
                        settings: _settings,
                        showSuggestions: _preferences.suggestionsInAllApps,
                        showNotificationDots: _preferences.notificationDots,
                        autoFocusSearch: _allAppsAutoFocusSearch,
                        onLaunch: (item) {
                          _closeAllAppsDrawer();
                          _handleTapItem(item);
                        },
                        onPinToHome: (item) async {
                          final next = await _engine.addItem(
                            title: item.title,
                            itemType: item.itemType,
                            screenId: _activeScreenId,
                            packageName: item.packageName,
                            url: item.url,
                            iconBase64: item.iconBase64,
                            colorValue: item.colorValue,
                          );
                          if (!mounted) return;
                          setState(() => _workspaceState = next);
                          _closeAllAppsDrawer();
                        },
                        onStartDragToHome: _startExternalDrag,
                        onAppInfo: _handleAppInfo,
                        onClose: _closeAllAppsDrawer,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildWidgetsSheetOverlay() {
    return AnimatedBuilder(
      animation: _widgetsSheetController,
      builder: (context, child) {
        final t = CurvedAnimation(
          parent: _widgetsSheetController,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        ).value;
        if (t <= 0.001) return const SizedBox.shrink();

        return Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              onTap: _closeWidgetsPickerSheet,
              child: Container(
                color: Colors.black.withValues(alpha: 0.45 * t),
              ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: FractionalTranslation(
                translation: Offset(0, 1.0 - t),
                child: FractionallySizedBox(
                  heightFactor: 0.88,
                  widthFactor: 1.0,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: AospThemeTokens.desktopWorkspaceMaxWidth,
                      ),
                      child: WidgetsPickerSheet(
                        settings: _settings,
                        onClose: _closeWidgetsPickerSheet,
                        onAddWidget: ({
                          required String title,
                          required String url,
                          required int spanX,
                          required int spanY,
                          required int colorValue,
                        }) async {
                          final next = await _engine.addItem(
                            title: title,
                            itemType: AospFavorites.itemTypeCustomAppWidget,
                            screenId: _activeScreenId,
                            spanX: spanX,
                            spanY: spanY,
                            url: url,
                            colorValue: colorValue,
                          );
                          if (mounted) {
                            setState(() => _workspaceState = next);
                          }
                        },
                        onStartDragWidgetToHome: ({
                          required String title,
                          required String url,
                          required int spanX,
                          required int spanY,
                          required int colorValue,
                          required Offset globalPosition,
                        }) {
                          final previewItem = LauncherItem(
                            id: -999,
                            title: title,
                            itemType: AospFavorites.itemTypeCustomAppWidget,
                            spanX: spanX,
                            spanY: spanY,
                            url: url,
                            colorValue: colorValue,
                          );
                          _startExternalDrag(previewItem, globalPosition);
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildExternalDragOverlay(LauncherItem item, Offset globalPos) {
    final isWidget = item.isWidget;
    final iconSize = _settings.iconSize;
    final width =
        isWidget ? (item.spanX * 72.0).clamp(120.0, 280.0) : iconSize + 16.0;
    final height =
        isWidget ? (item.spanY * 68.0).clamp(68.0, 160.0) : iconSize + 16.0;

    return Positioned(
      left: globalPos.dx - width / 2,
      top: globalPos.dy - height / 2,
      width: width,
      height: height,
      child: IgnorePointer(
        child: Material(
          color: Colors.transparent,
          child: Transform.scale(
            scale: isWidget ? 1.04 : 1.10,
            child: Opacity(
              opacity: 0.94,
              child: isWidget
                  ? WebWidgetCard(
                      item: item,
                      settings: _settings,
                      isResizing: false,
                      onOpen: () {},
                      onSecondaryTap: null,
                      onResizeDelta: (_, _) {},
                      onExitResize: () {},
                      now: _now,
                    )
                  : Center(
                      child: LauncherIcon(
                        item: item,
                        showLabel: false,
                        iconSize: iconSize,
                        showNotificationDots: false,
                        isDarkSurface: _settings.isDarkSurface,
                        onTap: () {},
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
