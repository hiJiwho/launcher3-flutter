import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../models/launcher_item.dart';

/// Renders a Launcher3-style app, web shortcut, or 2x2 folder preview icon
/// with an optional notification badge slot.
class LauncherIcon extends StatelessWidget {
  const LauncherIcon({
    super.key,
    required this.item,
    required this.onTap,
    this.onLongPress,
    this.showLabel = true,
    this.iconSize = 54,
  });

  final LauncherItem item;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool showLabel;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final effectiveIconSize = constraints.hasBoundedHeight
            ? (constraints.maxHeight - (showLabel ? 28.0 : 10.0))
                .clamp(28.0, iconSize)
            : iconSize;

        return InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    _buildIconSurface(effectiveIconSize),
                    if (item.badgeCount > 0)
                      Positioned(
                        top: -4,
                        right: -4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.redAccent,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: const Color(0xFF10141C),
                              width: 1.5,
                            ),
                          ),
                          child: Text(
                            item.badgeCount > 99 ? '99+' : '${item.badgeCount}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    if (item.type == LauncherItemType.webShortcut)
                      Positioned(
                        bottom: -2,
                        right: -2,
                        child: Container(
                          width: 16,
                          height: 16,
                          decoration: BoxDecoration(
                            color: const Color(0xFF1D2433),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white24, width: 1),
                          ),
                          child: const Icon(
                            Icons.public,
                            size: 10,
                            color: Colors.lightBlueAccent,
                          ),
                        ),
                      ),
                  ],
                ),
                if (showLabel) ...[
                  const SizedBox(height: 4),
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      height: 1.15,
                      fontWeight: FontWeight.w500,
                      shadows: [
                        Shadow(
                          color: Colors.black54,
                          blurRadius: 4,
                          offset: Offset(0, 1),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildIconSurface(double size) {
    if (item.type == LauncherItemType.folder) {
      return _buildFolderPreviewSurface(size);
    }

    final decodedBytes = _decodeBase64(item.iconBase64);
    if (decodedBytes != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Image.memory(
          decodedBytes,
          width: size,
          height: size,
          fit: BoxFit.cover,
        ),
      );
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            item.accentColor.withValues(alpha: 0.92),
            item.accentColor.withValues(alpha: 0.68),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [
          BoxShadow(
            color: Colors.black26,
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Icon(
        item.resolvedIcon,
        color: Colors.white,
        size: size * 0.52,
      ),
    );
  }

  Widget _buildFolderPreviewSurface(double size) {
    final previewItems = item.previewItemIds.isNotEmpty
        ? item.folderItems
            .where((c) => item.previewItemIds.contains(c.id))
            .take(4)
            .toList()
        : item.folderItems.take(4).toList();

    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: Colors.white24),
      ),
      child: previewItems.isEmpty
          ? const Icon(Icons.folder_open_rounded, color: Colors.white70)
          : GridView.count(
              crossAxisCount: 2,
              mainAxisSpacing: 2.5,
              crossAxisSpacing: 2.5,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                for (final child in previewItems)
                  Container(
                    decoration: BoxDecoration(
                      color: child.accentColor.withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Icon(
                      child.resolvedIcon,
                      size: size * 0.24,
                      color: Colors.white,
                    ),
                  ),
              ],
            ),
    );
  }

  Uint8List? _decodeBase64(String? raw) {
    if (raw == null || raw.isEmpty) {
      return null;
    }
    try {
      return base64Decode(raw);
    } catch (_) {
      return null;
    }
  }
}
