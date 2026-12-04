import 'package:material_ui/material_ui.dart';

import '../models/launcher_item.dart';
import 'launcher_icon.dart';

/// Launcher3-inspired All Apps drawer with instant search filtering.
class AllAppsDrawer extends StatefulWidget {
  const AllAppsDrawer({
    super.key,
    required this.apps,
    required this.onLaunch,
    required this.onPinToHome,
  });

  final List<LauncherItem> apps;
  final ValueChanged<LauncherItem> onLaunch;
  final ValueChanged<LauncherItem> onPinToHome;

  @override
  State<AllAppsDrawer> createState() => _AllAppsDrawerState();
}

class _AllAppsDrawerState extends State<AllAppsDrawer> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final normalizedQuery = _query.trim().toLowerCase();
    final filtered = widget.apps.where((item) {
      if (normalizedQuery.isEmpty) {
        return true;
      }
      return item.title.toLowerCase().contains(normalizedQuery) ||
          (item.packageName?.toLowerCase().contains(normalizedQuery) ?? false) ||
          (item.url?.toLowerCase().contains(normalizedQuery) ?? false);
    }).toList();

    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: Color(0xFF141A24),
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
                child: TextField(
                  key: const Key('all_apps_search_field'),
                  onChanged: (value) => setState(() => _query = value),
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    hintText: '앱 및 웹 바로가기 검색 (길게 눌러 홈에 고정)',
                    hintStyle: const TextStyle(color: Colors.white54),
                    prefixIcon: const Icon(Icons.search, color: Colors.white60),
                    filled: true,
                    fillColor: Colors.white10,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: filtered.isEmpty
                    ? const Center(
                        child: Text(
                          '검색 결과가 없습니다.',
                          style: TextStyle(color: Colors.white54),
                        ),
                      )
                    : LayoutBuilder(
                        builder: (context, constraints) {
                          final crossAxisCount =
                              (constraints.maxWidth / 96).floor().clamp(4, 8);
                          return GridView.builder(
                            controller: scrollController,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: crossAxisCount,
                              mainAxisSpacing: 12,
                              crossAxisSpacing: 8,
                              childAspectRatio: 0.85,
                            ),
                            itemCount: filtered.length,
                            itemBuilder: (context, index) {
                              final item = filtered[index];
                              return LauncherIcon(
                                item: item,
                                onTap: () {
                                  Navigator.of(context).pop();
                                  widget.onLaunch(item);
                                },
                                onLongPress: () {
                                  widget.onPinToHome(item);
                                  Navigator.of(context).pop();
                                },
                              );
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}
