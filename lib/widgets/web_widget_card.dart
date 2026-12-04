import 'package:material_ui/material_ui.dart';

import '../models/launcher_item.dart';

/// Website-backed widget card occupying [spanX x spanY] cells on the AOSP grid.
class WebWidgetCard extends StatelessWidget {
  const WebWidgetCard({
    super.key,
    required this.item,
    required this.onOpen,
    required this.onRemove,
    this.onResize,
  });

  final LauncherItem item;
  final VoidCallback onOpen;
  final VoidCallback onRemove;
  final VoidCallback? onResize;

  @override
  Widget build(BuildContext context) {
    final uri = Uri.tryParse(item.url ?? '');
    final hostLabel = (uri != null && uri.host.isNotEmpty)
        ? uri.host
        : (item.url ?? 'https://example.com');

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF171E2B).withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white12),
        boxShadow: const [
          BoxShadow(
            color: Colors.black26,
            blurRadius: 12,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxHeight < 78) {
            return InkWell(
              onTap: onOpen,
              borderRadius: BorderRadius.circular(20),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Row(
                  children: [
                    Icon(item.resolvedIcon, size: 18, color: Colors.white),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        hostLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white60,
                          fontSize: 11,
                        ),
                      ),
                    ),
                    _buildSpanChip(),
                    if (onResize != null) _buildResizeButton(),
                    _buildRemoveButton(),
                  ],
                ),
              ),
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: item.accentColor.withValues(alpha: 0.18),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(20),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(item.resolvedIcon, size: 16, color: Colors.white),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    _buildSpanChip(),
                    if (onResize != null) _buildResizeButton(),
                    _buildRemoveButton(),
                  ],
                ),
              ),
              Expanded(
                child: InkWell(
                  onTap: onOpen,
                  borderRadius: const BorderRadius.vertical(
                    bottom: Radius.circular(20),
                  ),
                  child: LayoutBuilder(
                    builder: (context, bodyConstraints) {
                      final showDomainRow = bodyConstraints.maxHeight >= 26;
                      final showHint = bodyConstraints.maxHeight >= 52;
                      if (!showDomainRow) {
                        return const SizedBox.shrink();
                      }
                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white10,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: const Text(
                                    'WEB WIDGET',
                                    style: TextStyle(
                                      color: Colors.lightBlueAccent,
                                      fontSize: 9,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.6,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    hostLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (showHint) ...[
                              const SizedBox(height: 4),
                              const Text(
                                '탭하여 웹사이트 열기 · 길게 눌러 위치 이동',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white54,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildSpanChip() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black26,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '${item.spanX}×${item.spanY}',
        style: const TextStyle(
          color: Colors.white70,
          fontSize: 10,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildResizeButton() {
    return IconButton(
      tooltip: 'Resize widget',
      onPressed: onResize,
      icon: const Icon(Icons.aspect_ratio, size: 16),
      color: Colors.white70,
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
    );
  }

  Widget _buildRemoveButton() {
    return IconButton(
      tooltip: 'Remove widget',
      onPressed: onRemove,
      icon: const Icon(Icons.close, size: 16),
      color: Colors.white54,
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
    );
  }
}
