import 'package:material_ui/material_ui.dart';

import 'screens/home_screen.dart';

void main() {
  runApp(const Launcher3App());
}

class Launcher3App extends StatelessWidget {
  const Launcher3App({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Launcher3 Flutter',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorSchemeSeed: const Color(0xFF4285F4),
      ),
      home: const HomeScreen(),
    );
  }
}
