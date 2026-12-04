import 'package:material_ui/material_ui.dart';

import '../models/launcher_item.dart';
import '../theme/aosp_theme.dart';

/// Exact AOSP `res/layout/longpress_options_menu.xml` (`OptionsPopupView`) actions.
enum HomeOptionAction {
  wallpaperAndStyle,
  widgets,
  homeSettings,
}

/// Exact AOSP `res/layout/popup_container.xml` (`PopupContainerWithArrow`) actions.
enum ItemOptionAction {
  appInfo,
  resize,
  remove,
}

/// Actions for long-pressing or right-clicking an icon in All Apps.
enum AllAppsItemAction {
  addToHome,
  appInfo,
}

/// Shows the exact AOSP `OptionsPopupView` menu (`Wallpaper & style`, `Widgets`,
/// `Home settings`) when long-pressing or right-clicking empty workspace space.
Future<HomeOptionAction?> showHomeOptionsPopup(
  BuildContext context,
  Offset globalPosition,
  LauncherVisualSettings settings,
) {
  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
  return showMenu<HomeOptionAction>(
    context: context,
    color: settings.popupBackground,
    elevation: 2,
    constraints: const BoxConstraints(
      minWidth: AospThemeTokens.popupWidth,
      maxWidth: AospThemeTokens.popupWidth,
    ),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AospThemeTokens.dialogCornerRadius),
    ),
    position: RelativeRect.fromRect(
      Rect.fromLTWH(globalPosition.dx, globalPosition.dy, 1, 1),
      Offset.zero & overlay.size,
    ),
    items: [
      _aospPopupItem(
        key: const Key('home_option_wallpaper_style'),
        value: HomeOptionAction.wallpaperAndStyle,
        icon: Icons.palette_outlined,
        label: 'Wallpaper & style',
        settings: settings,
      ),
      _aospPopupItem(
        key: const Key('home_option_widgets'),
        value: HomeOptionAction.widgets,
        icon: Icons.widgets_outlined,
        label: 'Widgets',
        settings: settings,
      ),
      _aospPopupItem(
        key: const Key('home_option_home_settings'),
        value: HomeOptionAction.homeSettings,
        icon: Icons.settings_outlined,
        label: 'Home settings',
        settings: settings,
      ),
    ],
  );
}

/// Shows exact AOSP `PopupContainerWithArrow` menu (`res/layout/popup_container.xml`)
/// when long-pressing or right-clicking a workspace icon, folder, or widget.
Future<ItemOptionAction?> showItemContextPopup(
  BuildContext context,
  Offset globalPosition,
  LauncherItem item,
  LauncherVisualSettings settings,
) {
  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
  final items = <PopupMenuEntry<ItemOptionAction>>[
    if (item.type == LauncherItemType.app ||
        item.type == LauncherItemType.webShortcut)
      _aospPopupItem(
        key: const Key('item_option_app_info'),
        value: ItemOptionAction.appInfo,
        icon: Icons.info_outline_rounded,
        label: 'App info',
        settings: settings,
      ),
    if (item.type == LauncherItemType.webWidget)
      _aospPopupItem(
        key: const Key('item_option_resize'),
        value: ItemOptionAction.resize,
        icon: Icons.open_in_full_rounded,
        label: 'Resize',
        settings: settings,
      ),
    _aospPopupItem(
      key: const Key('item_option_remove'),
      value: ItemOptionAction.remove,
      icon: Icons.close_rounded,
      label: 'Remove',
      settings: settings,
    ),
  ];

  return showMenu<ItemOptionAction>(
    context: context,
    color: settings.popupBackground,
    elevation: 2,
    constraints: const BoxConstraints(
      minWidth: AospThemeTokens.popupWidth,
      maxWidth: AospThemeTokens.popupWidth,
    ),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AospThemeTokens.dialogCornerRadius),
    ),
    position: RelativeRect.fromRect(
      Rect.fromLTWH(globalPosition.dx, globalPosition.dy, 1, 1),
      Offset.zero & overlay.size,
    ),
    items: items,
  );
}

/// Shows exact AOSP `PopupContainerWithArrow` menu for an app icon in All Apps.
Future<AllAppsItemAction?> showAllAppsItemPopup(
  BuildContext context,
  Offset globalPosition,
  LauncherVisualSettings settings,
) {
  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
  return showMenu<AllAppsItemAction>(
    context: context,
    color: settings.popupBackground,
    elevation: 2,
    constraints: const BoxConstraints(
      minWidth: AospThemeTokens.popupWidth,
      maxWidth: AospThemeTokens.popupWidth,
    ),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AospThemeTokens.dialogCornerRadius),
    ),
    position: RelativeRect.fromRect(
      Rect.fromLTWH(globalPosition.dx, globalPosition.dy, 1, 1),
      Offset.zero & overlay.size,
    ),
    items: [
      _aospPopupItem(
        key: const Key('all_apps_option_add_to_home'),
        value: AllAppsItemAction.addToHome,
        icon: Icons.add_to_home_screen_rounded,
        label: 'Add to Home',
        settings: settings,
      ),
      _aospPopupItem(
        key: const Key('all_apps_option_app_info'),
        value: AllAppsItemAction.appInfo,
        icon: Icons.info_outline_rounded,
        label: 'App info',
        settings: settings,
      ),
    ],
  );
}

PopupMenuItem<T> _aospPopupItem<T>({
  Key? key,
  required T value,
  required IconData icon,
  required String label,
  required LauncherVisualSettings settings,
}) {
  final textColor = settings.popupTextColor;
  return PopupMenuItem<T>(
    key: key,
    value: value,
    height: AospThemeTokens.popupRowHeight,
    padding: const EdgeInsets.symmetric(horizontal: 14),
    child: Row(
      children: [
        Icon(icon, size: 20, color: textColor),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: textColor,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Material You Wallpaper & Style bottom sheet.
class WallpaperStyleSheet extends StatelessWidget {
  const WallpaperStyleSheet({
    super.key,
    required this.settings,
    required this.onSettingsChanged,
  });

  final LauncherVisualSettings settings;
  final ValueChanged<LauncherVisualSettings> onSettingsChanged;

  @override
  Widget build(BuildContext context) {
    final localTheme = ThemeData(
      useMaterial3: true,
      brightness: settings.isDarkSurface ? Brightness.dark : Brightness.light,
      colorSchemeSeed: settings.primaryColor,
    );
    final handleColor = settings.isDarkSurface
        ? settings.outlineVariant
        : settings.widgetPickerCollapseHandle;

    return Theme(
      data: localTheme,
      child: Material(
        color: settings.folderBackground,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AospThemeTokens.dialogCornerRadius),
        ),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          top: false,
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: 1.0,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        key: const Key('wallpaper_sheet_handle'),
                        width: AospThemeTokens.sheetHandleWidth,
                        height: AospThemeTokens.sheetHandleHeight,
                        decoration: BoxDecoration(
                          color: handleColor,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Wallpaper & style',
                      style: TextStyle(
                        color: settings.onSurface,
                        fontSize: 22,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Column(
                      children: [
                        for (var row = 0;
                            row < AospWallpaperPreset.values.length;
                            row += 2) ...[
                          if (row > 0) const SizedBox(height: 12),
                          Row(
                            children: [
                              for (var col = 0; col < 2; col++) ...[
                                if (col > 0) const SizedBox(width: 12),
                                if (row + col <
                                    AospWallpaperPreset.values.length)
                                  Expanded(
                                    child: _buildWallpaperPresetCard(
                                      context,
                                      AospWallpaperPreset.values[row + col],
                                    ),
                                  )
                                else
                                  const Expanded(child: SizedBox.shrink()),
                              ],
                            ],
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 14),
                    SwitchListTile(
                      key: const Key('wallpaper_dark_theme_switch'),
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        'Dark theme',
                        style: TextStyle(
                          color: settings.onSurface,
                          fontSize: 16,
                        ),
                      ),
                      value: settings.isDarkSurface,
                      onChanged: (value) {
                        onSettingsChanged(
                          settings.copyWith(isDarkSurface: value),
                        );
                        Navigator.of(context).pop();
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWallpaperPresetCard(
    BuildContext context,
    AospWallpaperPreset preset,
  ) {
    final isSelected = settings.wallpaper == preset;
    final cardSurface = settings.isDarkSurface
        ? settings.surfaceContainerHigh
        : settings.widgetPickerSecondarySurface;
    final selectedBorder =
        settings.isDarkSurface ? preset.accent : settings.primaryColor;

    return Material(
      color: cardSurface,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('wallpaper_preset_${preset.id}'),
        onTap: () {
          onSettingsChanged(settings.copyWith(wallpaper: preset));
          Navigator.of(context).pop();
        },
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isSelected ? selectedBorder : Colors.transparent,
              width: 2,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: 46,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [preset.blobA, preset.blobB],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                preset.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: settings.onSurface,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
