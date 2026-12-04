import 'package:material_ui/material_ui.dart';

import '../models/launcher_item.dart';
import '../theme/aosp_theme.dart';
import 'launcher_icon.dart';

/// Authentic AOSP user_folder_icon_normalized.xml open folder surface:
/// Top FolderPagedView grid + bottom 56dp folder_footer with centered inline
/// FolderNameEditText ("Edit Name") and optional PageIndicatorDots.
class FolderDialog extends StatefulWidget {
  const FolderDialog({
    super.key,
    required this.folder,
    required this.settings,
    required this.onLaunchItem,
    required this.onRemoveChild,
    required this.onRenameFolder,
    this.onDeleteFolder,
    this.showNotificationDots = true,
  });

  final LauncherItem folder;
  final LauncherVisualSettings settings;
  final ValueChanged<LauncherItem> onLaunchItem;
  final ValueChanged<LauncherItem> onRemoveChild;
  final ValueChanged<String> onRenameFolder;
  final VoidCallback? onDeleteFolder;
  final bool showNotificationDots;

  @override
  State<FolderDialog> createState() => _FolderDialogState();
}

class _FolderDialogState extends State<FolderDialog> {
  late final TextEditingController _nameController;
  late final PageController _pageController;
  int _pageIndex = 0;
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.folder.title);
    _pageController = PageController();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  void _commitNameIfChanged() {
    if (_submitted) return;
    _submitted = true;
    final next = _nameController.text.trim();
    if (next.isNotEmpty && next != widget.folder.title) {
      widget.onRenameFolder(next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final children = widget.folder.folderItems;
    // Respect exact AOSP FolderGridOrganizer dimensions (e.g. 4 items -> 2x2).
    final int columns;
    final int rows;
    if (children.length <= 4) {
      columns = widget.folder.folderCountX.clamp(2, 2);
      rows = widget.folder.folderCountY.clamp(2, 2);
    } else {
      columns = widget.folder.folderCountX.clamp(2, 4);
      rows = widget.folder.folderCountY.clamp(2, 4);
    }
    final itemsPerPage = columns * rows;
    final pageCount = children.isEmpty
        ? 1
        : ((children.length + itemsPerPage - 1) ~/ itemsPerPage);

    final bg = widget.settings.folderBackground;
    final fg = widget.settings.folderText;
    final hint = widget.settings.folderHint;
    final folderTextSize = widget.settings.iconTextSize * 1.14;

    const cellWidth = 84.0;
    const cellHeight = 96.0;
    const borderSpace = 16.0;

    final visibleRows = children.isEmpty
        ? 1
        : ((children.length.clamp(1, itemsPerPage) + columns - 1) ~/ columns)
            .clamp(1, rows);
    final gridWidth = columns * cellWidth + (columns - 1) * borderSpace + 32;
    final gridHeight =
        visibleRows * cellHeight + (visibleRows - 1) * borderSpace + 12;

    return PopScope(
      onPopInvokedWithResult: (_, _) => _commitNameIfChanged(),
      child: Dialog(
        backgroundColor: bg,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        shape: RoundedRectangleBorder(
          borderRadius:
              BorderRadius.circular(AospThemeTokens.folderCornerRadius),
        ),
        elevation: 8,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: gridWidth.clamp(248.0, 360.0),
            maxHeight: 460,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 20, 8, 4),
                child: children.isEmpty
                    ? SizedBox(
                        height: 112,
                        child: Center(
                          child: Text(
                            'Folder',
                            style: TextStyle(color: hint, fontSize: 14),
                          ),
                        ),
                      )
                    : SizedBox(
                        height: gridHeight.clamp(100.0, 340.0),
                        child: PageView.builder(
                          controller: _pageController,
                          itemCount: pageCount,
                          onPageChanged: (index) =>
                              setState(() => _pageIndex = index),
                          itemBuilder: (context, pageIdx) {
                            final start = pageIdx * itemsPerPage;
                            final end = (start + itemsPerPage)
                                .clamp(0, children.length);
                            final pageItems = children.sublist(start, end);
                            return GridView.builder(
                              physics: const NeverScrollableScrollPhysics(),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: columns,
                                mainAxisSpacing: borderSpace,
                                crossAxisSpacing: borderSpace,
                                mainAxisExtent: cellHeight,
                              ),
                              itemCount: pageItems.length,
                              itemBuilder: (context, index) {
                                final child = pageItems[index];
                                return LauncherIcon(
                                  item: child,
                                  iconSize: 52,
                                  labelFontSize: 12,
                                  labelColor: fg,
                                  showNotificationDots:
                                      widget.showNotificationDots,
                                  isDarkSurface: widget.settings.isDarkSurface,
                                  onTap: () {
                                    _commitNameIfChanged();
                                    Navigator.of(context).pop();
                                    widget.onLaunchItem(child);
                                  },
                                  onLongPress: () {
                                    _commitNameIfChanged();
                                    Navigator.of(context).pop();
                                    widget.onRemoveChild(child);
                                  },
                                );
                              },
                            );
                          },
                        ),
                      ),
              ),
              if (pageCount > 1)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < pageCount; i++)
                        Container(
                          width: i == _pageIndex ? 8 : 6,
                          height: 6,
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(3),
                            color: i == _pageIndex
                                ? fg
                                : hint.withValues(alpha: 0.45),
                          ),
                        ),
                    ],
                  ),
                ),
              // Exact AOSP folder_footer (height 56dp, horizontal padding 20dp)
              SizedBox(
                height: 56,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Center(
                    child: TextField(
                      key: const Key('folder_name_edit_field'),
                      controller: _nameController,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      textInputAction: TextInputAction.done,
                      style: TextStyle(
                        color: fg,
                        fontSize: folderTextSize,
                        fontWeight: FontWeight.w500,
                      ),
                      decoration: InputDecoration(
                        border: InputBorder.none,
                        hintText: 'Edit Name',
                        hintStyle: TextStyle(color: hint),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(vertical: 8),
                      ),
                      onSubmitted: (_) => _commitNameIfChanged(),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
