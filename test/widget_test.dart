import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:launcher3_app/main.dart';
import 'package:launcher3_app/models/launcher_item.dart';
import 'package:launcher3_app/screens/home_screen.dart';
import 'package:launcher3_app/services/launcher_engine_client.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('HomeScreen renders AOSP grid widgets, folder, and hotseat dock',
      (WidgetTester tester) async {
    final engine = LauncherEngineClient(enableProcessSpawn: false);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: HomeScreen(engineClient: engine),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('engine_backend_badge')), findsOneWidget);
    expect(find.text('Google Weather'), findsOneWidget);
    expect(find.text('Hacker News'), findsOneWidget);
    expect(find.text('Web Tools'), findsOneWidget);
    expect(find.byKey(const Key('open_all_apps_button')), findsOneWidget);
  });

  testWidgets('Folder dialog opens and displays AOSP FolderGridOrganizer items',
      (WidgetTester tester) async {
    final engine = LauncherEngineClient(enableProcessSpawn: false);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: HomeScreen(engineClient: engine),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Web Tools'));
    await tester.pumpAndSettle();

    expect(find.text('MDN'), findsOneWidget);
    expect(find.text('pub.dev'), findsOneWidget);
    expect(find.text('AOSP'), findsOneWidget);
  });

  testWidgets('AllAppsDrawer opens and filters items by search query',
      (WidgetTester tester) async {
    await tester.pumpWidget(const Launcher3App());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('open_all_apps_button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('all_apps_search_field')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('all_apps_search_field')),
      'GitHub',
    );
    await tester.pumpAndSettle();

    expect(find.text('GitHub'), findsAtLeastNWidgets(1));
  });

  testWidgets('User can add website shortcut, website widget, and folder',
      (WidgetTester tester) async {
    final engine = LauncherEngineClient(enableProcessSpawn: false);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: HomeScreen(engineClient: engine),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('add_web_shortcut_button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('add_item_title_field')),
      'Naver',
    );
    await tester.enterText(
      find.byKey(const Key('add_item_url_field')),
      'naver.com',
    );
    await tester.tap(find.byKey(const Key('add_item_confirm_button')));
    await tester.pumpAndSettle();
    expect(find.text('Naver'), findsOneWidget);

    await tester.tap(find.byKey(const Key('add_web_widget_button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('add_item_title_field')),
      'My Dashboard',
    );
    await tester.enterText(
      find.byKey(const Key('add_item_url_field')),
      'https://example.org',
    );
    await tester.tap(find.byKey(const Key('add_item_confirm_button')));
    await tester.pumpAndSettle();
    expect(find.text('My Dashboard'), findsOneWidget);

    await tester.tap(find.byKey(const Key('create_folder_button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('create_folder_title_field')),
      'Study',
    );
    await tester.tap(find.byKey(const Key('create_folder_confirm_button')));
    await tester.pumpAndSettle();
    expect(find.text('Study'), findsOneWidget);
  });

  test('LauncherEngineClient communicates via JSON-RPC transport', () async {
    final recordedMethods = <String>[];
    final client = LauncherEngineClient(
      rpcTransport: (requestJson) async {
        final map = jsonDecode(requestJson) as Map<String, dynamic>;
        recordedMethods.add(map['method'] as String);
        return jsonEncode({
          'ok': true,
          'countX': 4,
          'countY': 5,
          'cellWidth': 96,
          'cellHeight': 110,
          'screenOrder': [0],
          'items': [
            {
              'id': 42,
              'title': 'AOSP',
              'itemType': AospFavorites.itemTypeDeepShortcut,
              'cellX': 1,
              'cellY': 2,
              'spanX': 1,
              'spanY': 1,
            },
          ],
          'hotseatItems': const [],
        });
      },
    );

    final state = await client.connect();
    expect(state.backend, EngineBackend.androidJava);
    expect(state.items.single.id, 42);
    expect(state.items.single.cellX, 1);
    expect(state.items.single.cellY, 2);
    expect(recordedMethods, ['getState']);
  });
}
