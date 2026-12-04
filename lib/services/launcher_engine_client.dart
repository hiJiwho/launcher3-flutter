import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io' show Directory, File, Platform, Process;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/launcher_item.dart';

typedef EngineRpcTransport = Future<String> Function(String requestJson);

/// Connects Flutter UI to the verbatim AOSP Launcher3 Java/Kotlin engine:
/// - Android: MethodChannel('com.launcher3.flutter/engine')
/// - macOS / Windows: stdio JSON-RPC to launcher3-engine.jar
/// - Fallback: deterministic in-memory workspace when JRE/JAR is absent
class LauncherEngineClient {
  LauncherEngineClient({
    MethodChannel? channel,
    EngineRpcTransport? rpcTransport,
    this.enableProcessSpawn = true,
  })  : _channel = channel ?? const MethodChannel('com.launcher3.flutter/engine'),
        _customTransport = rpcTransport;

  final MethodChannel _channel;
  final EngineRpcTransport? _customTransport;
  final bool enableProcessSpawn;

  EngineBackend _backend = EngineBackend.standaloneFallback;
  Process? _jvmProcess;
  StreamSubscription<String>? _stdoutSub;
  final Queue<Completer<String>> _pendingReplies = Queue<Completer<String>>();
  Future<void> _rpcMutex = Future<void>.value();

  late _FallbackWorkspaceMirror _fallback;
  bool _initialized = false;

  EngineBackend get backend => _backend;

  Future<EngineWorkspaceState> connect() async {
    if (_initialized) {
      return getState();
    }
    _fallback = _FallbackWorkspaceMirror();

    if (_customTransport != null) {
      _backend = EngineBackend.androidJava;
      _initialized = true;
      return getState();
    }

    if (!kIsWeb && Platform.isAndroid) {
      try {
        final raw = await _channel.invokeMethod<String>(
          'callEngine',
          {'request': jsonEncode({'method': 'ping'})},
        );
        if (raw != null) {
          final parsed = jsonDecode(raw) as Map<String, dynamic>;
          if (parsed['ok'] == true) {
            _backend = EngineBackend.androidJava;
            _initialized = true;
            return await getState();
          }
        }
      } on PlatformException {
        // Fallback below.
      } on MissingPluginException {
        // Fallback below.
      }
    }

    if (enableProcessSpawn &&
        !kIsWeb &&
        (Platform.isMacOS || Platform.isWindows || Platform.isLinux)) {
      final started = await _tryStartJvmEngine();
      if (started) {
        _backend = EngineBackend.jvmStdio;
        _initialized = true;
        return getState();
      }
    }

    _backend = EngineBackend.standaloneFallback;
    _initialized = true;
    return _fallback.state(_backend);
  }

  Future<bool> _tryStartJvmEngine() async {
    final jarPath = _locateEngineJar();
    if (jarPath == null) {
      return false;
    }

    try {
      final process = await Process.start('java', ['-jar', jarPath, '--stdio']);
      _jvmProcess = process;
      _stdoutSub = process.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((line) {
        if (_pendingReplies.isNotEmpty) {
          _pendingReplies.removeFirst().complete(line);
        }
      }, onDone: () {
        while (_pendingReplies.isNotEmpty) {
          _pendingReplies
              .removeFirst()
              .completeError(StateError('JVM engine terminated'));
        }
      });

      final ping = await _sendJvmRpc(jsonEncode({'method': 'ping'}));
      final parsed = jsonDecode(ping) as Map<String, dynamic>;
      return parsed['ok'] == true;
    } catch (_) {
      await dispose();
      return false;
    }
  }

  String? _locateEngineJar() {
    final exeDir = File(Platform.resolvedExecutable).parent;
    final candidates = <String>[
      '${exeDir.path}/launcher3-engine.jar',
      '${exeDir.path}/data/launcher3-engine.jar',
      '${exeDir.parent.path}/Resources/launcher3-engine.jar',
      '${Directory.current.path}/engine/build/libs/launcher3-engine.jar',
      '${Directory.current.path}/../engine/build/libs/launcher3-engine.jar',
    ];
    for (final path in candidates) {
      if (File(path).existsSync()) {
        return path;
      }
    }
    return null;
  }

  Future<String> _sendJvmRpc(String requestJson) {
    final next = _rpcMutex.then((_) async {
      final process = _jvmProcess;
      if (process == null) {
        throw StateError('JVM engine process not running');
      }
      final completer = Completer<String>();
      _pendingReplies.addLast(completer);
      process.stdin.writeln(requestJson);
      await process.stdin.flush();
      return completer.future.timeout(const Duration(seconds: 5));
    });
    _rpcMutex = next.then((_) {}, onError: (_) {});
    return next;
  }

  Future<Map<String, dynamic>> _callRpc(Map<String, dynamic> request) async {
    final encoded = jsonEncode(request);
    if (_customTransport != null) {
      final raw = await _customTransport(encoded);
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    }

    if (_backend == EngineBackend.androidJava) {
      final raw = await _channel.invokeMethod<String>(
        'callEngine',
        {'request': encoded},
      );
      return Map<String, dynamic>.from(jsonDecode(raw ?? '{}') as Map);
    }

    if (_backend == EngineBackend.jvmStdio) {
      final raw = await _sendJvmRpc(encoded);
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    }

    return _fallback.handle(request, _backend);
  }

  Future<EngineWorkspaceState> getState() async {
    final res = await _callRpc({'method': 'getState'});
    return EngineWorkspaceState.fromJson(res, _backend);
  }

  Future<EngineWorkspaceState> initGrid({
    required int countX,
    required int countY,
    required int cellWidth,
    required int cellHeight,
    int hotseatCount = 4,
  }) async {
    final res = await _callRpc({
      'method': 'initGrid',
      'countX': countX,
      'countY': countY,
      'cellWidth': cellWidth,
      'cellHeight': cellHeight,
      'hotseatCount': hotseatCount,
    });
    return EngineWorkspaceState.fromJson(res, _backend);
  }

  Future<EngineWorkspaceState> addItem({
    required String title,
    required int itemType,
    int screenId = 0,
    int cellX = -1,
    int cellY = -1,
    int spanX = 1,
    int spanY = 1,
    String? packageName,
    String? url,
    String? iconBase64,
    int colorValue = 0xFF4285F4,
  }) async {
    final res = await _callRpc({
      'method': 'addItem',
      'title': title,
      'itemType': itemType,
      'screenId': screenId,
      'cellX': cellX,
      'cellY': cellY,
      'spanX': spanX,
      'spanY': spanY,
      'packageName': packageName,
      'url': url,
      'iconBase64': iconBase64,
      'colorValue': colorValue,
    });
    return EngineWorkspaceState.fromJson(res, _backend);
  }

  Future<EngineWorkspaceState> removeItem(int itemId) async {
    final res = await _callRpc({'method': 'removeItem', 'itemId': itemId});
    return EngineWorkspaceState.fromJson(res, _backend);
  }

  Future<ReorderPreviewResult> previewReorder({
    required int itemId,
    required int targetScreenId,
    required int pixelX,
    required int pixelY,
  }) async {
    final res = await _callRpc({
      'method': 'previewReorder',
      'itemId': itemId,
      'targetScreenId': targetScreenId,
      'pixelX': pixelX,
      'pixelY': pixelY,
    });
    return ReorderPreviewResult.fromJson(res);
  }

  Future<EngineWorkspaceState> commitReorder({
    required int itemId,
    required int targetScreenId,
    required int pixelX,
    required int pixelY,
  }) async {
    final res = await _callRpc({
      'method': 'commitReorder',
      'itemId': itemId,
      'targetScreenId': targetScreenId,
      'pixelX': pixelX,
      'pixelY': pixelY,
    });
    return EngineWorkspaceState.fromJson(res, _backend);
  }

  Future<EngineWorkspaceState> resizeItem({
    required int itemId,
    required int spanX,
    required int spanY,
  }) async {
    final res = await _callRpc({
      'method': 'resizeItem',
      'itemId': itemId,
      'spanX': spanX,
      'spanY': spanY,
    });
    return EngineWorkspaceState.fromJson(res, _backend);
  }

  Future<EngineWorkspaceState> createFolder({
    required String title,
    int? targetItemId,
    int? draggedItemId,
    int screenId = 0,
  }) async {
    final res = await _callRpc({
      'method': 'createFolder',
      'title': title,
      'targetItemId': targetItemId ?? -1,
      'draggedItemId': draggedItemId ?? -1,
      'screenId': screenId,
    });
    return EngineWorkspaceState.fromJson(res, _backend);
  }

  Future<EngineWorkspaceState> addToFolder({
    required int folderId,
    int? itemId,
    String? title,
    String? url,
    int colorValue = 0xFF0EA5E9,
  }) async {
    final res = await _callRpc({
      'method': 'addToFolder',
      'folderId': folderId,
      'itemId': itemId ?? -1,
      'title': title ?? 'Shortcut',
      'url': url,
      'colorValue': colorValue,
    });
    return EngineWorkspaceState.fromJson(res, _backend);
  }

  Future<EngineWorkspaceState> addScreen() async {
    final res = await _callRpc({'method': 'addScreen'});
    return EngineWorkspaceState.fromJson(res, _backend);
  }

  Future<List<String>> sortLabels(List<String> labels) async {
    final res = await _callRpc({'method': 'sortLabels', 'labels': labels});
    final raw = res['labels'] as List<dynamic>? ?? labels;
    return raw.map((e) => e.toString()).toList();
  }

  Future<void> dispose() async {
    await _stdoutSub?.cancel();
    _stdoutSub = null;
    _jvmProcess?.kill();
    _jvmProcess = null;
  }
}

/// Deterministic fallback state used only when running without JVM/Android host
/// (e.g., flutter test). Mirrors LauncherEngine's default seed layout.
class _FallbackWorkspaceMirror {
  int _countX = 4;
  int _countY = 5;
  int _cellWidth = 96;
  int _cellHeight = 110;
  final List<int> _screenOrder = [0];
  int _nextId = 20;

  final List<LauncherItem> _items = [
    const LauncherItem(
      id: 1,
      title: 'Google Weather',
      itemType: AospFavorites.itemTypeCustomAppWidget,
      url: 'https://www.google.com/search?q=weather',
      colorValue: 0xFF3B82F6,
      cellX: 0,
      cellY: 0,
      spanX: 4,
      spanY: 1,
      minSpanX: 2,
      minSpanY: 1,
    ),
    const LauncherItem(
      id: 2,
      title: 'Hacker News',
      itemType: AospFavorites.itemTypeCustomAppWidget,
      url: 'https://news.ycombinator.com',
      colorValue: 0xFFFF6600,
      cellX: 0,
      cellY: 1,
      spanX: 2,
      spanY: 2,
      minSpanX: 2,
      minSpanY: 1,
    ),
    const LauncherItem(
      id: 3,
      title: 'Google',
      itemType: AospFavorites.itemTypeDeepShortcut,
      url: 'https://www.google.com',
      colorValue: 0xFF4285F4,
      cellX: 2,
      cellY: 1,
    ),
    const LauncherItem(
      id: 4,
      title: 'YouTube',
      itemType: AospFavorites.itemTypeDeepShortcut,
      url: 'https://www.youtube.com',
      colorValue: 0xFFFF0000,
      cellX: 3,
      cellY: 1,
    ),
    const LauncherItem(
      id: 5,
      title: 'GitHub',
      itemType: AospFavorites.itemTypeDeepShortcut,
      url: 'https://github.com',
      colorValue: 0xFF6E5494,
      cellX: 2,
      cellY: 2,
    ),
    const LauncherItem(
      id: 6,
      title: 'Flutter',
      itemType: AospFavorites.itemTypeDeepShortcut,
      url: 'https://flutter.dev',
      colorValue: 0xFF02569B,
      cellX: 3,
      cellY: 2,
    ),
    const LauncherItem(
      id: 7,
      title: 'Web Tools',
      itemType: AospFavorites.itemTypeFolder,
      colorValue: 0xFF0EA5E9,
      cellX: 0,
      cellY: 3,
      folderCountX: 3,
      folderCountY: 1,
      previewItemIds: [8, 9, 10],
      folderItems: [
        LauncherItem(
          id: 8,
          title: 'MDN',
          itemType: AospFavorites.itemTypeDeepShortcut,
          container: 7,
          url: 'https://developer.mozilla.org',
          colorValue: 0xFF1D4ED8,
          cellX: 0,
          cellY: 0,
        ),
        LauncherItem(
          id: 9,
          title: 'pub.dev',
          itemType: AospFavorites.itemTypeDeepShortcut,
          container: 7,
          url: 'https://pub.dev',
          colorValue: 0xFF0284C7,
          cellX: 1,
          cellY: 0,
        ),
        LauncherItem(
          id: 10,
          title: 'AOSP',
          itemType: AospFavorites.itemTypeDeepShortcut,
          container: 7,
          url: 'https://cs.android.com',
          colorValue: 0xFF16A34A,
          cellX: 2,
          cellY: 0,
        ),
      ],
    ),
  ];

  final List<LauncherItem> _hotseat = const [
    LauncherItem(
      id: 11,
      title: 'Web',
      itemType: AospFavorites.itemTypeDeepShortcut,
      container: AospFavorites.containerHotseat,
      url: 'https://www.google.com',
      colorValue: 0xFF2563EB,
      cellX: 0,
      screenId: 0,
    ),
    LauncherItem(
      id: 12,
      title: 'Gmail',
      itemType: AospFavorites.itemTypeDeepShortcut,
      container: AospFavorites.containerHotseat,
      url: 'https://mail.google.com',
      colorValue: 0xFFEA4335,
      cellX: 1,
      screenId: 1,
    ),
    LauncherItem(
      id: 13,
      title: 'Docs',
      itemType: AospFavorites.itemTypeDeepShortcut,
      container: AospFavorites.containerHotseat,
      url: 'https://docs.google.com',
      colorValue: 0xFF0F9D58,
      cellX: 2,
      screenId: 2,
    ),
  ];

  EngineWorkspaceState state(EngineBackend backend) {
    return EngineWorkspaceState(
      countX: _countX,
      countY: _countY,
      cellWidth: _cellWidth,
      cellHeight: _cellHeight,
      screenOrder: List<int>.from(_screenOrder),
      items: List<LauncherItem>.from(_items),
      hotseatItems: List<LauncherItem>.from(_hotseat),
      backend: backend,
    );
  }

  Map<String, dynamic> handle(Map<String, dynamic> req, EngineBackend backend) {
    final method = req['method'] as String? ?? '';
    switch (method) {
      case 'initGrid':
        _countX = (req['countX'] as num?)?.toInt() ?? _countX;
        _countY = (req['countY'] as num?)?.toInt() ?? _countY;
        _cellWidth = (req['cellWidth'] as num?)?.toInt() ?? _cellWidth;
        _cellHeight = (req['cellHeight'] as num?)?.toInt() ?? _cellHeight;
        break;
      case 'addItem':
        final screenId = (req['screenId'] as num?)?.toInt() ?? _screenOrder.first;
        final spanX = (req['spanX'] as num?)?.toInt() ?? 1;
        final spanY = (req['spanY'] as num?)?.toInt() ?? 1;
        final spot = _findVacantSpot(screenId, spanX, spanY);
        _items.add(LauncherItem(
          id: _nextId++,
          title: (req['title'] as String?) ?? 'Untitled',
          itemType: (req['itemType'] as num?)?.toInt() ??
              AospFavorites.itemTypeDeepShortcut,
          screenId: spot.screenId,
          cellX: spot.cellX,
          cellY: spot.cellY,
          spanX: spanX,
          spanY: spanY,
          packageName: req['packageName'] as String?,
          url: req['url'] as String?,
          iconBase64: req['iconBase64'] as String?,
          colorValue: (req['colorValue'] as num?)?.toInt() ?? 0xFF4285F4,
        ));
        break;
      case 'removeItem':
        final itemId = (req['itemId'] as num?)?.toInt() ?? -1;
        _items.removeWhere((item) => item.id == itemId);
        break;
      case 'createFolder':
        final screenId = (req['screenId'] as num?)?.toInt() ?? _screenOrder.first;
        final spot = _findVacantSpot(screenId, 1, 1);
        _items.add(LauncherItem(
          id: _nextId++,
          title: (req['title'] as String?) ?? 'Folder',
          itemType: AospFavorites.itemTypeFolder,
          screenId: spot.screenId,
          cellX: spot.cellX,
          cellY: spot.cellY,
          colorValue: 0xFF6366F1,
        ));
        break;
      case 'addScreen':
        _screenOrder.add(_screenOrder.last + 1);
        break;
      case 'previewReorder':
        final itemId = (req['itemId'] as num?)?.toInt() ?? -1;
        final px = (req['pixelX'] as num?)?.toInt() ?? 0;
        final py = (req['pixelY'] as num?)?.toInt() ?? 0;
        final cx = (px ~/ _cellWidth).clamp(0, _countX - 1);
        final cy = (py ~/ _cellHeight).clamp(0, _countY - 1);
        return {
          'ok': true,
          'isSolution': true,
          'targetCellX': cx,
          'targetCellY': cy,
          'targetSpanX': 1,
          'targetSpanY': 1,
          'placements': [
            {'id': itemId, 'cellX': cx, 'cellY': cy, 'spanX': 1, 'spanY': 1},
          ],
        };
      case 'commitReorder':
        final itemId = (req['itemId'] as num?)?.toInt() ?? -1;
        final screenId = (req['targetScreenId'] as num?)?.toInt() ?? 0;
        final px = (req['pixelX'] as num?)?.toInt() ?? 0;
        final py = (req['pixelY'] as num?)?.toInt() ?? 0;
        final cx = (px ~/ _cellWidth).clamp(0, _countX - 1);
        final cy = (py ~/ _cellHeight).clamp(0, _countY - 1);
        final idx = _items.indexWhere((i) => i.id == itemId);
        if (idx >= 0) {
          _items[idx] = _items[idx].copyWith(
            screenId: screenId,
            cellX: cx,
            cellY: cy,
          );
        }
        break;
      case 'sortLabels':
        final raw = req['labels'] as List<dynamic>? ?? const [];
        final sorted = raw.map((e) => e.toString()).toList()..sort();
        return {'ok': true, 'labels': sorted};
    }

    return {
      'ok': true,
      'countX': _countX,
      'countY': _countY,
      'cellWidth': _cellWidth,
      'cellHeight': _cellHeight,
      'screenOrder': _screenOrder,
      'items': _items.map((e) => e.toJson()).toList(),
      'hotseatItems': _hotseat.map((e) => e.toJson()).toList(),
    };
  }

  ({int screenId, int cellX, int cellY}) _findVacantSpot(
    int preferredScreen,
    int spanX,
    int spanY,
  ) {
    final screenItems = _items.where((i) => i.screenId == preferredScreen).toList();
    for (var y = 0; y <= _countY - spanY; y++) {
      for (var x = 0; x <= _countX - spanX; x++) {
        final overlaps = screenItems.any((item) {
          return x < item.cellX + item.spanX &&
              x + spanX > item.cellX &&
              y < item.cellY + item.spanY &&
              y + spanY > item.cellY;
        });
        if (!overlaps) {
          return (screenId: preferredScreen, cellX: x, cellY: y);
        }
      }
    }
    final nextScreen = _screenOrder.last + 1;
    _screenOrder.add(nextScreen);
    return (screenId: nextScreen, cellX: 0, cellY: 0);
  }
}
