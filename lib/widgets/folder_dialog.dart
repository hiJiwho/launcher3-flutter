import 'package:material_ui/material_ui.dart';

import '../models/launcher_item.dart';
import 'launcher_icon.dart';

/// Launcher3-style folder dialog displaying items organized by AOSP FolderGridOrganizer.
class FolderDialog extends StatelessWidget {
  const FolderDialog({
    super.key,
    required this.folder,
    required this.onLaunchItem,
    required this.onRemoveChild,
    required this.onDeleteFolder,
  });

  final LauncherItem folder;
  final ValueChanged<LauncherItem> onLaunchItem;
  final ValueChanged<LauncherItem> onRemoveChild;
  final VoidCallback onDeleteFolder;

  @override
  Widget build(BuildContext context) {
    final columns = folder.folderCountX.clamp(2, 4);
    return Dialog(
      backgroundColor: const Color(0xFF1A2232),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380, maxHeight: 460),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      folder.title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '폴더 삭제',
                    onPressed: () {
                      Navigator.of(context).pop();
                      onDeleteFolder();
                    },
                    icon: const Icon(Icons.delete_outline, color: Colors.white54),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (folder.folderItems.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Text(
                    '폴더가 비어 있습니다.',
                    style: TextStyle(color: Colors.white54),
                  ),
                )
              else
                Flexible(
                  child: GridView.builder(
                    shrinkWrap: true,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 8,
                      childAspectRatio: 0.85,
                    ),
                    itemCount: folder.folderItems.length,
                    itemBuilder: (context, index) {
                      final child = folder.folderItems[index];
                      return LauncherIcon(
                        item: child,
                        onTap: () {
                          Navigator.of(context).pop();
                          onLaunchItem(child);
                        },
                        onLongPress: () {
                          Navigator.of(context).pop();
                          onRemoveChild(child);
                        },
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
