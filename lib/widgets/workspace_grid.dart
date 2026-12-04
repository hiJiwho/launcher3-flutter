import 'package:material_ui/material_ui.dart';

import '../models/launcher_item.dart';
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

/// Renders one AOSP CellLayout workspace page backed by (cellX, cellY, spanX, spanY)
/// and live ReorderAlgorithm push/displace drag-and-drop.
class WorkspaceGrid extends StatelessWidget {
  const WorkspaceGrid({
    super.key,
    required this.screenId,
    required this.countX,
    required this.countY,
    required this.engineCellWidth,
    required this.engineCellHeight,
    required this.items,
    required this.previewResult,
    required this.activeDraggedId,
    required this.onTapItem,
    required this.onRemoveItem,
    required this.onResizeWidget,
    required this.onDragStart,
    required this.onDragPreview,
    required this.onDragCommit,
    required this.onDragEnd,
  });

  final int screenId;
  final int countX;
  final int countY;
  final int engineCellWidth;
  final int engineCellHeight;
  final List<LauncherItem> items;
  final ReorderPreviewResult? previewResult;
  final int? activeDraggedId;
  final ValueChanged<LauncherItem> onTapItem;
  final ValueChanged<LauncherItem> onRemoveItem;
  final ValueChanged<LauncherItem> onResizeWidget;
  final ValueChanged<LauncherItem> onDragStart;
  final DragPreviewCallback onDragPreview;
  final DragCommitCallback onDragCommit;
  final VoidCallback onDragEnd;

  static const double _gap = 8;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final gridWidth = constraints.maxWidth;
        final gridHeight = constraints.maxHeight;
        final cellW = ((gridWidth - (_gap * (countX - 1))) / countX)
            .clamp(48.0, 260.0);
        final cellH = ((gridHeight - (_gap * (countY - 1))) / countY)
            .clamp(68.0, 220.0);

        return DragTarget<LauncherItem>(
          onMove: (details) {
            final box = context.findRenderObject() as RenderBox?;
            if (box == null) return;
            final local = box.globalToLocal(details.offset);
            final enginePx = _toEnginePixelX(local.dx + cellW / 2, gridWidth);
            final enginePy = _toEnginePixelY(local.dy + cellH / 2, gridHeight);
            onDragPreview(details.data, screenId, enginePx, enginePy);
          },
          onAcceptWithDetails: (details) {
            final box = context.findRenderObject() as RenderBox?;
            if (box == null) return;
            final local = box.globalToLocal(details.offset);
            final enginePx = _toEnginePixelX(local.dx + cellW / 2, gridWidth);
            final enginePy = _toEnginePixelY(local.dy + cellH / 2, gridHeight);
            onDragCommit(details.data, screenId, enginePx, enginePy);
          },
          builder: (context, candidateData, rejectedData) {
            final showPreviewOutline = candidateData.isNotEmpty &&
                previewResult != null &&
                previewResult!.isSolution;

            return Stack(
              clipBehavior: Clip.none,
              children: [
                if (candidateData.isNotEmpty)
                  _buildSubtleGridGuides(cellW, cellH),
                if (showPreviewOutline)
                  _buildDropOutline(previewResult!, cellW, cellH),
                for (final item in items)
                  _buildPositionedItem(item, cellW, cellH),
              ],
            );
          },
        );
      },
    );
  }

  int _toEnginePixelX(double localX, double gridWidth) {
    final totalEngineWidth = countX * engineCellWidth + (countX - 1) * 8;
    final ratio = (localX / gridWidth).clamp(0.0, 1.0);
    return (ratio * totalEngineWidth).round();
  }

  int _toEnginePixelY(double localY, double gridHeight) {
    final totalEngineHeight = countY * engineCellHeight + (countY - 1) * 8;
    final ratio = (localY / gridHeight).clamp(0.0, 1.0);
    return (ratio * totalEngineHeight).round();
  }

  Widget _buildSubtleGridGuides(double cellW, double cellH) {
    return IgnorePointer(
      child: Stack(
        children: [
          for (var y = 0; y < countY; y++)
            for (var x = 0; x < countX; x++)
              Positioned(
                left: x * (cellW + _gap),
                top: y * (cellH + _gap),
                width: cellW,
                height: cellH,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                ),
              ),
        ],
      ),
    );
  }

  Widget _buildDropOutline(
    ReorderPreviewResult preview,
    double cellW,
    double cellH,
  ) {
    final left = preview.targetCellX * (cellW + _gap);
    final top = preview.targetCellY * (cellH + _gap);
    final width =
        preview.targetSpanX * cellW + ((preview.targetSpanX - 1) * _gap);
    final height =
        preview.targetSpanY * cellH + ((preview.targetSpanY - 1) * _gap);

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
            borderRadius: BorderRadius.circular(20),
            color: Colors.lightBlueAccent.withValues(alpha: 0.14),
            border: Border.all(
              color: Colors.lightBlueAccent.withValues(alpha: 0.7),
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
    final previewPlacement = previewResult?.placements[item.id];
    final cx = previewPlacement?.cellX ?? item.cellX;
    final cy = previewPlacement?.cellY ?? item.cellY;
    final sx = previewPlacement?.spanX ?? item.spanX;
    final sy = previewPlacement?.spanY ?? item.spanY;

    final left = cx * (cellW + _gap);
    final top = cy * (cellH + _gap);
    final width = sx * cellW + ((sx - 1) * _gap);
    final height = sy * cellH + ((sy - 1) * _gap);

    final childWidget = _buildTileContent(item);

    return AnimatedPositioned(
      key: ValueKey('workspace_item_${item.id}'),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      left: left,
      top: top,
      width: width,
      height: height,
      child: LongPressDraggable<LauncherItem>(
        data: item,
        delay: const Duration(milliseconds: 180),
        onDragStarted: () => onDragStart(item),
        onDragEnd: (_) => onDragEnd(),
        feedback: Material(
          color: Colors.transparent,
          child: SizedBox(
            width: width,
            height: height,
            child: Opacity(opacity: 0.9, child: childWidget),
          ),
        ),
        childWhenDragging: Opacity(
          opacity: activeDraggedId == item.id ? 0.25 : 1.0,
          child: childWidget,
        ),
        child: childWidget,
      ),
    );
  }

  Widget _buildTileContent(LauncherItem item) {
    if (item.type == LauncherItemType.webWidget) {
      return WebWidgetCard(
        item: item,
        onOpen: () => onTapItem(item),
        onRemove: () => onRemoveItem(item),
        onResize: () => onResizeWidget(item),
      );
    }

    return Center(
      child: LauncherIcon(
        item: item,
        onTap: () => onTapItem(item),
      ),
    );
  }
}
