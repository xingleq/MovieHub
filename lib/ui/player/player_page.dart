import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../app/settings_controller.dart';
import '../../core/media/media_item.dart';
import '../../core/system/platform_services.dart';
import '../../theme/app_tokens.dart';
import '../widgets/gamepad_hints.dart';
import 'player_options_dialog.dart';

class PlayerPage extends StatefulWidget {
  const PlayerPage({
    super.key,
    required this.item,
    required this.onProgressChanged,
    this.startAt,
    this.previousEpisodeOf,
    this.nextEpisodeOf,
    this.episodesOf,
    this.onClose,
    this.onPlaybackStarted,
    this.gamepad = const Stream.empty(),
    this.gamepadHints,
    required this.playbackUriOf,
    this.subtitlePreference = 'zh-hans',
    this.audioPreference = 'zh',
    required this.settings,
  });

  final MediaItem item;

  /// Position to start playback from; null plays from the beginning. Passed
  /// to [Media.start] so libmpv opens directly at the offset — seeking right
  /// after [Player.open] races media loading and gets silently dropped.
  final Duration? startAt;

  /// Looks up the following episode of a series item; enables the next
  /// button and auto-play-next on completion.
  final MediaItem? Function(MediaItem item)? previousEpisodeOf;
  final MediaItem? Function(MediaItem item)? nextEpisodeOf;
  final List<MediaItem> Function(MediaItem item)? episodesOf;

  final VoidCallback? onClose;
  final ValueChanged<MediaItem>? onPlaybackStarted;
  final Stream<GamepadButton> gamepad;
  final GamepadHintActivity? gamepadHints;

  /// What the player actually opens for an item — resolved by the item's
  /// media source (local items play by file path; remote sources return
  /// streamable URLs).
  final String Function(MediaItem item) playbackUriOf;

  /// Default subtitle preference: 'zh-hans' | 'zh-hant' | 'en' | 'off'.
  final String subtitlePreference;

  /// Default audio preference: 'zh' | 'ja' | 'en'.
  final String audioPreference;

  final SettingsController settings;

  final Future<void> Function(
    MediaItem item,
    Duration position,
    Duration duration,
  )
  onProgressChanged;

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> {
  late final Player _player;
  late final VideoController _controller;
  final _videoKey = GlobalKey<VideoState>();
  late final StreamSubscription<Duration> _positionSubscription;
  late final StreamSubscription<Duration> _durationSubscription;
  late final StreamSubscription<Tracks> _tracksSubscription;
  late final StreamSubscription<bool> _playingSubscription;
  late final StreamSubscription<bool> _completedSubscription;
  late final StreamSubscription<String> _sessionSubscription;
  late final StreamSubscription<GamepadButton> _gamepadSubscription;
  late final Timer _progressSaveTimer;

  late MediaItem _currentItem;
  var _lastPosition = Duration.zero;
  var _lastDuration = Duration.zero;
  String? _autoTracksAppliedFor;
  MediaIdentity? _lastStartedIdentity;
  var _switchingEpisode = false;
  var _optionsOpen = false;

  /// Progress is also checkpointed while playing (a crash or force-close
  /// otherwise loses the whole session); each save writes a single row.
  static const _progressSaveInterval = Duration(seconds: 30);

  @override
  void initState() {
    super.initState();
    _currentItem = widget.item;
    _player = Player();
    _controller = VideoController(
      _player,
      configuration: VideoControllerConfiguration(
        enableHardwareAcceleration:
            PlatformServices.instance.videoOutput.enableHardwareAcceleration,
      ),
    );
    _positionSubscription = _player.stream.position.listen((position) {
      _lastPosition = position;
    });
    _durationSubscription = _player.stream.duration.listen((duration) {
      _lastDuration = duration;
    });
    _tracksSubscription = _player.stream.tracks.listen(_applyPreferredTracks);
    _playingSubscription = _player.stream.playing.listen((playing) {
      unawaited(_handlePlaybackStateChanged(playing));
    });
    _completedSubscription = _player.stream.completed.listen((completed) {
      if (completed) {
        unawaited(_autoPlayNext());
      }
    });
    // Pause when the workstation locks; resuming stays a manual action.
    _sessionSubscription = PlatformServices.instance.sessionEvents.stream
        .listen((event) {
          if (event == 'lock' && _player.state.playing) {
            unawaited(_player.pause());
          }
        });
    _gamepadSubscription = widget.gamepad.listen(_handleGamepad);
    widget.settings.addListener(_pauseForBreakIfNeeded);
    _progressSaveTimer = Timer.periodic(_progressSaveInterval, (_) {
      if (_player.state.playing && _lastDuration.inMilliseconds > 0) {
        unawaited(
          widget.onProgressChanged(_currentItem, _lastPosition, _lastDuration),
        );
      }
    });
    unawaited(_player.open(Media(_uriOf(_currentItem), start: widget.startAt)));
  }

  String _uriOf(MediaItem item) {
    return widget.playbackUriOf(item);
  }

  @override
  void dispose() {
    _progressSaveTimer.cancel();
    unawaited(widget.settings.setPlaybackActive(false));
    unawaited(_positionSubscription.cancel());
    unawaited(_durationSubscription.cancel());
    unawaited(_tracksSubscription.cancel());
    unawaited(_playingSubscription.cancel());
    unawaited(_completedSubscription.cancel());
    unawaited(_sessionSubscription.cancel());
    unawaited(_gamepadSubscription.cancel());
    widget.settings.removeListener(_pauseForBreakIfNeeded);
    unawaited(
      widget.onProgressChanged(_currentItem, _lastPosition, _lastDuration),
    );
    _player.dispose();
    super.dispose();
  }

  void _handleGamepad(GamepadButton button) {
    if (_optionsOpen) {
      return;
    }
    switch (button) {
      case GamepadButton.a:
        unawaited(_player.playOrPause());
      case GamepadButton.left:
        _seekBy(-10);
      case GamepadButton.right:
        _seekBy(10);
      case GamepadButton.up:
        _changeVolume(5);
      case GamepadButton.down:
        _changeVolume(-5);
      case GamepadButton.leftBumper:
        unawaited(_playPreviousManually());
      case GamepadButton.rightBumper:
        unawaited(_playNextManually());
      case GamepadButton.x:
        unawaited(_toggleFullscreen());
      case GamepadButton.y:
        unawaited(_withOptions(_pickEpisode));
      case GamepadButton.menu:
        unawaited(_withOptions(_openPlaybackOptions));
      default:
        break;
    }
  }

  Future<void> _withOptions(Future<void> Function() open) async {
    _optionsOpen = true;
    try {
      await open();
    } finally {
      _optionsOpen = false;
    }
  }

  void _changeVolume(int offset) {
    final volume = (_player.state.volume + offset).clamp(0, 100).toDouble();
    unawaited(_player.setVolume(volume));
  }

  Future<void> _toggleFullscreen() async {
    await _videoKey.currentState?.toggleFullscreen();
  }

  List<MediaItem> get _episodes =>
      widget.episodesOf?.call(_currentItem) ?? const [];

  Future<void> _pickEpisode() async {
    final episodes = _episodes;
    if (episodes.isEmpty) {
      return;
    }
    final choice = await showPlayerOptions<MediaItem>(
      context,
      title: '选择剧集',
      selected: episodes
          .where((item) => item.identity == _currentItem.identity)
          .firstOrNull,
      options: [
        for (final item in episodes)
          PlayerOption(
            item,
            [
              if (item.episodeLabel case final String label) label,
              item.title,
            ].join(' · '),
          ),
      ],
    );
    if (mounted && choice != null && choice.identity != _currentItem.identity) {
      await _playEpisodeManually(choice);
    }
  }

  Future<void> _openPlaybackOptions() async {
    final action = await showPlayerOptions<_PlaybackOption>(
      context,
      title: '播放菜单',
      options: [
        PlayerOption(
          _PlaybackOption.playPause,
          _player.state.playing ? '暂停' : '继续播放',
        ),
        if (_episodes.isNotEmpty)
          const PlayerOption(_PlaybackOption.episodes, '选集'),
        if (_previousEpisode != null)
          const PlayerOption(_PlaybackOption.previous, '上一集'),
        if (_nextEpisode != null)
          const PlayerOption(_PlaybackOption.next, '下一集'),
        const PlayerOption(_PlaybackOption.volume, '音量'),
        const PlayerOption(_PlaybackOption.speed, '倍速'),
        const PlayerOption(_PlaybackOption.subtitle, '字幕'),
        const PlayerOption(_PlaybackOption.audio, '音轨'),
        const PlayerOption(_PlaybackOption.fullscreen, '切换全屏'),
        if (PlatformServices.instance.paths.supportsScreenshots)
          const PlayerOption(_PlaybackOption.screenshot, '保存截图'),
        const PlayerOption(_PlaybackOption.close, '关闭视频'),
      ],
    );
    if (!mounted || action == null) {
      return;
    }
    switch (action) {
      case _PlaybackOption.playPause:
        await _player.playOrPause();
      case _PlaybackOption.episodes:
        await _pickEpisode();
      case _PlaybackOption.previous:
        await _playPreviousManually();
      case _PlaybackOption.next:
        await _playNextManually();
      case _PlaybackOption.volume:
        final current = _player.state.volume.round();
        final values = {0, 25, 50, 75, 100, current}.toList()..sort();
        final volume = await showPlayerOptions<int>(
          context,
          title: '音量',
          options: [for (final value in values) PlayerOption(value, '$value%')],
          selected: current,
        );
        if (mounted && volume != null) {
          await _player.setVolume(volume.toDouble());
        }
      case _PlaybackOption.speed:
        final rate = await showPlayerOptions<double>(
          context,
          title: '倍速',
          options: [
            for (final value in _RateButton.rates)
              PlayerOption(value, value == 1 ? '正常速度' : '${value}x'),
          ],
          selected: _player.state.rate,
        );
        if (mounted && rate != null) {
          await _player.setRate(rate);
        }
      case _PlaybackOption.subtitle:
        final tracks = _subtitleTracks();
        final subtitle = await showPlayerOptions<SubtitleTrack>(
          context,
          title: '字幕',
          options: [
            for (final (track, title) in tracks) PlayerOption(track, title),
          ],
          selected: tracks
              .where((entry) => entry.$1.id == _player.state.track.subtitle.id)
              .firstOrNull
              ?.$1,
        );
        if (mounted && subtitle != null) {
          await _player.setSubtitleTrack(subtitle);
        }
      case _PlaybackOption.audio:
        final tracks = _audioTracks();
        final audio = await showPlayerOptions<AudioTrack>(
          context,
          title: '音轨',
          options: [
            for (final (track, title) in tracks) PlayerOption(track, title),
          ],
          selected: tracks
              .where((entry) => entry.$1.id == _player.state.track.audio.id)
              .firstOrNull
              ?.$1,
        );
        if (mounted && audio != null) {
          await _player.setAudioTrack(audio);
        }
      case _PlaybackOption.fullscreen:
        await _toggleFullscreen();
      case _PlaybackOption.screenshot:
        await _takeScreenshot();
      case _PlaybackOption.close:
        final video = _videoKey.currentState;
        if (video != null && video.isFullscreen()) {
          await video.exitFullscreen();
        }
        if (mounted) {
          _closePlayer();
        }
    }
  }

  void _seekBy(int seconds) {
    if (_lastDuration <= Duration.zero || _switchingEpisode) {
      return;
    }
    final position = (_lastPosition + Duration(seconds: seconds)).inMilliseconds
        .clamp(0, _lastDuration.inMilliseconds);
    unawaited(_player.seek(Duration(milliseconds: position)));
  }

  void _pauseForBreakIfNeeded() {
    if (widget.settings.breakActive && _player.state.playing) {
      unawaited(_player.pause());
    }
  }

  Future<void> _handlePlaybackStateChanged(bool playing) async {
    final allowed = await widget.settings.setPlaybackActive(playing);
    if (mounted &&
        playing &&
        allowed &&
        _player.state.playing &&
        _lastStartedIdentity != _currentItem.identity) {
      _lastStartedIdentity = _currentItem.identity;
      widget.onPlaybackStarted?.call(_currentItem);
    }
    if (!playing || allowed || !_player.state.playing) {
      return;
    }
    await _player.pause();
    if (!mounted || widget.settings.showBreakOverlay) {
      return;
    }
    final message = widget.settings.error;
    if (message != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
  }

  /// Named preference tiers; the user's configured preference is moved to
  /// the front, the rest keep the todo §12/§13 default order.
  static const _subtitleTiers = <String, (Set<String>, List<String>)>{
    'zh-hans': ({'zh-hans', 'chs'}, ['简体', '简中', 'simplified']),
    'zh-hant': ({'zh-hant', 'cht'}, ['繁体', '繁中', 'traditional']),
    'zh': ({'zh', 'chi', 'zho'}, ['中文', 'chinese', '中字']),
    'en': ({'en', 'eng'}, ['english', '英文', '英语']),
  };

  static const _audioTiers = <String, (Set<String>, List<String>)>{
    'zh': (
      {'zh', 'chi', 'zho', 'zh-hans', 'zh-hant', 'chs', 'cht'},
      ['中文', '国语', '普通话', 'mandarin', 'chinese'],
    ),
    'ja': ({'ja', 'jpn', 'jp'}, ['日语', 'japanese', '日本語']),
    'en': ({'en', 'eng'}, ['english', '英语']),
  };

  static List<(Set<String>, List<String>)> _orderedTiers(
    Map<String, (Set<String>, List<String>)> tiers,
    String preference,
  ) {
    return [
      if (tiers.containsKey(preference)) tiers[preference]!,
      for (final entry in tiers.entries)
        if (entry.key != preference) entry.value,
    ];
  }

  /// Auto-selects the default subtitle and audio tracks per the configured
  /// preferences (todo §12/§13) once per opened media.
  void _applyPreferredTracks(Tracks tracks) {
    if (_autoTracksAppliedFor == _currentItem.path) {
      return;
    }

    final subtitles = tracks.subtitle
        .where((track) => track.id != 'auto' && track.id != 'no')
        .toList();
    final audios = tracks.audio
        .where((track) => track.id != 'auto' && track.id != 'no')
        .toList();
    if (subtitles.isEmpty && audios.isEmpty) {
      return;
    }
    _autoTracksAppliedFor = _currentItem.path;

    if (widget.subtitlePreference == 'off') {
      unawaited(_player.setSubtitleTrack(SubtitleTrack.no()));
    } else {
      final subtitle = _pickByPreference(
        subtitles,
        (track) => (track.language, track.title),
        _orderedTiers(_subtitleTiers, widget.subtitlePreference),
      );
      if (subtitle != null) {
        unawaited(_player.setSubtitleTrack(subtitle));
      }
    }

    final audio = _pickByPreference(
      audios,
      (track) => (track.language, track.title),
      _orderedTiers(_audioTiers, widget.audioPreference),
    );
    if (audio != null) {
      unawaited(_player.setAudioTrack(audio));
    }
  }

  /// Returns the first track matching the ordered preference tiers (language
  /// code exact/prefix match, or title keyword). Falls back to the first
  /// track — todo §12/§13 "其它/第一条".
  static T? _pickByPreference<T>(
    List<T> tracks,
    (String?, String?) Function(T track) accessor,
    List<(Set<String>, List<String>)> tiers,
  ) {
    for (final (codes, titleKeys) in tiers) {
      for (final track in tracks) {
        final (language, title) = accessor(track);
        final lang = (language ?? '').toLowerCase();
        final name = (title ?? '').toLowerCase();
        if (codes.contains(lang) ||
            codes.any((code) => lang.startsWith('$code-')) ||
            titleKeys.any(name.contains)) {
          return track;
        }
      }
    }
    return tracks.isEmpty ? null : tracks.first;
  }

  MediaItem? get _nextEpisode {
    return widget.nextEpisodeOf?.call(_currentItem);
  }

  MediaItem? get _previousEpisode {
    return widget.previousEpisodeOf?.call(_currentItem);
  }

  /// On natural completion: mark the finished episode watched, then continue
  /// with the next one.
  Future<void> _autoPlayNext() async {
    if (_switchingEpisode) {
      return;
    }
    final next = _nextEpisode;
    if (next == null) {
      return;
    }
    final finished = _lastDuration;
    if (finished.inMilliseconds > 0) {
      unawaited(widget.onProgressChanged(_currentItem, finished, finished));
    }
    await _switchTo(next);
  }

  /// Manual skip: save the current position as-is, then switch.
  Future<void> _playNextManually() => _playEpisodeManually(_nextEpisode);

  Future<void> _playPreviousManually() =>
      _playEpisodeManually(_previousEpisode);

  Future<void> _playEpisodeManually(MediaItem? episode) async {
    if (_switchingEpisode || episode == null) {
      return;
    }
    unawaited(
      widget.onProgressChanged(_currentItem, _lastPosition, _lastDuration),
    );
    await _switchTo(episode);
  }

  Future<void> _switchTo(MediaItem next) async {
    _switchingEpisode = true;
    try {
      setState(() {
        _currentItem = next;
      });
      _autoTracksAppliedFor = null;
      _lastPosition = Duration.zero;
      _lastDuration = Duration.zero;
      final resume =
          next.playbackPositionMs > 5000 && next.playbackProgress < 0.95
          ? Duration(milliseconds: next.playbackPositionMs)
          : null;
      await _player.open(Media(_uriOf(next), start: resume));
    } finally {
      _switchingEpisode = false;
    }
  }

  Future<void> _takeScreenshot() async {
    final bytes = await _player.screenshot(format: 'image/png');
    if (!mounted) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    if (bytes == null) {
      messenger.showSnackBar(const SnackBar(content: Text('截图失败')));
      return;
    }

    try {
      final directory = PlatformServices.instance.paths.screenshotsDirectory;
      await directory.create(recursive: true);

      final safeTitle = (_currentItem.tmdbTitle ?? _currentItem.title)
          .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
      final now = DateTime.now();
      final stamp =
          '${now.hour.toString().padLeft(2, '0')}'
          '${now.minute.toString().padLeft(2, '0')}'
          '${now.second.toString().padLeft(2, '0')}';
      final file = File(
        '${directory.path}${Platform.pathSeparator}${safeTitle}_$stamp.png',
      );
      await file.writeAsBytes(bytes);
      messenger.showSnackBar(SnackBar(content: Text('截图已保存：${file.path}')));
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text('截图保存失败：$error')));
    }
  }

  void _closePlayer() {
    final onClose = widget.onClose;
    if (onClose != null) {
      onClose();
    } else {
      unawaited(Navigator.of(context).maybePop());
    }
  }

  List<(SubtitleTrack, String)> _subtitleTracks() => [
    (SubtitleTrack.no(), '关闭字幕'),
    for (final (index, track)
        in _player.state.tracks.subtitle
            .where((track) => track.id != 'auto' && track.id != 'no')
            .indexed)
      (track, _trackLabel(track.title, track.language, index)),
  ];

  List<(AudioTrack, String)> _audioTracks() => [
    for (final (index, track)
        in _player.state.tracks.audio
            .where((track) => track.id != 'auto' && track.id != 'no')
            .indexed)
      (track, _trackLabel(track.title, track.language, index)),
  ];

  Widget _buildVideoControls(VideoState state) {
    final controls = MaterialDesktopVideoControls(state);
    final hints = widget.gamepadHints;
    if (hints == null) {
      return controls;
    }

    return Listener(
      onPointerDown: (_) => hints.hide(),
      onPointerHover: (event) {
        if (event.delta != Offset.zero) {
          hints.hide();
        }
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          controls,
          Positioned(
            top: AppSpacing.huge,
            left: AppSpacing.xl,
            right: AppSpacing.xl,
            child: Align(
              alignment: Alignment.topRight,
              child: GamepadHints(
                activity: hints,
                message: [
                  'A 播放/暂停',
                  if (_episodes.isNotEmpty) 'Y 选集',
                  if (_previousEpisode != null || _nextEpisode != null)
                    'LB/RB 换集',
                  'B 返回',
                ].join(' · '),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final playerTheme = ThemeData.dark(useMaterial3: true).copyWith(
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppTokens.dark.accent,
        brightness: Brightness.dark,
      ).copyWith(
        primary: AppTokens.dark.accent,
        onPrimary: Colors.white,
        surface: AppTokens.dark.surface,
        onSurface: AppTokens.dark.textPrimary,
      ),
      extensions: const [AppTokens.dark],
    );

    final controlsTheme = MaterialDesktopVideoControlsThemeData(
      visibleOnMount: true,
      playAndPauseOnTap: true,
      controlsHoverDuration: const Duration(seconds: 6),
      seekBarPositionColor: AppTokens.dark.accent,
      seekBarThumbColor: AppTokens.dark.accent,
      topButtonBar: [
        Expanded(
          child: Text(
            _currentItem.tmdbTitle ?? _currentItem.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        _PlayerCloseButton(
          key: const ValueKey('player-close'),
          onClose: _closePlayer,
        ),
      ],
      bottomButtonBar: [
        const Expanded(child: SizedBox.shrink()),
        Expanded(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _EpisodeNavigationButton(
                key: const ValueKey('player-previous'),
                tooltip: _previousEpisode == null ? '没有上一集' : '上一集',
                icon: Icons.skip_previous_rounded,
                onPressed: _previousEpisode == null
                    ? null
                    : () => unawaited(_playPreviousManually()),
              ),
              const MaterialDesktopPlayOrPauseButton(
                key: ValueKey('player-play-pause'),
                iconSize: 36,
              ),
              _EpisodeNavigationButton(
                key: const ValueKey('player-next'),
                tooltip: _nextEpisode == null ? '没有下一集' : '下一集',
                icon: Icons.skip_next_rounded,
                onPressed: _nextEpisode == null
                    ? null
                    : () => unawaited(_playNextManually()),
              ),
            ],
          ),
        ),
        Expanded(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              const MaterialDesktopVolumeButton(),
              _RateButton(player: _player),
              _TrackMenuButton(
                tooltip: '字幕',
                icon: Icons.subtitles_outlined,
                loadTracks: _subtitleTracks,
                isSelected: (track) =>
                    _player.state.track.subtitle.id ==
                    (track as SubtitleTrack).id,
                onSelected: (track) =>
                    unawaited(_player.setSubtitleTrack(track as SubtitleTrack)),
              ),
              _TrackMenuButton(
                tooltip: '音轨',
                icon: Icons.graphic_eq,
                loadTracks: _audioTracks,
                isSelected: (track) =>
                    _player.state.track.audio.id == (track as AudioTrack).id,
                onSelected: (track) =>
                    unawaited(_player.setAudioTrack(track as AudioTrack)),
              ),
              if (PlatformServices.instance.paths.supportsScreenshots)
                MaterialDesktopCustomButton(
                  key: const ValueKey('player-screenshot'),
                  onPressed: () => unawaited(_takeScreenshot()),
                  icon: const Icon(Icons.photo_camera_outlined),
                ),
              const MaterialDesktopFullscreenButton(),
            ],
          ),
        ),
      ],
    );

    return Theme(
      data: playerTheme,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: MaterialDesktopVideoControlsTheme(
          normal: controlsTheme,
          fullscreen: controlsTheme,
          child: Video(
            key: _videoKey,
            controller: _controller,
            controls: _buildVideoControls,
          ),
        ),
      ),
    );
  }

  static String _trackLabel(String? title, String? language, int index) {
    final parts = [
      if (title != null && title.trim().isNotEmpty) title.trim(),
      if (language != null && language.trim().isNotEmpty) language.trim(),
    ];
    if (parts.isEmpty) {
      return '轨道 ${index + 1}';
    }
    return parts.join(' · ');
  }
}

enum _PlaybackOption {
  playPause,
  episodes,
  previous,
  next,
  volume,
  speed,
  subtitle,
  audio,
  fullscreen,
  screenshot,
  close,
}

class _EpisodeNavigationButton extends StatelessWidget {
  const _EpisodeNavigationButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      color: Colors.white,
      disabledColor: Colors.white38,
      iconSize: 32,
      icon: Icon(icon),
    );
  }
}

class _PlayerCloseButton extends StatelessWidget {
  const _PlayerCloseButton({super.key, required this.onClose});

  final VoidCallback onClose;

  Future<void> _close(BuildContext context) async {
    if (isFullscreen(context)) {
      await exitFullscreen(context);
    }
    if (context.mounted) {
      onClose();
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialDesktopCustomButton(
      onPressed: () => unawaited(_close(context)),
      icon: const Icon(Icons.close_rounded, color: Colors.white),
      iconSize: 30,
    );
  }
}

class _RateButton extends StatelessWidget {
  const _RateButton({required this.player});

  final Player player;

  static const rates = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return PopupMenuButton<double>(
      tooltip: '倍速',
      initialValue: player.state.rate,
      onSelected: (rate) => player.setRate(rate),
      color: colors.surface,
      itemBuilder: (context) => [
        for (final rate in rates)
          PopupMenuItem(
            value: rate,
            child: Text(
              rate == 1.0 ? '正常速度' : '${rate}x',
              style: TextStyle(color: colors.onSurface),
            ),
          ),
      ],
      icon: const Icon(Icons.speed, color: Colors.white),
    );
  }
}

/// Popup menu listing tracks read lazily at open time, so no stream wiring
/// is needed.
class _TrackMenuButton extends StatelessWidget {
  const _TrackMenuButton({
    required this.tooltip,
    required this.icon,
    required this.loadTracks,
    required this.isSelected,
    required this.onSelected,
  });

  final String tooltip;
  final IconData icon;
  final List<(Object, String)> Function() loadTracks;
  final bool Function(Object track) isSelected;
  final ValueChanged<Object> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return PopupMenuButton<Object>(
      tooltip: tooltip,
      onSelected: onSelected,
      color: colors.surface,
      itemBuilder: (context) {
        final entries = loadTracks();
        if (entries.isEmpty) {
          return [
            PopupMenuItem<Object>(
              enabled: false,
              child: Text(
                '无可用轨道',
                style: TextStyle(color: colors.onSurfaceVariant),
              ),
            ),
          ];
        }
        return [
          for (final (track, label) in entries)
            CheckedPopupMenuItem<Object>(
              value: track,
              checked: isSelected(track),
              child: Text(label, style: TextStyle(color: colors.onSurface)),
            ),
        ];
      },
      icon: Icon(icon, color: Colors.white),
    );
  }
}
