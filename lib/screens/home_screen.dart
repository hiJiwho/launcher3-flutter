import 'package:material_ui/material_ui.dart';

import '../models/launcher_item.dart';
import '../services/launcher_engine_client.dart';
import '../services/platform_launcher_service.dart';
import '../widgets/all_apps_drawer.dart';
import '../widgets/folder_dialog.dart';
import '../widgets/launcher_icon.dart';
import '../widgets/workspace_grid.dart';

/// Main Launcher3-inspired workspace connected live to the verbatim AOSP
/// Java/Kotlin engine (Android MethodChannel or macOS/Windows JVM stdio).
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.launcherService,
    this.engineClient,
  });

  final PlatformLauncherService? launcherService;
  final LauncherEngineClient? engineClient;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final PlatformLauncherService _service;
  late final LauncherEngineClient _engine;
  late final PageController _pageController;

  EngineWorkspaceState? _workspaceState;
  List<LauncherItem> _installedApps = [];
  bool _isLoading = true;
  int _currentPageIndex = 0;

  int? _activeDraggedId;
  ReorderPreviewResult? _previewResult;
  DateTime _lastPreviewAt = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    _service = widget.launcherService ?? PlatformLauncherService();
    _engine = widget.engineClient ?? LauncherEngineClient();
    _pageController = PageController();
    _bootstrap();
  }

  @override
  void dispose() {
    _pageController.dispose();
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
    setState(() {
      _workspaceState = state;
      _installedApps = sortedApps;
      _isLoading = false;
    });
  }

  Future<List<LauncherItem>> _sortAppsWithAospComparator(
    List<LauncherItem> apps,
  ) async {
    if (apps.length <= 1) {
      return apps;
    }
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

  Future<void> _handleTapItem(LauncherItem item) async {
    if (item.type == LauncherItemType.folder) {
      await _openFolderDialog(item);
      return;
    }
    final launched = await _service.launchItem(item);
    if (!mounted || launched) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${item.title} 실행에 실패했습니다.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _openFolderDialog(LauncherItem folder) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => FolderDialog(
        folder: folder,
        onLaunchItem: _handleTapItem,
        onRemoveChild: (child) async {
          final next = await _engine.removeItem(child.id);
          if (mounted) {
            setState(() => _workspaceState = next);
          }
        },
        onDeleteFolder: () async {
          final next = await _engine.removeItem(folder.id);
          if (mounted) {
            setState(() => _workspaceState = next);
          }
        },
      ),
    );
  }

  Future<void> _removeItem(LauncherItem item) async {
    final next = await _engine.removeItem(item.id);
    if (mounted) {
      setState(() => _workspaceState = next);
    }
  }

  Future<void> _resizeWidget(LauncherItem item) async {
    const presets = [
      (2, 1),
      (2, 2),
      (4, 1),
      (4, 2),
    ];
    final currentIdx = presets.indexWhere(
      (p) => p.$1 == item.spanX && p.$2 == item.spanY,
    );
    final nextPreset = presets[(currentIdx + 1) % presets.length];
    final next = await _engine.resizeItem(
      itemId: item.id,
      spanX: nextPreset.$1,
      spanY: nextPreset.$2,
    );
    if (mounted) {
      setState(() => _workspaceState = next);
    }
  }

  Future<void> _handleDragPreview(
    LauncherItem item,
    int screenId,
    int pixelX,
    int pixelY,
  ) async {
    final now = DateTime.now();
    if (now.difference(_lastPreviewAt).inMilliseconds < 45) {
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

  void _openAllAppsDrawer() {
    final workspaceItems = _workspaceState?.items ?? const <LauncherItem>[];
    final combined = <LauncherItem>[
      ..._installedApps,
      ...workspaceItems.where(
        (item) =>
            item.type == LauncherItemType.webShortcut &&
            !_installedApps.any((app) => app.title == item.title),
      ),
    ];

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => AllAppsDrawer(
        apps: combined,
        onLaunch: _handleTapItem,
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
          ScaffoldMessenger.of(this.context).showSnackBar(
            SnackBar(
              content: Text('${item.title} 항목을 AOSP 그리드에 배치했습니다.'),
              behavior: SnackBarBehavior.floating,
            ),
          );
        },
      ),
    );
  }

  Future<void> _showAddItemDialog({required bool asWidget}) async {
    final titleController = TextEditingController();
    final urlController = TextEditingController();
    var selectedSpan = (2, 1);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: const Color(0xFF1A2230),
              title: Text(
                asWidget ? '웹사이트 위젯 추가' : '웹사이트 바로가기 추가',
                style: const TextStyle(color: Colors.white),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    key: const Key('add_item_title_field'),
                    controller: titleController,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(
                      labelText: '이름',
                      hintText: '예: Naver, Notion',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('add_item_url_field'),
                    controller: urlController,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(
                      labelText: 'URL',
                      hintText: 'https://example.com',
                    ),
                  ),
                  if (asWidget) ...[
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final span in const [
                          (2, 1),
                          (2, 2),
                          (4, 1),
                          (4, 2),
                        ])
                          ChoiceChip(
                            label: Text('${span.$1}×${span.$2}'),
                            selected: selectedSpan == span,
                            onSelected: (_) =>
                                setDialogState(() => selectedSpan = span),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('취소'),
                ),
                FilledButton(
                  key: const Key('add_item_confirm_button'),
                  onPressed: () {
                    if (titleController.text.trim().isEmpty ||
                        PlatformLauncherService.normalizeUrl(
                                urlController.text)
                            .isEmpty) {
                      return;
                    }
                    Navigator.of(dialogContext).pop(true);
                  },
                  child: const Text('추가'),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed != true || !mounted) return;
    final normalizedUrl =
        PlatformLauncherService.normalizeUrl(urlController.text);
    final next = await _engine.addItem(
      title: titleController.text.trim(),
      itemType: asWidget
          ? AospFavorites.itemTypeCustomAppWidget
          : AospFavorites.itemTypeDeepShortcut,
      screenId: _activeScreenId,
      spanX: asWidget ? selectedSpan.$1 : 1,
      spanY: asWidget ? selectedSpan.$2 : 1,
      url: normalizedUrl,
      colorValue: asWidget ? 0xFF0EA5E9 : 0xFF10B981,
    );
    if (mounted) {
      setState(() => _workspaceState = next);
    }
  }

  Future<void> _showCreateFolderDialog() async {
    final controller = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF1A2230),
        title: const Text('새 폴더 추가', style: TextStyle(color: Colors.white)),
        content: TextField(
          key: const Key('create_folder_title_field'),
          controller: controller,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            labelText: '폴더 이름',
            hintText: '예: 즐겨찾기',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('취소'),
          ),
          FilledButton(
            key: const Key('create_folder_confirm_button'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('생성'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    final title = controller.text.trim().isEmpty ? 'Folder' : controller.text.trim();
    final next = await _engine.createFolder(
      title: title,
      screenId: _activeScreenId,
    );
    if (mounted) {
      setState(() => _workspaceState = next);
    }
  }

  Future<void> _addWorkspacePage() async {
    final next = await _engine.addScreen();
    if (!mounted) return;
    setState(() => _workspaceState = next);
    final lastIndex = next.screenOrder.length - 1;
    if (lastIndex >= 0 && _pageController.hasClients) {
      await _pageController.animateToPage(
        lastIndex,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = _workspaceState;

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Color(0xFF0C1220),
              Color(0xFF162238),
              Color(0xFF101826),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              _buildTopBar(state),
              _buildQuickToolbar(state),
              Expanded(
                child: state == null
                    ? const Center(child: CircularProgressIndicator())
                    : PageView.builder(
                        controller: _pageController,
                        onPageChanged: (index) {
                          setState(() => _currentPageIndex = index);
                        },
                        itemCount: state.screenOrder.length,
                        itemBuilder: (context, index) {
                          final screenId = state.screenOrder[index];
                          return Padding(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                            child: WorkspaceGrid(
                              screenId: screenId,
                              countX: state.countX,
                              countY: state.countY,
                              engineCellWidth: state.cellWidth,
                              engineCellHeight: state.cellHeight,
                              items: state.itemsForScreen(screenId),
                              activeDraggedId: _activeDraggedId,
                              previewResult: _previewResult,
                              onTapItem: _handleTapItem,
                              onRemoveItem: _removeItem,
                              onResizeWidget: _resizeWidget,
                              onDragStart: (item) => setState(() {
                                _activeDraggedId = item.id;
                                _previewResult = null;
                              }),
                              onDragPreview: _handleDragPreview,
                              onDragCommit: _handleDragCommit,
                              onDragEnd: () => setState(() {
                                _activeDraggedId = null;
                                _previewResult = null;
                              }),
                            ),
                          );
                        },
                      ),
              ),
              if (state != null && state.screenOrder.length > 1)
                _buildPageIndicators(state.screenOrder.length),
              _buildHotseatDock(state),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar(EngineWorkspaceState? state) {
    final backendLabel = state?.backend.label ?? 'Connecting...';
    final isNativeEngine =
        state != null && state.backend != EngineBackend.standaloneFallback;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: _openAllAppsDrawer,
              borderRadius: BorderRadius.circular(28),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: Colors.white12),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.search, color: Colors.white70, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _isLoading
                            ? 'AOSP 엔진 연결 중...'
                            : '앱 검색 (${_installedApps.length}개)',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    Container(
                      key: const Key('engine_backend_badge'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: isNativeEngine
                            ? Colors.greenAccent.withValues(alpha: 0.18)
                            : Colors.amberAccent.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        backendLabel,
                        style: TextStyle(
                          color: isNativeEngine
                              ? Colors.greenAccent
                              : Colors.amberAccent,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickToolbar(EngineWorkspaceState? state) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      child: Row(
        children: [
          TextButton.icon(
            key: const Key('add_web_widget_button'),
            onPressed: () => _showAddItemDialog(asWidget: true),
            icon: const Icon(Icons.widgets_outlined, size: 16),
            label: const Text('웹 위젯 추가'),
          ),
          TextButton.icon(
            key: const Key('add_web_shortcut_button'),
            onPressed: () => _showAddItemDialog(asWidget: false),
            icon: const Icon(Icons.add_link, size: 16),
            label: const Text('사이트 바로가기'),
          ),
          TextButton.icon(
            key: const Key('create_folder_button'),
            onPressed: _showCreateFolderDialog,
            icon: const Icon(Icons.create_new_folder_outlined, size: 16),
            label: const Text('폴더'),
          ),
          TextButton.icon(
            key: const Key('add_screen_button'),
            onPressed: state == null ? null : _addWorkspacePage,
            icon: const Icon(Icons.note_add_outlined, size: 16),
            label: const Text('페이지 +'),
          ),
        ],
      ),
    );
  }

  Widget _buildPageIndicators(int pageCount) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < pageCount; i++)
            Container(
              width: i == _currentPageIndex ? 16 : 6,
              height: 6,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(
                color: i == _currentPageIndex
                    ? Colors.lightBlueAccent
                    : Colors.white24,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildHotseatDock(EngineWorkspaceState? state) {
    final hotseat = state?.hotseatItems ?? const <LauncherItem>[];
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Colors.white12),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          for (final item in hotseat)
            Expanded(
              child: LauncherIcon(
                item: item,
                showLabel: false,
                iconSize: 48,
                onTap: () => _handleTapItem(item),
              ),
            ),
          Expanded(
            child: InkWell(
              key: const Key('open_all_apps_button'),
              onTap: _openAllAppsDrawer,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: Colors.white12,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Icon(
                    Icons.apps_rounded,
                    color: Colors.white,
                    size: 28,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
