import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/games/game_budget.dart';
import '../core/games/game_library_store.dart';
import '../core/games/game_scanner.dart';
import '../core/games/local_game.dart';
import '../core/games/rawg_client.dart';
import '../core/system/platform_services.dart';

class GameLibraryController extends ChangeNotifier {
  GameLibraryController({
    GameLibraryStore? store,
    GameScanner? scanner,
    GameLauncher? launcher,
    RawgClient? rawgClient,
    DateTime Function()? now,
  }) : _store = store ?? GameLibraryStore(),
       _scanner = scanner ?? const GameScanner(),
       _launcher = launcher ?? PlatformServices.instance.games,
       _rawgClient = rawgClient ?? RawgClient(),
       _now = now ?? DateTime.now {
    _exits = _launcher.exits.listen(_onExit);
  }

  final GameLibraryStore _store;
  final GameScanner _scanner;
  final GameLauncher _launcher;
  final RawgClient _rawgClient;
  final DateTime Function() _now;
  late final StreamSubscription<GameExit> _exits;
  var _preferences = const GamePreferences();
  var _installations = <GameInstallation>[];
  var _games = <LocalGame>[];
  var _scanning = false;
  var _unreadable = false;
  var _starting = false;
  var _disposed = false;
  String? _activeLaunch;
  LocalGame? _activeGame;
  GameLease? _lease;
  String? _error;
  String? _notice;

  GamePreferences get preferences => _preferences;
  List<LocalGame> get games => _games;
  List<LocalGame> get visibleGames =>
      _games.where((game) => game.visibleToFamily).toList();
  bool get scanning => _scanning;
  bool get unreadable => _unreadable;
  bool get playing => _starting || _activeLaunch != null;
  LocalGame? get activeGame => _activeGame;
  String? get error => _error;
  String? get notice => _notice;

  void clearError() {
    _error = null;
    notifyListeners();
  }

  void clearNotice() {
    _notice = null;
    notifyListeners();
  }

  Future<void> load() async {
    try {
      _preferences = _store.loadPreferences();
      await rescan();
    } catch (error) {
      _error = '读取游戏库失败：${_describe(error)}';
      notifyListeners();
    }
  }

  Future<void> setRoot(String path) async {
    if (_disposed || playing || _scanning) {
      return;
    }
    savePreferences(_preferences.copyWith(root: path));
    if (_preferences.root == path) {
      _installations = [];
      _games = [];
      await rescan();
    }
  }

  Future<void> rescan() async {
    if (_scanning || playing) {
      return;
    }
    _scanning = true;
    _error = null;
    notifyListeners();
    try {
      final result = await _scanner.scan(_preferences.root);
      if (!_disposed) {
        _installations = result.games;
        _unreadable = result.unreadable;
        _refreshGames();
      }
    } catch (error) {
      _error = '扫描游戏失败：${_describe(error)}';
    } finally {
      _scanning = false;
      notifyListeners();
    }
  }

  void savePreferences(GamePreferences preferences) {
    if (playing) {
      return;
    }
    try {
      _store.savePreferences(preferences);
      _preferences = preferences;
      _error = null;
    } catch (error) {
      _error = '保存游戏设置失败：${_describe(error)}';
    }
    notifyListeners();
  }

  Future<void> activateGame() async {
    if (_activeLaunch == null) {
      return;
    }
    try {
      if (!await _launcher.activate() && _activeLaunch != null) {
        _notice = '游戏窗口还未出现，或 Windows 暂时无法将它切到前台。';
        notifyListeners();
      }
    } catch (error) {
      _error = '返回游戏失败：${_describe(error)}';
      notifyListeners();
    }
  }

  void setExecutable(LocalGame game, String path) {
    if (!playing && game.installation.executables.contains(path)) {
      _change('保存启动程序', () => _store.setExecutable(game.id, path));
    }
  }

  void setFamilyAllowed(LocalGame game, bool allowed) {
    if (!playing && (!allowed || game.canLaunch)) {
      _change('保存家庭可见性', () => _store.setFamilyAllowed(game.id, allowed));
    }
  }

  void toggleFavorite(LocalGame game) {
    _change('保存游戏收藏', () => _store.setFavorite(game.id, !game.record.favorite));
  }

  Future<List<GameMetadata>> searchMetadata(
    String title, {
    String proxy = '',
  }) async {
    if (_preferences.rawgApiKey.isEmpty) {
      throw const FormatException('请先在「设置 → 资料匹配」配置 RAWG。');
    }
    return _rawgClient.search(
      title: title,
      apiKey: _preferences.rawgApiKey,
      proxy: proxy,
    );
  }

  Future<List<GameMetadata>> testRawgConnection({
    required String apiKey,
    String proxy = '',
  }) => _rawgClient.search(
    title: 'Super Mario Odyssey',
    apiKey: apiKey,
    proxy: proxy,
  );

  Future<GameMetadata> completeMetadata(
    GameMetadata game, {
    String proxy = '',
  }) async {
    if (game.source != GameMetadataSource.rawg ||
        _preferences.rawgApiKey.isEmpty) {
      return game;
    }
    return _rawgClient.loadDetails(
      game: game,
      apiKey: _preferences.rawgApiKey,
      proxy: proxy,
    );
  }

  void applyMetadata(LocalGame game, GameMetadata metadata) =>
      _change('保存游戏资料', () => _store.setMetadata(game.id, metadata));

  Future<bool> saveLocalMetadata(
    LocalGame game, {
    required String title,
    String description = '',
    String platforms = '',
    int? year,
    String? coverSourcePath,
    String? backdropSourcePath,
    bool removeCover = false,
    bool removeBackdrop = false,
  }) async {
    if (playing || _disposed) {
      return false;
    }
    try {
      final updated = await _scanner.saveLocalMetadata(
        installation: game.installation,
        title: title,
        description: description,
        platforms: platforms,
        year: year,
        coverSourcePath: coverSourcePath,
        backdropSourcePath: backdropSourcePath,
        removeCover: removeCover,
        removeBackdrop: removeBackdrop,
      );
      if (_disposed) {
        return false;
      }
      _installations = [
        for (final item in _installations)
          item.id == updated.id ? updated : item,
      ];
      _refreshGames();
      _error = null;
      notifyListeners();
      return true;
    } catch (error) {
      _error = '保存游戏本地资料失败：${_describe(error)}';
      notifyListeners();
      return false;
    }
  }

  void _change(String label, VoidCallback save) {
    try {
      save();
      _refreshGames();
      _error = null;
    } catch (error) {
      _error = '$label失败：${_describe(error)}';
    }
    notifyListeners();
  }

  void _refreshGames() {
    final records = _store.loadRecords();
    _games = List.unmodifiable([
      for (final installation in _installations)
        LocalGame(installation, records[installation.id] ?? const GameRecord()),
    ]);
  }

  Future<bool> launch(
    LocalGame requested, {
    GameCountdownColors? colors,
  }) async {
    if (playing || _scanning) {
      return false;
    }
    final game = _games.where((game) => game.id == requested.id).firstOrNull;
    if (game == null || !game.visibleToFamily) {
      _error = '启动游戏失败：这款游戏尚未在设置中允许游玩。';
      notifyListeners();
      return false;
    }
    _starting = true;
    _error = null;
    _notice = null;
    notifyListeners();

    GameLease? lease;
    try {
      final executable = await _scanner.checkedExecutable(
        game,
        _preferences.root,
      );
      if (_disposed) {
        return false;
      }
      final now = _now();
      final id =
          '${now.microsecondsSinceEpoch}-${Random.secure().nextInt(1 << 31)}';
      if (!_preferences.unlimitedPlay) {
        lease = _store.reserve(id, _preferences, now);
      }
      _activeLaunch = id;
      _activeGame = game;
      _lease = lease;
      await _launcher.launch(
        id: id,
        executable: executable,
        playMilliseconds: lease?.playMilliseconds,
        saveMilliseconds: GameLease.saveWindow.inMilliseconds,
        colors: colors,
      );
    } catch (error) {
      _activeLaunch = null;
      _activeGame = null;
      _lease = null;
      if (lease != null && !_disposed) {
        try {
          _store.cancelReservation(lease);
        } catch (storeError) {
          _error = '恢复游戏额度失败：${_describe(storeError)}';
        }
      }
      _error ??= '启动游戏失败：${_describe(error)}';
      return false;
    } finally {
      _starting = false;
      notifyListeners();
    }
    if (!_disposed) {
      _change('记录游玩时间', () => _store.recordLaunch(game.id, _now()));
    }
    return true;
  }

  void _onExit(GameExit event) {
    if (_disposed || event.id != _activeLaunch) {
      return;
    }
    final lease = _lease;
    _activeLaunch = null;
    _activeGame = null;
    _lease = null;
    _notice = event.forced ? '时间到，游戏已结束。' : null;
    if (lease != null) {
      try {
        _store.settle(lease, max(0, event.elapsedMilliseconds), _now());
      } catch (error) {
        _error = '保存游戏时长失败：${_describe(error)}';
      }
    }
    notifyListeners();
  }

  static Object _describe(Object error) => switch (error) {
    FormatException(:final message) => message,
    PlatformException(:final code, :final message) => message ?? code,
    _ => error,
  };

  @override
  void notifyListeners() {
    if (!_disposed) {
      super.notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_exits.cancel());
    _store.dispose();
    super.dispose();
  }
}
