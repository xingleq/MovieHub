import 'dart:async';
import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/games/local_game.dart';
import '../core/media/media_group.dart';
import '../core/media/media_item.dart';
import '../core/system/platform_services.dart';
import '../theme/app_assets.dart';
import '../theme/app_tokens.dart';
import '../ui/catalog/media_category.dart';
import '../ui/detail/media_detail_view.dart';
import '../ui/detail/series_detail_view.dart';
import '../ui/games/game_card.dart';
import '../ui/pages/catalog_page.dart';
import '../ui/pages/gacha_page.dart';
import '../ui/pages/games_page.dart';
import '../ui/pages/home_page.dart';
import '../ui/pages/home/widgets/lego_nav_bar.dart';
import '../ui/pages/settings_page.dart';
import '../ui/player/player_page.dart';
import '../ui/widgets/gamepad_actions.dart';
import '../ui/widgets/gamepad_hints.dart';
import '../ui/widgets/gamepad_keyboard.dart';
import '../ui/widgets/manual_match_dialog.dart';
import '../ui/widgets/window_control_buttons.dart';
import 'app_section.dart';
import 'gacha_packs_controller.dart';
import 'game_library_controller.dart';
import 'library_controller.dart';
import 'library_scope.dart';
import 'library_search.dart';
import 'settings_controller.dart';
import 'settings_scope.dart';

/// Persistent shell: candy background + capsule nav on the left, the active
/// section (or a movie/series detail overlay) on the right. Owns the
/// ephemeral navigation state; the controllers are created in [MovieHubApp].
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.library, required this.settings});

  final LibraryController library;
  final SettingsController settings;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  late final LibraryController _library;
  late final SettingsController _settings;
  late final _gachaPacks = GachaPacksController();
  late final _games = GameLibraryController();
  final _sectionFocus = {
    for (final section in AppSection.values)
      section: FocusScopeNode(
        debugLabel: section.name,
        directionalTraversalEdgeBehavior: TraversalEdgeBehavior.parentScope,
      ),
  };
  final _navigationFocus = FocusScopeNode(
    debugLabel: 'top navigation',
    directionalTraversalEdgeBehavior: TraversalEdgeBehavior.parentScope,
  );
  final _detailFocus = FocusScopeNode(
    debugLabel: 'media details',
    directionalTraversalEdgeBehavior: TraversalEdgeBehavior.parentScope,
  );
  final _playerGamepad = StreamController<GamepadButton>.broadcast(sync: true);
  final _gamepadHints = GamepadHintActivity();
  late final StreamSubscription<GamepadButton> _gamepadSubscription;
  late final StreamSubscription<bool> _gamepadConnectionSubscription;
  FocusNode? _focusBeforeDetail;
  FocusNode? _focusBeforePlayer;
  FocusNode? _focusBeforeGame;
  FocusHighlightStrategy? _previousHighlightStrategy;
  var _section = AppSection.home;
  var _sectionDirection = 1;
  MediaIdentity? _detailIdentity;
  String? _detailSeriesKey;
  MediaItem? _playerItem;
  Duration? _playerStartAt;
  var _playerToken = 0;
  var _searchQuery = '';
  var _settingsOpenGames = false;
  var _hadGameSession = false;
  var _textEntryOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _library = widget.library;
    _settings = widget.settings;
    _games.addListener(_onGameStateChanged);
    _gamepadSubscription = PlatformServices.instance.gamepad.presses.listen(
      _handleGamepad,
    );
    _gamepadConnectionSubscription = PlatformServices
        .instance
        .gamepad
        .connections
        .listen(_handleGamepadConnection);
    unawaited(_syncInitialGamepadConnection());
    unawaited(_gachaPacks.load());
    unawaited(PlatformServices.instance.cursor.setPixelStyleEnabled(true));
    unawaited(_loadControllers());
  }

  Future<void> _loadControllers() async {
    await _settings.load();
    if (!mounted) {
      return;
    }
    unawaited(_library.load());
    await _games.load();
    if (!mounted) {
      return;
    }
    if (_section == AppSection.home &&
        !_hasDetail &&
        _playerItem == null &&
        _games.preferences.openGames &&
        _settings.isSectionVisible(AppSection.games)) {
      _goToSection(AppSection.games);
    }
  }

  Future<void> _syncInitialGamepadConnection() async {
    final connected = await PlatformServices.instance.gamepad.isConnected();
    if (mounted) {
      _handleGamepadConnection(connected);
    }
  }

  void _handleGamepadConnection(bool connected) {
    final allowImmediateShow =
        _playerItem == null && !_games.playing && !_settings.showBreakOverlay;
    _gamepadHints.setConnected(
      connected,
      showWhenConnected: allowImmediateShow,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_gamepadSubscription.cancel());
    unawaited(_gamepadConnectionSubscription.cancel());
    unawaited(_playerGamepad.close());
    _gamepadHints.dispose();
    _restorePointerHighlights();
    _detailFocus.dispose();
    _navigationFocus.dispose();
    for (final node in _sectionFocus.values) {
      node.dispose();
    }
    _gachaPacks.dispose();
    _games.removeListener(_onGameStateChanged);
    _games.dispose();
    unawaited(PlatformServices.instance.cursor.setPixelStyleEnabled(false));
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_settings.refreshScreenTimeState());
      unawaited(_games.syncActiveSession());
    }
  }

  AppSection get _selectedSection =>
      _settings.isSectionVisible(_section) ? _section : AppSection.home;

  bool get _hasDetail => _detailIdentity != null || _detailSeriesKey != null;

  void _handleGamepad(GamepadButton button) {
    if (!mounted) {
      return;
    }
    if (_games.playing) {
      if (button == GamepadButton.a) {
        unawaited(_games.activateGame());
      }
      return;
    }
    final focusManager = FocusManager.instance;
    _previousHighlightStrategy ??= focusManager.highlightStrategy;
    focusManager.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;

    if (_settings.showBreakOverlay) {
      _gamepadHints.hide();
      if (button == GamepadButton.a || button == GamepadButton.b) {
        _settings.dismissBreakOverlay();
      }
      return;
    }

    final navigator = Navigator.of(context);
    final focus = focusManager.primaryFocus;
    final focusedContext = focus?.context;
    final popupOpen =
        focusedContext != null &&
        focusedContext.mounted &&
        ModalRoute.of(focusedContext) is PopupRoute<dynamic>;
    if (navigator.canPop() && (_playerItem == null || popupOpen)) {
      if (button == GamepadButton.b) {
        if (!_invokeFocused(focusedContext, const GamepadBackIntent())) {
          unawaited(navigator.maybePop());
        }
      } else {
        _navigateFocusedWidget(button, focus);
      }
      return;
    }

    if (_playerItem != null) {
      _gamepadHints.show(temporary: true);
      if (button == GamepadButton.b && navigator.canPop()) {
        unawaited(navigator.maybePop());
      } else if (button == GamepadButton.b) {
        _closePlayer();
      } else {
        _playerGamepad.add(button);
      }
      return;
    }

    _gamepadHints.show();

    switch (button) {
      case GamepadButton.leftBumper:
      case GamepadButton.rightBumper:
        final next = AppSectionPresentation.step(
          _settings.visibleSections,
          _selectedSection,
          button == GamepadButton.leftBumper ? -1 : 1,
        );
        unawaited(_requestSection(next));
      case GamepadButton.b:
        if (!_invokeFocused(focusedContext, const GamepadBackIntent())) {
          _handleBack();
        }
      case GamepadButton.menu:
        unawaited(_openAppMenu());
      case GamepadButton.up:
      case GamepadButton.down:
      case GamepadButton.left:
      case GamepadButton.right:
      case GamepadButton.a:
      case GamepadButton.x:
      case GamepadButton.y:
        if (focus == null || focus is FocusScopeNode) {
          final scope = _hasDetail
              ? _detailFocus
              : _sectionFocus[_selectedSection]!;
          final target =
              _firstFocusableIn(scope) ?? _firstFocusableIn(_navigationFocus);
          if (target != null) {
            target.requestFocus();
          } else {
            _focusContent();
          }
        } else {
          _navigateFocusedWidget(button, focus);
        }
    }
  }

  void _navigateFocusedWidget(GamepadButton button, FocusNode? focus) {
    final focusedContext = focus?.context;
    if (focus == null || focusedContext == null || !focusedContext.mounted) {
      return;
    }
    final direction = switch (button) {
      GamepadButton.up => TraversalDirection.up,
      GamepadButton.down => TraversalDirection.down,
      GamepadButton.left => TraversalDirection.left,
      GamepadButton.right => TraversalDirection.right,
      _ => null,
    };
    if (direction != null) {
      if (focus is FocusScopeNode) {
        focus.traversalDescendants.firstOrNull?.requestFocus();
      } else {
        focus.focusInDirection(direction);
      }
    } else if (button == GamepadButton.x) {
      Actions.maybeInvoke(focusedContext, const GamepadDetailsIntent());
    } else if (button == GamepadButton.y) {
      Actions.maybeInvoke(focusedContext, const GamepadSubmitIntent());
    } else if (button == GamepadButton.leftBumper ||
        button == GamepadButton.rightBumper) {
      Actions.maybeInvoke(
        focusedContext,
        GamepadCaretIntent(button == GamepadButton.leftBumper ? -1 : 1),
      );
    } else if (button == GamepadButton.a) {
      if (focus is FocusScopeNode) {
        focus.traversalDescendants.firstOrNull?.requestFocus();
        return;
      }
      final editor = gamepadEditorOf(focus);
      if (editor != null) {
        unawaited(_editText(editor));
      } else if (!_invokeFocused(
        focusedContext,
        const GamepadPrimaryIntent(),
      )) {
        Actions.maybeInvoke(focusedContext, const ActivateIntent());
      }
    }
  }

  bool _invokeFocused<T extends Intent>(BuildContext? context, T intent) {
    if (context == null ||
        !context.mounted ||
        Actions.maybeFind<T>(context, intent: intent) == null) {
      return false;
    }
    Actions.maybeInvoke(context, intent);
    return true;
  }

  Future<void> _editText(EditableTextState editor) async {
    if (_textEntryOpen) {
      return;
    }
    _textEntryOpen = true;
    try {
      await editWithGamepad(context, editor);
    } finally {
      _textEntryOpen = false;
    }
  }

  Future<void> _openAppMenu() async {
    final window = PlatformServices.instance.windowControls;
    final action = await showDialog<_AppMenuAction>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('MovieHub 菜单'),
        children: [
          for (final (action, label) in [
            (_AppMenuAction.home, '返回首页'),
            (_AppMenuAction.settings, '打开设置'),
            if (window.isSupported) ...[
              (_AppMenuAction.maximize, '切换窗口最大化'),
              (_AppMenuAction.close, '退出 MovieHub'),
            ],
          ])
            ListTile(
              autofocus: action == _AppMenuAction.home,
              onTap: () => Navigator.pop(context, action),
              title: Text(label),
            ),
        ],
      ),
    );
    if (!mounted) {
      return;
    }
    switch (action) {
      case _AppMenuAction.home:
        _goToSection(AppSection.home);
      case _AppMenuAction.settings:
        await _requestSection(AppSection.settings);
      case _AppMenuAction.maximize:
        await window.toggleMaximize();
      case _AppMenuAction.close:
        await window.close();
      case null:
        break;
    }
  }

  void _restorePointerHighlights() {
    if (_previousHighlightStrategy case final FocusHighlightStrategy previous) {
      FocusManager.instance.highlightStrategy = previous;
      _previousHighlightStrategy = null;
    }
  }

  FocusNode? _firstFocusableIn(FocusScopeNode scope) {
    final current = scope.focusedChild;
    if (current != null &&
        current is! FocusScopeNode &&
        current.canRequestFocus) {
      return current;
    }
    if (current is FocusScopeNode) {
      final nested = _firstFocusableIn(current);
      if (nested != null) {
        return nested;
      }
    }
    for (final node in scope.traversalDescendants) {
      if (node is! FocusScopeNode && node.canRequestFocus) {
        return node;
      }
    }
    return null;
  }

  void _focusContent({FocusNode? preferred}) {
    if (_previousHighlightStrategy == null) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      if (preferred?.context?.mounted == true && preferred!.canRequestFocus) {
        preferred.requestFocus();
        return;
      }
      final scope = _hasDetail
          ? _detailFocus
          : _sectionFocus[_selectedSection]!;
      final target =
          _firstFocusableIn(scope) ?? _firstFocusableIn(_navigationFocus);
      target?.requestFocus();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _handleBack() {
    if (_playerItem != null) {
      _closePlayer();
    } else if (_hasDetail) {
      _closeDetail();
    } else if (_selectedSection != AppSection.home) {
      _goToSection(AppSection.home);
    }
  }

  void _goToSection(AppSection section, {bool gameSettings = false}) {
    if (_section == AppSection.settings && section != AppSection.settings) {
      _settings.lockSettings();
    }
    final sections = _settings.visibleSections;
    final currentIndex = sections.indexOf(_selectedSection);
    final nextIndex = sections.indexOf(section);
    final direction =
        currentIndex >= 0 && nextIndex >= 0 && nextIndex != currentIndex
        ? (nextIndex > currentIndex ? 1 : -1)
        : _sectionDirection;
    setState(() {
      _sectionDirection = direction;
      _section = section;
      _detailIdentity = null;
      _detailSeriesKey = null;
      _searchQuery = '';
      _settingsOpenGames = gameSettings;
    });
    _focusBeforeDetail = null;
    _focusContent();
  }

  Future<void> _requestSection(
    AppSection section, {
    bool gameSettings = false,
  }) async {
    if (!_settings.isSectionVisible(section)) {
      return;
    }
    if (section != AppSection.settings) {
      _goToSection(section);
      return;
    }
    if (_settings.settingsUnlocked) {
      _goToSection(section, gameSettings: gameSettings);
      return;
    }

    final granted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _settings.hasManagementPassword
          ? _UnlockSettingsDialog(settings: _settings)
          : _CreateSettingsPasswordDialog(settings: _settings),
    );
    if (granted != true || !mounted) {
      return;
    }
    _goToSection(AppSection.settings, gameSettings: gameSettings);
  }

  void _openGameSettings() {
    unawaited(_requestSection(AppSection.settings, gameSettings: true));
  }

  void _onGameStateChanged() {
    final playing = _games.playing;
    if (playing) {
      _gamepadHints.hide();
    }
    if (_hadGameSession && !playing) {
      if (_gamepadHints.connected && !_settings.showBreakOverlay) {
        _gamepadHints.show();
      }
      _focusContent(preferred: _focusBeforeGame);
      _focusBeforeGame = null;
    }
    _hadGameSession = playing;
  }

  void _playGame(LocalGame game, {FocusNode? preferred}) {
    if (_playerItem != null) {
      return;
    }
    _focusBeforeGame = preferred ?? FocusManager.instance.primaryFocus;
    final tokens = AppTokens.of(context);
    unawaited(
      _games.launch(
        game,
        colors: GameCountdownColors(
          tokens.surface.toARGB32() & 0xFFFFFF,
          tokens.textPrimary.toARGB32() & 0xFFFFFF,
        ),
      ),
    );
  }

  Future<void> _openGameDetails(LocalGame game) async {
    final focus = FocusManager.instance.primaryFocus;
    final action = await showDialog<GameDetailsAction>(
      context: context,
      builder: (context) => GameDetailsDialog(game: game),
    );
    if (!mounted) {
      return;
    }
    switch (action) {
      case GameDetailsAction.play:
        _playGame(game, preferred: focus);
      case GameDetailsAction.favorite:
        _games.toggleFavorite(game);
        _focusContent(preferred: focus);
      case null:
        _focusContent(preferred: focus);
    }
  }

  void _openSearchResult(LibrarySearchResult result) {
    switch (result) {
      case MediaSearchResult(:final group):
        _openEntry(group);
      case GameSearchResult(:final game):
        unawaited(_openGameDetails(game));
    }
  }

  void _openEntry(MediaGroup group) {
    _focusBeforeDetail = FocusManager.instance.primaryFocus;
    setState(() {
      if (group.isSeries) {
        _detailSeriesKey = group.key;
        _detailIdentity = null;
      } else {
        _detailIdentity = group.episodes.first.identity;
        _detailSeriesKey = null;
      }
    });
    _focusContent();
  }

  /// Opens detail for a single item; episodes route to their series view.
  void _openItem(MediaItem item) {
    _focusBeforeDetail = FocusManager.instance.primaryFocus;
    final seriesTitle = item.seriesTitle;
    setState(() {
      if (item.isEpisode && seriesTitle != null && seriesTitle.isNotEmpty) {
        _detailSeriesKey = MediaGroup.keyOf(item);
        _detailIdentity = null;
      } else {
        _detailIdentity = item.identity;
        _detailSeriesKey = null;
      }
    });
    _focusContent();
  }

  void _closeDetail() {
    setState(() {
      _detailIdentity = null;
      _detailSeriesKey = null;
    });
    _focusContent(preferred: _focusBeforeDetail);
    _focusBeforeDetail = null;
  }

  void _playEntry(MediaGroup group) {
    unawaited(_openPlayer(group.playTarget));
  }

  Future<void> _openPlayer(MediaItem item) async {
    if (_games.playing) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('请先退出正在运行的游戏。')));
      return;
    }
    final allowed = await _settings.startViewingSession();
    if (!mounted) {
      return;
    }
    if (!allowed) {
      final message = _settings.error;
      if (!_settings.showBreakOverlay && message != null) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(message)));
      }
      return;
    }

    // Auto-resume without asking: partially watched items pick up where they
    // left off; finished or barely-started ones play from the beginning.
    final canResume =
        item.playbackPositionMs > 5000 &&
        item.playbackProgress > 0.01 &&
        item.playbackProgress < 0.95;
    final startAt = canResume
        ? Duration(milliseconds: item.playbackPositionMs)
        : null;

    _focusBeforePlayer = FocusManager.instance.primaryFocus;
    _gamepadHints.hide();
    setState(() {
      _playerItem = item;
      _playerStartAt = startAt;
      _playerToken++;
    });
    unawaited(PlatformServices.instance.cursor.setPixelStyleEnabled(false));
  }

  void _closePlayer() {
    setState(() {
      _playerItem = null;
      _playerStartAt = null;
      _playerToken++;
    });
    if (_gamepadHints.connected && !_settings.showBreakOverlay) {
      _gamepadHints.show();
    }
    _focusContent(preferred: _focusBeforePlayer);
    _focusBeforePlayer = null;
    unawaited(PlatformServices.instance.cursor.setPixelStyleEnabled(true));
  }

  Future<void> _openManualMatch({
    required String initialQuery,
    required List<MediaIdentity> identities,
  }) async {
    final result = await showDialog<ManualMatchResult>(
      context: context,
      builder: (context) => ManualMatchDialog(
        initialQuery: initialQuery,
        onSearch: _library.searchTmdbCandidates,
        onFetchSeasons: _library.fetchTmdbSeasons,
        onFetchEpisodes: _library.fetchTmdbEpisodes,
        allowEpisodeSelection: identities.length == 1,
      ),
    );
    if (result == null || !mounted) {
      return;
    }
    await _library.applyManualMatch(
      identities,
      result.match,
      seasonNumber: result.seasonNumber,
      episodeNumber: result.episodeNumber,
    );
  }

  Future<void> _openEpisodeEditDialog(MediaItem item) async {
    final seasonController = TextEditingController(
      text: (item.seasonNumber ?? 1).toString(),
    );
    final episodeController = TextEditingController(
      text: (item.episodeNumber ?? 1).toString(),
    );
    try {
      final saved = await showDialog<bool>(
        context: context,
        builder: (context) {
          return AlertDialog(
            title: const Text('编辑季集'),
            content: SizedBox(
              width: 320,
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: seasonController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: '季',
                        prefixIcon: Icon(Icons.layers_outlined),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: TextField(
                      controller: episodeController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: '集',
                        prefixIcon: Icon(Icons.playlist_play),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('保存'),
              ),
            ],
          );
        },
      );
      if (saved != true || !mounted) {
        return;
      }
      final season = int.tryParse(seasonController.text.trim());
      final episode = int.tryParse(episodeController.text.trim());
      if (season == null || episode == null || season <= 0 || episode <= 0) {
        return;
      }
      await _library.updateEpisodeInfo(
        item,
        seasonNumber: season,
        episodeNumber: episode,
      );
    } finally {
      seasonController.dispose();
      episodeController.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final windowControlsSupported =
        PlatformServices.instance.windowControls.isSupported;
    return Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.goBack): _ShellBackIntent(),
        SingleActivator(LogicalKeyboardKey.browserBack): _ShellBackIntent(),
      },
      child: Actions(
        actions: {
          _ShellBackIntent: CallbackAction<_ShellBackIntent>(
            onInvoke: (_) {
              _handleBack();
              return null;
            },
          ),
        },
        child: LibraryScope(
          controller: _library,
          child: SettingsScope(
            controller: _settings,
            child: Scaffold(
              body: ListenableBuilder(
                listenable: Listenable.merge([_library, _settings, _games]),
                builder: (context, _) {
                  final wallpaperPath = _settings.backgroundImagePath;
                  final hasReadableWallpaper =
                      wallpaperPath.isNotEmpty &&
                      File(wallpaperPath).existsSync();
                  return Listener(
                    onPointerDown: (_) {
                      _gamepadHints.hide();
                      _restorePointerHighlights();
                    },
                    onPointerHover: (event) {
                      if (event.delta != Offset.zero) {
                        _gamepadHints.hide();
                      }
                    },
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        const _DefaultBackgroundLayer(),
                        if (hasReadableWallpaper)
                          _WallpaperLayer(path: wallpaperPath),
                        Padding(
                          padding:
                              _selectedSection == AppSection.home ||
                                  _detailIdentity != null ||
                                  _detailSeriesKey != null
                              ? EdgeInsets.zero
                              : const EdgeInsets.only(top: 88),
                          child: ExcludeFocus(
                            excluding: _playerItem != null,
                            child: _buildContent(),
                          ),
                        ),
                        Positioned(
                          top: AppSpacing.md,
                          left: AppSpacing.xl,
                          // Keeps clear of the window buttons where they exist.
                          right: windowControlsSupported ? 168 : AppSpacing.xl,
                          child: FocusScope(
                            node: _navigationFocus,
                            descendantsAreFocusable: _playerItem == null,
                            child: LegoNavBar(
                              selected: _selectedSection,
                              sections: _settings.visibleSections,
                              onSelected: (section) {
                                unawaited(_requestSection(section));
                              },
                              searchResults: _searchQuery.isEmpty
                                  ? const []
                                  : searchLibrary(
                                      _searchQuery,
                                      groups: _library.groups,
                                      games: _games.games,
                                    ),
                              onSearch: (query) {
                                setState(() => _searchQuery = query);
                              },
                              onOpenResult: _openSearchResult,
                            ),
                          ),
                        ),
                        if (windowControlsSupported)
                          const Positioned(
                            top: AppSpacing.md,
                            right: AppSpacing.lg,
                            height: 64,
                            child: Center(child: WindowControlButtons()),
                          ),
                        if (_playerItem == null &&
                            !_games.playing &&
                            !_settings.showBreakOverlay)
                          Positioned(
                            left: AppSpacing.xl,
                            right: AppSpacing.xl,
                            bottom: AppSpacing.lg,
                            child: Align(
                              alignment: Alignment.bottomRight,
                              child: ListenableBuilder(
                                listenable: FocusManager.instance,
                                builder: (context, _) {
                                  final focus = FocusManager
                                      .instance
                                      .primaryFocus
                                      ?.context;
                                  final isGameCard =
                                      focus
                                          ?.findAncestorWidgetOfExactType<
                                            GameCard
                                          >() !=
                                      null;
                                  final isMediaCard =
                                      focus != null &&
                                      Actions.maybeFind<GamepadPrimaryIntent>(
                                            focus,
                                          ) !=
                                          null &&
                                      Actions.maybeFind<GamepadDetailsIntent>(
                                            focus,
                                          ) !=
                                          null;
                                  return GamepadHints(
                                    activity: _gamepadHints,
                                    message: isGameCard
                                        ? 'A 开始游戏 · X 详情 · LB/RB 切换栏目'
                                        : isMediaCard
                                        ? 'A 播放 · X 详情 · LB/RB 切换栏目'
                                        : 'A 确认 · B 返回 · LB/RB 切换栏目',
                                  );
                                },
                              ),
                            ),
                          ),
                        Positioned.fill(
                          child: IgnorePointer(
                            ignoring: _playerItem == null,
                            child: AnimatedSwitcher(
                              duration: AppDurations.fade,
                              reverseDuration: AppDurations.hover,
                              switchInCurve: Curves.easeOutCubic,
                              switchOutCurve: Curves.easeInCubic,
                              child: switch (_playerItem) {
                                final MediaItem item => _PlayerOverlay(
                                  key: ValueKey(
                                    'player:$_playerToken:${item.sourceId}:${item.path}',
                                  ),
                                  child: PlayerPage(
                                    item: item,
                                    startAt: _playerStartAt,
                                    previousEpisodeOf:
                                        _library.previousEpisodeOf,
                                    nextEpisodeOf: _library.nextEpisodeOf,
                                    episodesOf: _library.episodesOf,
                                    playbackUriOf: _library.playbackUriOf,
                                    subtitlePreference:
                                        _settings.subtitlePreference,
                                    audioPreference: _settings.audioPreference,
                                    settings: _settings,
                                    gamepad: _playerGamepad.stream,
                                    gamepadHints: _gamepadHints,
                                    onClose: _closePlayer,
                                    onProgressChanged:
                                        _library.savePlaybackProgress,
                                    onPlaybackStarted: (item) => unawaited(
                                      _library.recordPlaybackStarted(item),
                                    ),
                                  ),
                                ),
                                null => const SizedBox.shrink(
                                  key: ValueKey('player:idle'),
                                ),
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContent() {
    if (_library.loading) {
      return const Center(child: CircularProgressIndicator());
    }

    final busy = _library.scanning || _library.metadataBatchRunning;
    final detail = _buildDetail();

    return Column(
      children: [
        if (busy)
          LinearProgressIndicator(
            minHeight: 2,
            value:
                _library.metadataBatchRunning && _library.metadataBatchTotal > 0
                ? _library.metadataBatchDone / _library.metadataBatchTotal
                : null,
          ),
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              Offstage(
                offstage: detail != null,
                child: ExcludeFocus(
                  excluding: detail != null,
                  child: _buildSections(),
                ),
              ),
              FocusScope(
                node: _detailFocus,
                canRequestFocus: detail != null,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 320),
                  reverseDuration: const Duration(milliseconds: 180),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  layoutBuilder: (current, previous) => Stack(
                    fit: StackFit.expand,
                    children: [
                      for (final child in previous)
                        ExcludeFocus(child: IgnorePointer(child: child)),
                      ?current,
                    ],
                  ),
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, 0.03),
                        end: Offset.zero,
                      ).animate(animation),
                      child: ScaleTransition(
                        scale: Tween<double>(
                          begin: 0.975,
                          end: 1,
                        ).animate(animation),
                        child: child,
                      ),
                    ),
                  ),
                  child: detail,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget? _buildDetail() {
    final seriesKey = _detailSeriesKey;
    if (seriesKey != null) {
      final group = _findSeriesGroup(seriesKey);
      if (group != null) {
        final loading =
            _library.metadataLoadingIdentity != null &&
            group.identities.contains(_library.metadataLoadingIdentity);
        return KeyedSubtree(
          key: ValueKey('series:$seriesKey'),
          child: SeriesDetailView(
            group: group,
            loadingMetadata: loading,
            onBack: _closeDetail,
            onPlayEpisode: (episode) => unawaited(_openPlayer(episode)),
            onToggleFavorite: (group) =>
                unawaited(_library.toggleGroupFavorite(group)),
            onEditEpisode: (episode) =>
                unawaited(_openEpisodeEditDialog(episode)),
            onMatch: _library.matchGroup,
            onManualMatch: (group) {
              unawaited(
                _openManualMatch(
                  initialQuery: group.representative.seriesTitle ?? group.title,
                  identities: group.identities,
                ),
              );
            },
            onOpenLocation: _library.canOpenItemLocation(group.episodes.first)
                ? _library.openItemLocation
                : null,
          ),
        );
      }
    }

    final detailIdentity = _detailIdentity;
    final detailItem = detailIdentity == null
        ? null
        : _library.itemByIdentity(detailIdentity);
    if (detailItem != null) {
      return KeyedSubtree(
        key: ValueKey('detail:${detailItem.sourceId}:${detailItem.path}'),
        child: MediaDetailView(
          item: detailItem,
          loadingMetadata:
              detailItem.identity == _library.metadataLoadingIdentity,
          onBack: _closeDetail,
          onToggleFavorite: _library.toggleFavorite,
          onMatchTmdb: _library.matchTmdb,
          onManualMatch: (item) {
            unawaited(
              _openManualMatch(
                initialQuery: item.title,
                identities: [item.identity],
              ),
            );
          },
          onPlay: (item) => unawaited(_openPlayer(item)),
          onOpenLocation: _library.canOpenItemLocation(detailItem)
              ? _library.openItemLocation
              : null,
        ),
      );
    }

    return null;
  }

  Widget _buildSections() {
    final pages = _sectionPages();
    return Stack(
      fit: StackFit.expand,
      children: [
        for (final section in _settings.visibleSections)
          _AnimatedSection(
            key: ValueKey(section),
            active: _selectedSection == section,
            direction: _sectionDirection,
            child: FocusScope(
              node: _sectionFocus[section],
              child: pages[section]!,
            ),
          ),
      ],
    );
  }

  /// Resolves the series group for a stored navigation key. Falls back to
  /// the title-based key so an open series page survives its group key
  /// changing mid-session (a TMDB match switches [MediaGroup.keyOf] from
  /// title to tmdb id).
  MediaGroup? _findSeriesGroup(String key) {
    for (final group in _library.groups) {
      if (group.key == key) {
        return group;
      }
    }
    for (final group in _library.groups) {
      if (group.episodes.any(
        (episode) => episode.isEpisode && MediaGroup.titleKeyOf(episode) == key,
      )) {
        return group;
      }
    }
    return null;
  }

  Map<AppSection, Widget> _sectionPages() {
    return {
      AppSection.home: HomePage(
        onOpenItem: _openItem,
        onPlayItem: (item) => unawaited(_openPlayer(item)),
        onGoToSettings: () {
          unawaited(_requestSection(AppSection.settings));
        },
        games: _games.visibleGames,
        scanningGames: _games.scanning,
        hasGameRoot: _games.preferences.directories.isNotEmpty,
        onPlayGame: _playGame,
        onOpenGame: (game) => unawaited(_openGameDetails(game)),
        gameMessage: _games.error ?? _games.notice,
        gameMessageIsError: _games.error != null,
        onCloseGameMessage: _games.error != null
            ? _games.clearError
            : _games.clearNotice,
      ),
      AppSection.games: GamesPage(
        games: _games,
        onManage: _openGameSettings,
        onPlay: _playGame,
        onDetails: (game) => unawaited(_openGameDetails(game)),
      ),
      AppSection.anime: CatalogPage(
        title: '动画乐园',
        groupFilter: isAnimeGroup,
        emptyMessage: '匹配 TMDB 后，动画片会自动住进这里哦。',
        onOpenEntry: _openEntry,
        onPlayEntry: _playEntry,
      ),
      AppSection.movies: CatalogPage(
        title: '电影',
        groupFilter: isMovieGroup,
        emptyMessage: '扫描并匹配 TMDB 后，电影会出现在这里。',
        onOpenEntry: _openEntry,
        onPlayEntry: _playEntry,
      ),
      AppSection.tv: CatalogPage(
        title: '电视剧',
        groupFilter: isTvGroup,
        emptyMessage: '识别到季集信息或匹配为剧集的影片会出现在这里。',
        onOpenEntry: _openEntry,
        onPlayEntry: _playEntry,
      ),
      AppSection.gacha: GachaPage(packs: _gachaPacks),
      AppSection.favorites: CatalogPage(
        title: '我的收藏',
        groupFilter: isFavoriteGroup,
        emptyMessage: '在详情页点击收藏，影片会出现在这里。',
        onOpenEntry: _openEntry,
        onPlayEntry: _playEntry,
      ),
      // NOT const: the scopes are plain InheritedWidgets, so every rebuild
      // flows top-down from the shell's ListenableBuilder. A const child is
      // identical across builds and Flutter would skip its whole subtree —
      // the settings page would freeze until a tab switch forces a rebuild.
      AppSection.settings: SettingsPage(
        key: ValueKey(_settingsOpenGames),
        gachaPacks: _gachaPacks,
        games: _games,
        openGameSettings: _settingsOpenGames,
      ),
    };
  }
}

class _ShellBackIntent extends Intent {
  const _ShellBackIntent();
}

enum _AppMenuAction { home, settings, maximize, close }

class _CreateSettingsPasswordDialog extends StatefulWidget {
  const _CreateSettingsPasswordDialog({required this.settings});

  final SettingsController settings;

  @override
  State<_CreateSettingsPasswordDialog> createState() =>
      _CreateSettingsPasswordDialogState();
}

class _CreateSettingsPasswordDialogState
    extends State<_CreateSettingsPasswordDialog> {
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final password = _passwordController.text.trim();
    if (password.length < 4) {
      setState(() => _error = '密码至少需要 4 位。');
      return;
    }
    if (password != _confirmController.text.trim()) {
      setState(() => _error = '两次输入的密码不一致。');
      return;
    }
    final saved = await widget.settings.saveManagementPassword(
      password: '',
      newPassword: password,
    );
    if (!saved || !mounted) {
      setState(() => _error = widget.settings.error);
      return;
    }
    widget.settings.unlockSettings(password);
    if (mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('创建家长密码'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('首次进入设置前，请创建家长密码。以后每次进入设置都需要验证。'),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _passwordController,
              obscureText: true,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: '家长密码',
                prefixIcon: Icon(Icons.lock_outline),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _confirmController,
              obscureText: true,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: '确认密码',
                prefixIcon: const Icon(Icons.verified_user_outlined),
                errorText: _error,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _submit, child: const Text('创建并进入')),
      ],
    );
  }
}

class _UnlockSettingsDialog extends StatefulWidget {
  const _UnlockSettingsDialog({required this.settings});

  final SettingsController settings;

  @override
  State<_UnlockSettingsDialog> createState() => _UnlockSettingsDialogState();
}

class _UnlockSettingsDialogState extends State<_UnlockSettingsDialog> {
  final _passwordController = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!widget.settings.unlockSettings(_passwordController.text)) {
      setState(() => _error = widget.settings.error);
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('进入设置'),
      content: SizedBox(
        width: 360,
        child: TextField(
          controller: _passwordController,
          obscureText: true,
          autofocus: true,
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            labelText: '家长密码',
            prefixIcon: const Icon(Icons.admin_panel_settings_outlined),
            errorText: _error,
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _submit, child: const Text('验证并进入')),
      ],
    );
  }
}

class _PlayerOverlay extends StatelessWidget {
  const _PlayerOverlay({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(
      child: DecoratedBox(
        decoration: const BoxDecoration(color: Colors.black),
        child: child,
      ),
    );
  }
}

/// Replays a directional fade/slide when its section becomes active, so
/// switching sections feels spatial while keeping each page's state alive.
class _AnimatedSection extends StatefulWidget {
  const _AnimatedSection({
    super.key,
    required this.active,
    required this.direction,
    required this.child,
  });

  final bool active;
  final int direction;
  final Widget child;

  @override
  State<_AnimatedSection> createState() => _AnimatedSectionState();
}

class _AnimatedSectionState extends State<_AnimatedSection>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  var _slideBegin = Offset.zero;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AppDurations.page,
      reverseDuration: AppDurations.hover,
      value: widget.active ? 1 : 0,
    );
  }

  @override
  void didUpdateWidget(_AnimatedSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) {
      _slideBegin = Offset(0.035 * widget.direction, 0);
      _controller.forward(from: 0);
    } else if (!widget.active && oldWidget.active) {
      _slideBegin = Offset(-0.025 * widget.direction, 0);
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final motion = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return FadeTransition(
      opacity: CurvedAnimation(parent: _controller, curve: Curves.easeOut),
      child: SlideTransition(
        position: Tween<Offset>(begin: _slideBegin, end: Offset.zero).animate(
          motion,
        ),
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.985, end: 1).animate(motion),
          child: ExcludeFocus(
            excluding: !widget.active,
            child: ExcludeSemantics(
              excluding: !widget.active,
              child: IgnorePointer(
                ignoring: !widget.active,
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Default full-window artwork for all sections. Individual Home/detail pages
/// draw their own backdrops above it, while the other tabs share this layer.
class _DefaultBackgroundLayer extends StatelessWidget {
  const _DefaultBackgroundLayer();

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(
          AppAssets.defaultBackdrop,
          fit: BoxFit.cover,
          alignment: Alignment.center,
          filterQuality: FilterQuality.medium,
          semanticLabel: '应用默认背景',
        ),
        ColoredBox(
          color: tokens.background.withValues(alpha: isDark ? 0.86 : 0.88),
        ),
      ],
    );
  }
}

/// Full-window wallpaper picked by the user, dimmed and slightly blurred so
/// content stays readable on top.
class _WallpaperLayer extends StatelessWidget {
  const _WallpaperLayer({required this.path});

  final String path;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 2, sigmaY: 2),
          child: Image.file(
            File(path),
            fit: BoxFit.cover,
            gaplessPlayback: true,
            errorBuilder: (context, error, stackTrace) =>
                ColoredBox(color: tokens.background),
          ),
        ),
        ColoredBox(color: tokens.background.withValues(alpha: 0.72)),
      ],
    );
  }
}
