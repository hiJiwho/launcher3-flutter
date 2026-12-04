import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import 'screens/home_screen.dart';
import 'theme/aosp_theme.dart';

void main() {
  runApp(const Launcher3App());
}

class _AospScrollBehavior extends MaterialScrollBehavior {
  const _AospScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
      };
}

class Launcher3App extends StatelessWidget {
  const Launcher3App({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Launcher3',
      debugShowCheckedModeBanner: false,
      scrollBehavior: const _AospScrollBehavior(),
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorSchemeSeed: AospThemeTokens.systemPrimaryDark,
        scaffoldBackgroundColor: AospThemeTokens.systemSurfaceDark,
      ),
      home: const HomeScreen(),
    );
  }
}
