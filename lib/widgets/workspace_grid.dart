import 'package:material_ui/material_ui.dart';

import '../models/launcher_item.dart';
import '../theme/aosp_theme.dart';
import 'launcher_icon.dart';
import 'web_widget_card.dart';

typedef DragPreviewCallback = void Function(
  LauncherItem item,
  int screenId,
  int pixelX,
  int pixelY,
);

typedef DragCommitCallback = void Function(
  LauncherItem item,
  int screenId,
  int pixelX,
  int pixelY,
);

typedef DropOnItemCallback = void Function(
  LauncherItem targetItem,
  LauncherItem draggedItem,
);

/// Authentic AOSP CellLayout workspace page backed by verbatim
/// GridOccupancy + ReorderAlgorithm + CellPosMapper.
class WorkspaceGrid extends StatefulWidget {
  const WorkspaceGrid({
    super.key,
    required this.screenId,
    required this.countX,
    required this.countY,
    required this.engineCellWidth,
    required this.engineCellHeight,
    required this.items,
    required this.settings,
    required this.previewResult,
    required this.activeDraggedId,
    required this.resizingItemId,
    required this.onTapItem,
    required this.onItemSecondaryTap,
    required this.onResizeDelta,
    required this.onExitResize,
    required this.onEmptySpaceMenu,
    required this.onDragStart,
    required this.onDragPreview,
    required this.onDragCommit,
    required this.onDropOnItem,
    required this.onDragEnd,
    this.isSpringLoaded = false,
    this.showNotificationDots = true,
    this.now,
    this.gridKey,
    this.externalHoverCell,
    this.externalHoverTargetId,
  });

  final int screenId;
  final int countX;
  final int countY;
  final int engineCellWidth;
  final int engineCellHeight;
  final List<LauncherItem> items;
  final LauncherVisualSettings settings;
  final ReorderPreviewResult? previewResult;
  final int? activeDraggedId;
  final int? resizingItemId;
  final ValueChanged<LauncherItem> onTapItem;
  final void Function(LauncherItem item, Offset globalPos) onItemSecondaryTap;
  final void Function(LauncherItem item, int deltaX, int deltaY) onResizeDelta;
  final VoidCallback onExitResize;
  final ValueChanged<Offset> onEmptySpaceMenu;
  final ValueChanged<LauncherItem> onDragStart;
  final DragPreviewCallback onDragPreview;
  final DragCommitCallback onDragCommit;
  final DropOnItemCallback onDropOnItem;
  final VoidCallback onDragEnd;
  final bool isSpringLoaded;
  final bool showNotificationDots;
  final DateTime? now;
  final GlobalKey? gridKey;
  final ({int cellX, int cellY, int spanX, int spanY})? externalHoverCell;
  final int? externalHoverTargetId;

  @override
  State<WorkspaceGrid> createState() => _WorkspaceGridState();
}

class _WorkspaceGridState extends State<WorkspaceGrid> {
  int? _folderHoverTargetId;
  Offset? _lastPointerDownPos;
  Offset? _dragStartPos;
  Offset? _dragCurrentPos;
  bool _dragMovedSignificantly = false;
  bool _isLocalWorkspaceDrag = false;

  static const double _gap = 12.0;
  static const double _aospPreDragThreshold = 16.0;

  bool _canCombineIntoFolder(LauncherItem dragged, LauncherItem target) {
    if (dragged.id == target.id) return false;
    if (dragged.isWidget || dragged.isFolder) return false;
    if (target.isWidget) return false;
    return true;
  }

  LauncherItem? _findFolderTargetAt(
    Offset localCenter,
    double cellW,
    double cellH,
    LauncherItem dragged,
  ) {
    for (final candidate in widget.items) {
      if (!_canCombineIntoFolder(dragged, candidate)) continue;
      final left = candidate.cellX * (cellW + _gap);
      final top = candidate.cellY * (cellH + _gap);
      final center = Offset(left + cellW / 2, top + cellH / 2);
      final dx = (localCenter.dx - center.dx).abs();
      final dy = (localCenter.dy - center.dy).abs();
      // AOSP folder-creation zone: inner ~76% of the target icon cell.
      if (dx <= cellW * 0.38 && dy <= cellH * 0.38) {
        return candidate;
      }
    }
    return null;
  }

  int _toEnginePixelX(double localX, double gridWidth) {
    final totalEngineWidth =
        widget.countX * widget.engineCellWidth + (widget.countX - 1) * 8;
    final ratio = (localX / gridWidth).clamp(0.0, 1.0);
    return (ratio * totalEngineWidth).round();
  }

  int _toEnginePixelY(double localY, double gridHeight) {
    final totalEngineHeight =
        widget.countY * widget.engineCellHeight + (widget.countY - 1) * 8;
    final ratio = (localY / gridHeight).clamp(0.0, 1.0);
    return (ratio * totalEngineHeight).round();
  }

  @override
  Widget build(BuildContext context) {
    final springActive =
        widget.isSpringLoaded || widget.activeDraggedId != null;

    return AnimatedScale(
      scale: springActive ? 0.86 : 1.0,
      alignment: Alignment.bottomCenter,
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOutCubic,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(AospThemeTokens.cellLayoutPadding),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          color: springActive
              ? AospThemeTokens.springLoadedPanelColor.withValues(alpha: 0.14)
              : Colors.transparent,
          border: springActive
              ? Border.all(
                  color: Colors.white.withValues(alpha: 0.7),
                  width: 2,
                )
              : null,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final gridWidth = constraints.maxWidth;
            final gridHeight = constraints.maxHeight;
            final cellW =
                ((gridWidth - (_gap * (widget.countX - 1))) / widget.countX)
                    .clamp(48.0, 140.0);
            final cellH =
                ((gridHeight - (_gap * (widget.countY - 1))) / widget.countY)
                    .clamp(60.0, 160.0);

            return GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: widget.resizingItemId != null ? widget.onExitResize : null,
              onLongPressStart: (details) =>
                  widget.onEmptySpaceMenu(details.globalPosition),
              onSecondaryTapDown: (details) =>
                  widget.onEmptySpaceMenu(details.globalPosition),
              child: DragTarget<LauncherItem>(
                onLeave: (_) {
                  if (_folderHoverTargetId != null) {
                    setState(() => _folderHoverTargetId = null);
                  }
                },
                onMove: (details) {
                  if (_isLocalWorkspaceDrag && !_dragMovedSignificantly) {
                    return;
                  }
                  final box = context.findRenderObject() as RenderBox?;
                  if (box == null) return;
                  final itemW = details.data.spanX * cellW +
                      (details.data.spanX - 1) * _gap;
                  final itemH = details.data.spanY * cellH +
                      (details.data.spanY - 1) * _gap;
                  final localCenter = _dragCurrentPos != null
                      ? box.globalToLocal(_dragCurrentPos!)
                      : (box.globalToLocal(details.offset) +
                          Offset(itemW / 2, itemH / 2));

                  final folderTarget = _findFolderTargetAt(
                    localCenter,
                    cellW,
                    cellH,
                    details.data,
                  );
                  if (folderTarget != null) {
                    if (_folderHoverTargetId != folderTarget.id) {
                      setState(() => _folderHoverTargetId = folderTarget.id);
                    }
                    return;
                  }
                  if (_folderHoverTargetId != null) {
                    setState(() => _folderHoverTargetId = null);
                  }

                  final enginePx =
                      _toEnginePixelX(localCenter.dx, gridWidth);
                  final enginePy =
                      _toEnginePixelY(localCenter.dy, gridHeight);
                  widget.onDragPreview(
                    details.data,
                    widget.screenId,
                    enginePx,
                    enginePy,
                  );
                },
                onAcceptWithDetails: (details) {
                  if (_isLocalWorkspaceDrag && !_dragMovedSignificantly) {
                    return;
                  }
                  final box = context.findRenderObject() as RenderBox?;
                  if (box == null) return;
                  final itemW = details.data.spanX * cellW +
                      (details.data.spanX - 1) * _gap;
                  final itemH = details.data.spanY * cellH +
                      (details.data.spanY - 1) * _gap;
                  final localCenter = _dragCurrentPos != null
                      ? box.globalToLocal(_dragCurrentPos!)
                      : (box.globalToLocal(details.offset) +
                          Offset(itemW / 2, itemH / 2));

                  final folderTarget = _findFolderTargetAt(
                    localCenter,
                    cellW,
                    cellH,
                    details.data,
                  );
                  setState(() => _folderHoverTargetId = null);
                  if (folderTarget != null) {
                    widget.onDropOnItem(folderTarget, details.data);
                    return;
                  }

                  final enginePx =
                      _toEnginePixelX(localCenter.dx, gridWidth);
                  final enginePy =
                      _toEnginePixelY(localCenter.dy, gridHeight);
                  widget.onDragCommit(
                    details.data,
                    widget.screenId,
                    enginePx,
                    enginePy,
                  );
                },
                builder: (context, candidateData, rejectedData) {
                  final showReorderOutline = candidateData.isNotEmpty &&
                      _folderHoverTargetId == null &&
                      widget.previewResult != null &&
                      widget.previewResult!.isSolution;

                  final externalCell = widget.externalHoverCell;
                  final showExternalOutline = externalCell != null &&
                      widget.externalHoverTargetId == null;

                  return SizedBox.expand(
                    key: widget.gridKey,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        if (showReorderOutline)
                          _buildDropOutline(
                            cellX: widget.previewResult!.targetCellX,
                            cellY: widget.previewResult!.targetCellY,
                            spanX: widget.previewResult!.targetSpanX,
                            spanY: widget.previewResult!.targetSpanY,
                            cellW: cellW,
                            cellH: cellH,
                          ),
                        if (showExternalOutline)
                          _buildDropOutline(
                            cellX: externalCell.cellX,
                            cellY: externalCell.cellY,
                            spanX: externalCell.spanX,
                            spanY: externalCell.spanY,
                            cellW: cellW,
                            cellH: cellH,
                          ),
                        for (final item in widget.items)
                          _buildPositionedItem(item, cellW, cellH),
                      ],
                    ),
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildDropOutline({
    required int cellX,
    required int cellY,
    required int spanX,
    required int spanY,
    required double cellW,
    required double cellH,
  }) {
    final left = cellX * (cellW + _gap);
    final top = cellY * (cellH + _gap);
    final width = spanX * cellW + ((spanX - 1) * _gap);
    final height = spanY * cellH + ((spanY - 1) * _gap);

    return AnimatedPositioned(
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOutCubic,
      left: left,
      top: top,
      width: width,
      height: height,
      child: IgnorePointer(
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            color: AospThemeTokens.springLoadedPanelColor.withValues(alpha: 0.25),
            border: Border.all(
              color: AospThemeTokens.workspaceAccentLight,
              width: 1.5,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPositionedItem(
    LauncherItem item,
    double cellW,
    double cellH,
  ) {
    final usePreview = _folderHoverTargetId == null;
    final previewPlacement =
        usePreview ? widget.previewResult?.placements[item.id] : null;
    final cx = previewPlacement?.cellX ?? item.cellX;
    final cy = previewPlacement?.cellY ?? item.cellY;
    final sx = previewPlacement?.spanX ?? item.spanX;
    final sy = previewPlacement?.spanY ?? item.spanY;

    final left = cx * (cellW + _gap);
    final top = cy * (cellH + _gap);
    final width = sx * cellW + ((sx - 1) * _gap);
    final height = sy * cellH + ((sy - 1) * _gap);

    final isFolderHover = _folderHoverTargetId == item.id ||
        widget.externalHoverTargetId == item.id;
    final childWidget = _buildTileContent(
      item,
      cellW: cellW,
      cellH: cellH,
      isFolderDropTarget: isFolderHover,
    );

    return AnimatedPositioned(
      key: ValueKey('workspace_item_${item.id}'),
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      left: left,
      top: top,
      width: width,
      height: height,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (event) {
          _lastPointerDownPos = event.position;
        },
        child: LongPressDraggable<LauncherItem>(
          data: item,
          delay: const Duration(milliseconds: 240),
          onDragStarted: () {
            _dragStartPos = _lastPointerDownPos;
            _dragCurrentPos = _lastPointerDownPos;
            _dragMovedSignificantly = false;
            _isLocalWorkspaceDrag = true;
            widget.onDragStart(item);
          },
          onDragUpdate: (details) {
            _dragStartPos ??= details.globalPosition;
            _dragCurrentPos = details.globalPosition;
            if ((details.globalPosition - _dragStartPos!).distance >=
                _aospPreDragThreshold) {
              _dragMovedSignificantly = true;
            }
          },
          onDragEnd: (details) {
            final showPopup = !_dragMovedSignificantly;
            final anchor = _dragCurrentPos ??
                _lastPointerDownPos ??
                (details.offset + Offset(width / 2, height / 2));
            _isLocalWorkspaceDrag = false;
            _dragMovedSignificantly = false;
            setState(() => _folderHoverTargetId = null);
            widget.onDragEnd();
            if (showPopup) {
              widget.onItemSecondaryTap(item, anchor);
            }
          },
          feedback: Material(
            color: Colors.transparent,
            child: SizedBox(
              width: width,
              height: height,
              child: _buildDragFeedback(item, cellW: cellW, cellH: cellH),
            ),
          ),
          childWhenDragging: Opacity(
            opacity: widget.activeDraggedId == item.id ? 0.0 : 1.0,
            child: childWidget,
          ),
          child: childWidget,
        ),
      ),
    );
  }

  Widget _buildTileContent(
    LauncherItem item, {
    required double cellW,
    required double cellH,
    required bool isFolderDropTarget,
  }) {
    if (item.isWidget) {
      return WebWidgetCard(
        item: item,
        settings: widget.settings,
        isResizing: widget.resizingItemId == item.id,
        onOpen: () => widget.onTapItem(item),
        onSecondaryTap: (details) =>
            widget.onItemSecondaryTap(item, details.globalPosition),
        onResizeDelta: (dx, dy) => widget.onResizeDelta(item, dx, dy),
        onExitResize: widget.onExitResize,
        now: widget.now,
        cellWidth: cellW,
        cellHeight: cellH,
      );
    }

    return Center(
      child: LauncherIcon(
        item: item,
        iconSize: widget.settings.iconSize,
        labelFontSize: widget.settings.iconTextSize,
        showNotificationDots: widget.showNotificationDots,
        isFolderDropTarget: isFolderDropTarget,
        isDarkSurface: widget.settings.isDarkSurface,
        onTap: () => widget.onTapItem(item),
        onSecondaryTap: (details) =>
            widget.onItemSecondaryTap(item, details.globalPosition),
      ),
    );
  }

  /// Authentic AOSP DragView feedback:
  /// - App/folder icons: ONLY the circular icon scaled 1.1x with NO label underneath.
  /// - Widgets: clean translucent scaled widget preview.
  Widget _buildDragFeedback(
    LauncherItem item, {
    required double cellW,
    required double cellH,
  }) {
    if (item.isWidget) {
      return Transform.scale(
        scale: 1.04,
        child: Opacity(
          opacity: 0.92,
          child: WebWidgetCard(
            item: item,
            settings: widget.settings,
            isResizing: false,
            onOpen: () {},
            onSecondaryTap: null,
            onResizeDelta: (_, _) {},
            onExitResize: () {},
            now: widget.now,
            cellWidth: cellW,
            cellHeight: cellH,
          ),
        ),
      );
    }

    return Center(
      child: Transform.scale(
        scale: 1.10,
        child: Opacity(
          opacity: 0.94,
          child: LauncherIcon(
            item: item,
            showLabel: false,
            iconSize: widget.settings.iconSize,
            showNotificationDots: false,
            isDarkSurface: widget.settings.isDarkSurface,
            onTap: () {},
          ),
        ),
      ),
    );
  }
}
