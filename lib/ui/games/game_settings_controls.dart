import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../app/game_library_controller.dart';
import '../../core/games/game_directory.dart';
import '../../core/games/game_scanner.dart';
import '../../core/games/local_game.dart';
import '../../theme/app_tokens.dart';
import '../widgets/jelly_button.dart';
import '../widgets/local_path_picker.dart';
import '../widgets/message_banner.dart';
import '../widgets/settings_action_row.dart';
import 'rawg_attribution.dart';

class GameDirectoryControls extends StatelessWidget {
  const GameDirectoryControls({
    super.key,
    required this.games,
    this.autofocus = false,
  });

  final GameLibraryController games;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final directories = games.preferences.directories;
    final unreadable = games.unreadableDirectoryIds.length;
    return SettingsActionRow(
      autofocus: autofocus,
      icon: Icons.sports_esports_outlined,
      title: '游戏目录',
      detail: directories.isEmpty
          ? '尚未添加，可添加多个文件夹'
          : unreadable > 0
          ? '${directories.length} 个目录 · $unreadable 个目录读取异常'
          : '${directories.length} 个目录 · ${directories.first.path}',
      onPressed: games.playing ? null : () => _manageDirectories(context),
    );
  }

  Future<void> _manageDirectories(BuildContext context) => showDialog<void>(
    context: context,
    builder: (context) => ListenableBuilder(
      listenable: games,
      builder: (context, _) {
        final directories = games.preferences.directories;
        final canEdit = !games.playing && !games.scanning;
        return AlertDialog(
          title: const Text('游戏目录'),
          scrollable: true,
          content: SizedBox(
            width: 540,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SettingsActionRow(
                  autofocus: true,
                  title: '添加游戏目录',
                  detail: games.scanning ? '扫描中…' : '选择包含各游戏安装文件夹的上一级目录',
                  icon: Icons.create_new_folder_outlined,
                  onPressed: canEdit
                      ? () => _pickDirectory(
                          context,
                          initialPath: directories.firstOrNull?.path,
                        )
                      : null,
                ),
                for (final directory in directories)
                  SettingsActionRow(
                    key: ValueKey(directory.id),
                    title: p.basename(directory.path),
                    detail: games.unreadableDirectoryIds.contains(directory.id)
                        ? '${directory.path}\n读取异常，恢复访问后可重新扫描'
                        : directory.path,
                    icon: Icons.folder_outlined,
                    onPressed: canEdit
                        ? () => _editDirectory(context, directory)
                        : null,
                  ),
                if (games.error case final String error)
                  MessageBanner(
                    icon: Icons.error_outline,
                    message: error,
                    onClose: games.clearError,
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('完成'),
            ),
          ],
        );
      },
    ),
  );

  Future<void> _pickDirectory(
    BuildContext context, {
    String? initialPath,
    GameDirectory? directory,
  }) async {
    final path = await pickLocalPath(
      context,
      title: '选择游戏目录',
      initialPath: initialPath,
    );
    if (path == null || !context.mounted) {
      return;
    }
    if (directory == null) {
      await games.addDirectory(path);
    } else {
      await games.moveDirectory(directory.id, path);
    }
  }

  Future<void> _editDirectory(
    BuildContext context,
    GameDirectory directory,
  ) async {
    final move = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('管理游戏目录'),
        content: Text(directory.path),
        actions: [
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('更改位置'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('从游戏库移除'),
          ),
        ],
      ),
    );
    if (move == null || !context.mounted) {
      return;
    }
    if (move) {
      await _pickDirectory(
        context,
        initialPath: directory.path,
        directory: directory,
      );
    } else {
      await games.removeDirectory(directory.id);
    }
  }
}

class GamePolicyControls extends StatelessWidget {
  const GamePolicyControls({super.key, required this.games});

  final GameLibraryController games;

  @override
  Widget build(BuildContext context) {
    final preferences = games.preferences;
    return Column(
      children: [
        SettingsActionRow(
          title: '游戏时长限制',
          icon: Icons.timer_outlined,
          detail: preferences.unlimitedPlay ? '不限时间' : '按轮计时 · 到点后有 60 秒保存进度',
          onPressed: games.playing ? null : () => _selectLimit(context),
        ),
        if (!preferences.unlimitedPlay) ...[
          _number(
            context,
            '每轮游玩时长',
            preferences.roundMinutes,
            600,
            '分钟',
            (value) => games.savePreferences(
              games.preferences.copyWith(roundMinutes: value),
            ),
          ),
          _number(
            context,
            '每日游戏轮数',
            preferences.dailyRounds,
            99,
            '轮',
            (value) => games.savePreferences(
              games.preferences.copyWith(dailyRounds: value),
            ),
          ),
          _number(
            context,
            '游戏轮间休息',
            preferences.restMinutes,
            600,
            '分钟',
            (value) => games.savePreferences(
              games.preferences.copyWith(restMinutes: value),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _selectLimit(BuildContext context) async {
    final selected = await showDialog<bool>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('游戏时长限制'),
        children: [
          for (final (unlimited, label) in const [
            (false, '按轮计时'),
            (true, '不限时间'),
          ])
            SettingsActionRow(
              autofocus: unlimited == games.preferences.unlimitedPlay,
              title: label,
              detail: unlimited ? '持续生效，直到改回按轮计时' : null,
              icon: unlimited ? Icons.all_inclusive : Icons.timer_outlined,
              onPressed: () => Navigator.pop(context, unlimited),
            ),
        ],
      ),
    );
    if (selected != null && context.mounted) {
      games.savePreferences(
        games.preferences.copyWith(unlimitedPlay: selected),
      );
    }
  }

  Widget _number(
    BuildContext context,
    String label,
    int value,
    int maximum,
    String unit,
    ValueChanged<int> save,
  ) => SettingsActionRow(
    title: label,
    icon: Icons.schedule_outlined,
    detail: '$value $unit',
    onPressed: games.playing
        ? null
        : () async {
            final selected = await showDialog<int>(
              context: context,
              builder: (_) => _GameNumberDialog(
                label: label,
                value: value,
                maximum: maximum,
                unit: unit,
              ),
            );
            if (selected != null && context.mounted) {
              save(selected);
            }
          },
  );
}

class _GameNumberDialog extends StatefulWidget {
  const _GameNumberDialog({
    required this.label,
    required this.value,
    required this.maximum,
    required this.unit,
  });

  final String label;
  final int value;
  final int maximum;
  final String unit;

  @override
  State<_GameNumberDialog> createState() => _GameNumberDialogState();
}

class _GameNumberDialogState extends State<_GameNumberDialog> {
  final _form = GlobalKey<FormState>();
  var _value = 0;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.label),
    content: Form(
      key: _form,
      child: TextFormField(
        autofocus: true,
        initialValue: '${widget.value}',
        keyboardType: TextInputType.number,
        decoration: InputDecoration(suffixText: widget.unit),
        validator: (text) {
          final parsed = int.tryParse(text ?? '');
          return parsed == null || parsed < 1 || parsed > widget.maximum
              ? '请输入 1 到 ${widget.maximum} 的整数。'
              : null;
        },
        onSaved: (text) => _value = int.parse(text!),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(
        onPressed: () {
          final form = _form.currentState!;
          if (form.validate()) {
            form.save();
            Navigator.pop(context, _value);
          }
        },
        child: const Text('保存'),
      ),
    ],
  );
}

class RawgApiKeyDialog extends StatefulWidget {
  const RawgApiKeyDialog({super.key, required this.games, required this.proxy});

  final GameLibraryController games;
  final String proxy;

  @override
  State<RawgApiKeyDialog> createState() => _RawgApiKeyDialogState();
}

class _RawgApiKeyDialogState extends State<RawgApiKeyDialog> {
  late final _apiKey = TextEditingController(
    text: widget.games.preferences.rawgApiKey,
  );
  String? _error;
  String? _testResult;
  var _testing = false;

  @override
  void dispose() {
    _apiKey.dispose();
    super.dispose();
  }

  void _save() {
    final games = widget.games;
    if (games.playing) {
      setState(() => _error = '请先退出正在游玩的游戏。');
      return;
    }
    final key = _apiKey.text.trim();
    final preferences = games.preferences;
    games.savePreferences(preferences.copyWith(rawgApiKey: key));
    if (games.error case final String error) {
      setState(() => _error = error);
      return;
    }
    Navigator.pop(context);
  }

  Future<void> _testConnection() async {
    final apiKey = _apiKey.text.trim();
    if (apiKey.isEmpty) {
      setState(() => _error = '请输入 RAWG API Key。');
      return;
    }
    setState(() {
      _error = null;
      _testResult = null;
      _testing = true;
    });
    try {
      final matches = await widget.games.testRawgConnection(
        apiKey: apiKey,
        proxy: widget.proxy,
      );
      if (!mounted) {
        return;
      }
      final sample =
          matches
              .where((game) => game.platforms == 'Nintendo Switch')
              .firstOrNull ??
          matches.firstOrNull;
      final description = [
        if (sample != null) sample.title,
        if (sample != null && sample.platforms.isNotEmpty) sample.platforms,
        if (sample?.year case final int year) '$year',
      ].join(' · ');
      setState(
        () => _testResult = sample == null
            ? '连接成功，示例查询没有返回游戏。'
            : '连接成功，找到 $description。',
      );
    } on FormatException catch (error) {
      if (mounted) {
        setState(() => _error = error.message);
      }
    } finally {
      if (mounted) {
        setState(() => _testing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('游戏资料 · RAWG'),
    scrollable: true,
    content: SizedBox(
      width: 460,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            autofocus: true,
            enabled: !_testing,
            controller: _apiKey,
            obscureText: true,
            decoration: InputDecoration(
              labelText: 'RAWG API Key',
              errorText: _error,
              errorMaxLines: 3,
              helperText: '清空后保存即可关闭此资料源',
            ),
            onChanged: (_) {
              if (_error != null || _testResult != null) {
                setState(() {
                  _error = null;
                  _testResult = null;
                });
              }
            },
            onSubmitted: (_) => _save(),
          ),
          if (_testing || _testResult != null) ...[
            const SizedBox(height: AppSpacing.md),
            Semantics(
              liveRegion: true,
              child: Text(_testResult ?? '正在查询 Super Mario Odyssey…'),
            ),
          ],
          if (_testResult != null)
            const Align(
              alignment: Alignment.centerLeft,
              child: RawgAttribution(),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton.tonal(
        onPressed: _testing ? null : _testConnection,
        child: const Text('测试连接'),
      ),
      FilledButton(onPressed: _testing ? null : _save, child: const Text('保存')),
    ],
  );
}

class GameSetupList extends StatelessWidget {
  const GameSetupList({super.key, required this.games, required this.proxy});

  final GameLibraryController games;
  final String proxy;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: games,
      builder: (context, _) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (index, game) in games.games.indexed)
            SettingsActionRow(
              key: ValueKey(game.id),
              autofocus: index == 0,
              title: game.title,
              detail: '${_launchStatus(game)}\n${game.installation.folder}',
              icon: Icons.sports_esports_outlined,
              onPressed: games.playing
                  ? null
                  : () => _manageGame(context, game.id),
            ),
          if (games.games.isEmpty) const Text('目录中还没有找到包含 EXE 的游戏文件夹。'),
          if (games.games.any(
            (game) => game.metadata?.source == GameMetadataSource.rawg,
          ))
            const RawgAttribution(),
        ],
      ),
    );
  }

  static String _launchStatus(LocalGame game) => game.visibleToFamily
      ? '已允许家庭游玩'
      : game.canLaunch
      ? '尚未允许家庭游玩'
      : '尚未确认启动程序';

  Future<void> _manageGame(BuildContext context, String id) => showDialog<void>(
    context: context,
    builder: (context) => ListenableBuilder(
      listenable: games,
      builder: (context, _) {
        final game = games.games.where((game) => game.id == id).firstOrNull;
        return AlertDialog(
          title: Text(game?.title ?? '游戏已移除'),
          scrollable: true,
          content: game == null
              ? null
              : SizedBox(
                  width: 540,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SettingsActionRow(
                        autofocus: true,
                        title: '确认启动 EXE',
                        detail: game.canLaunch
                            ? game.record.executable
                            : '尚未确认',
                        icon: Icons.settings_applications_outlined,
                        onPressed: games.playing
                            ? null
                            : () => _chooseExecutable(context, game),
                      ),
                      SwitchListTile(
                        title: const Text('允许家庭游玩'),
                        subtitle: const Text('更换 EXE 后需要重新允许'),
                        value: game.visibleToFamily,
                        onChanged: game.canLaunch && !games.playing
                            ? (value) => games.setFamilyAllowed(game, value)
                            : null,
                      ),
                      SettingsActionRow(
                        title: '编辑本地资料',
                        detail: _localMetadataSummary(game),
                        icon: Icons.edit_note_rounded,
                        onPressed: games.playing
                            ? null
                            : () => _editLocalMetadata(context, game),
                      ),
                      SettingsActionRow(
                        title: '匹配 RAWG 资料',
                        detail: games.preferences.rawgApiKey.isEmpty
                            ? '请先在「设置 → 资料匹配」配置 RAWG'
                            : null,
                        icon: Icons.search,
                        onPressed:
                            games.playing ||
                                games.preferences.rawgApiKey.isEmpty
                            ? null
                            : () => _match(context, game),
                      ),
                      if (game.metadata?.source == GameMetadataSource.rawg)
                        const RawgAttribution(),
                      if (games.error case final String error)
                        MessageBanner(
                          icon: Icons.error_outline,
                          message: error,
                          onClose: games.clearError,
                        ),
                    ],
                  ),
                ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('完成'),
            ),
          ],
        );
      },
    ),
  );

  static String _localMetadataSummary(LocalGame game) {
    final parts = <String>[
      if (game.installation.metadata != null) '已保存 game.json',
      if (game.installation.cover != null) '已有封面',
      if (game.installation.backdrop != null) '已有背景',
    ];
    return parts.isEmpty
        ? '自定义中文名称、简介、封面与背景（保存到游戏目录）'
        : parts.join(' · ');
  }

  Future<void> _editLocalMetadata(BuildContext context, LocalGame game) =>
      showDialog<void>(
        context: context,
        builder: (_) => _LocalGameMetadataDialog(games: games, game: game),
      );
  Future<void> _chooseExecutable(BuildContext context, LocalGame game) async {
    final selected = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('确认这款游戏的启动 EXE'),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            child: Text(game.installation.name),
          ),
          for (final exe in game.installation.executables)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, exe),
              child: Text(exe),
            ),
        ],
      ),
    );
    if (selected != null && context.mounted) {
      games.setExecutable(game, selected);
    }
  }

  Future<void> _match(BuildContext context, LocalGame game) async {
    final result = await showDialog<GameMetadata>(
      context: context,
      builder: (context) => _GameMatchDialog(
        game: game,
        search: (title) => games.searchMetadata(title, proxy: proxy),
        complete: (game) => games.completeMetadata(game, proxy: proxy),
      ),
    );
    if (result != null && context.mounted) {
      games.applyMetadata(game, result);
    }
  }
}

class _GameMatchDialog extends StatefulWidget {
  const _GameMatchDialog({
    required this.game,
    required this.search,
    required this.complete,
  });
  final LocalGame game;
  final Future<List<GameMetadata>> Function(String title) search;
  final Future<GameMetadata> Function(GameMetadata) complete;

  @override
  State<_GameMatchDialog> createState() => _GameMatchDialogState();
}

class _GameMatchDialogState extends State<_GameMatchDialog> {
  late final _query = TextEditingController(
    text: widget.game.installation.name,
  );
  Future<List<GameMetadata>>? _results;
  var _loadingDetails = false;

  void _search() {
    final title = _query.text.trim();
    if (title.isNotEmpty && !_loadingDetails) {
      setState(() => _results = widget.search(title));
    }
  }

  Future<void> _select(GameMetadata game) async {
    if (_loadingDetails) {
      return;
    }
    setState(() => _loadingDetails = true);
    game = await widget.complete(game);
    if (mounted && ModalRoute.of(context)?.isCurrent == true) {
      Navigator.pop(context, game);
    }
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('匹配 RAWG 资料'),
    content: SizedBox(
      width: 540,
      height: 360,
      child: Column(
        children: [
          TextField(
            controller: _query,
            autofocus: true,
            enabled: !_loadingDetails,
            maxLength: 128,
            decoration: const InputDecoration(labelText: '游戏名称'),
            onSubmitted: (_) => _search(),
          ),
          Expanded(
            child: FutureBuilder<List<GameMetadata>>(
              future: _results,
              builder: (context, snapshot) {
                if (_loadingDetails) {
                  return const Center(child: Text('正在获取游戏资料…'));
                }
                if (_results == null) {
                  return const Center(child: Text('搜索后选择对应的作品和平台。'));
                }
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  final error = snapshot.error!;
                  return Center(
                    child: Text(
                      '匹配游戏失败：${error is FormatException ? error.message : error}',
                    ),
                  );
                }
                final results = snapshot.data ?? const [];
                if (results.isEmpty) {
                  return const Center(child: Text('没有找到匹配游戏。'));
                }
                return ListView(
                  children: [
                    for (final result in results)
                      ListTile(
                        title: Text(result.title),
                        subtitle: Text(
                          [
                            if (result.year case final int year) '$year',
                            if (result.platforms.isNotEmpty) result.platforms,
                          ].join(' · '),
                        ),
                        onTap: () => _select(result),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    ),
    actions: [
      if (_results != null) const RawgAttribution(),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      if (!_loadingDetails)
        JellyButton(icon: Icons.search, label: '搜索', onPressed: _search),
    ],
  );
}

class _LocalGameMetadataDialog extends StatefulWidget {
  const _LocalGameMetadataDialog({required this.games, required this.game});

  final GameLibraryController games;
  final LocalGame game;

  @override
  State<_LocalGameMetadataDialog> createState() =>
      _LocalGameMetadataDialogState();
}

class _LocalGameMetadataDialogState extends State<_LocalGameMetadataDialog> {
  late final _title = TextEditingController(text: widget.game.title);
  late final _year = TextEditingController(
    text: widget.game.metadata?.year?.toString() ?? '',
  );
  late final _platforms = TextEditingController(
    text: widget.game.metadata?.platforms ?? '',
  );
  late final _description = TextEditingController(
    text: widget.game.metadata?.description ?? '',
  );
  String? _coverPath;
  String? _backdropPath;
  var _removeCover = false;
  var _removeBackdrop = false;
  var _saving = false;
  String? _error;

  String? get _effectiveCover =>
      _removeCover ? null : (_coverPath ?? widget.game.installation.cover);

  String? get _effectiveBackdrop => _removeBackdrop
      ? null
      : (_backdropPath ?? widget.game.installation.backdrop);

  @override
  void dispose() {
    _title.dispose();
    _year.dispose();
    _platforms.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pickImage({required bool backdrop}) async {
    final initialPath = backdrop ? _effectiveBackdrop : _effectiveCover;
    final picked = await pickLocalPath(
      context,
      title: backdrop ? '选择游戏横版背景图' : '选择游戏竖版封面图',
      initialPath: initialPath ?? widget.game.installation.folder,
      extensions: GameScanner.imageExtensions,
    );
    if (picked == null || !mounted) {
      return;
    }
    setState(() {
      if (backdrop) {
        _backdropPath = picked;
        _removeBackdrop = false;
      } else {
        _coverPath = picked;
        _removeCover = false;
      }
      _error = null;
    });
  }

  Future<void> _save() async {
    if (_saving) {
      return;
    }
    final yearText = _year.text.trim();
    int? parsedYear;
    if (yearText.isNotEmpty) {
      parsedYear = int.tryParse(yearText);
      if (parsedYear == null || parsedYear < 1970 || parsedYear > 2100) {
        setState(() => _error = '发行年份请输入 1970 到 2100 之间的数字。');
        return;
      }
    }

    final oldCover = widget.game.installation.cover;
    final oldBackdrop = widget.game.installation.backdrop;
    setState(() {
      _saving = true;
      _error = null;
    });
    final ok = await widget.games.saveLocalMetadata(
      widget.game,
      title: _title.text,
      year: parsedYear,
      platforms: _platforms.text,
      description: _description.text,
      coverSourcePath: _coverPath,
      backdropSourcePath: _backdropPath,
      removeCover: _removeCover,
      removeBackdrop: _removeBackdrop,
    );
    if (!mounted) {
      return;
    }
    if (!ok) {
      setState(() {
        _saving = false;
        _error = widget.games.error ?? '保存失败，请检查游戏目录写入权限。';
      });
      return;
    }

    final refreshed = widget.games.games
        .where((item) => item.id == widget.game.id)
        .firstOrNull;
    for (final path in [
      oldCover,
      oldBackdrop,
      refreshed?.installation.cover,
      refreshed?.installation.backdrop,
    ]) {
      if (path != null && path.isNotEmpty) {
        unawaited(FileImage(File(path)).evict());
      }
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return AlertDialog(
      title: const Text('编辑游戏本地资料'),
      scrollable: true,
      content: SizedBox(
        width: 560,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '保存到游戏目录根目录的 game.json、cover.* 和 background.*，显示优先级高于 RAWG。',
              style: TextStyle(color: tokens.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _title,
              autofocus: true,
              enabled: !_saving,
              decoration: const InputDecoration(
                labelText: '游戏名称（中文/自定义）',
                prefixIcon: Icon(Icons.title_rounded),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                SizedBox(
                  width: 150,
                  child: TextField(
                    controller: _year,
                    enabled: !_saving,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: '发行年份',
                      hintText: '如 2024',
                      prefixIcon: Icon(Icons.calendar_today_outlined, size: 18),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: TextField(
                    controller: _platforms,
                    enabled: !_saving,
                    decoration: const InputDecoration(
                      labelText: '平台 / 标签',
                      hintText: '如 PC · 动作冒险',
                      prefixIcon: Icon(Icons.label_outline_rounded, size: 20),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _description,
              enabled: !_saving,
              minLines: 3,
              maxLines: 5,
              decoration: const InputDecoration(
                labelText: '游戏简介',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            _ImageFieldRow(
              label: '竖版封面（cover，建议 2:3）',
              path: _effectiveCover,
              aspectRatio: 2 / 3,
              enabled: !_saving,
              onPick: () => unawaited(_pickImage(backdrop: false)),
              onClear: _effectiveCover == null
                  ? null
                  : () => setState(() {
                      _coverPath = null;
                      _removeCover = true;
                    }),
            ),
            const SizedBox(height: AppSpacing.md),
            _ImageFieldRow(
              label: '横版背景（background，建议 16:9）',
              path: _effectiveBackdrop,
              aspectRatio: 16 / 9,
              enabled: !_saving,
              onPick: () => unawaited(_pickImage(backdrop: true)),
              onClear: _effectiveBackdrop == null
                  ? null
                  : () => setState(() {
                      _backdropPath = null;
                      _removeBackdrop = true;
                    }),
            ),
            if (_error case final String error) ...[
              const SizedBox(height: AppSpacing.md),
              MessageBanner(icon: Icons.error_outline, message: error),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _saving ? null : () => unawaited(_save()),
          child: Text(_saving ? '保存中…' : '保存'),
        ),
      ],
    );
  }
}

class _ImageFieldRow extends StatelessWidget {
  const _ImageFieldRow({
    required this.label,
    required this.path,
    required this.aspectRatio,
    required this.enabled,
    required this.onPick,
    required this.onClear,
  });

  final String label;
  final String? path;
  final double aspectRatio;
  final bool enabled;
  final VoidCallback onPick;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final previewHeight = 56.0;
    final previewWidth = (previewHeight * aspectRatio).clamp(38.0, 100.0);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm + 2),
      decoration: BoxDecoration(
        color: tokens.surfaceVariant.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: tokens.cardBorder),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.sm),
            child: SizedBox(
              width: previewWidth,
              height: previewHeight,
              child: path == null
                  ? ColoredBox(
                      color: tokens.surface,
                      child: Icon(
                        Icons.image_outlined,
                        color: tokens.textSecondary,
                      ),
                    )
                  : Image.file(
                      File(path!),
                      fit: BoxFit.cover,
                      cacheWidth: 200,
                      errorBuilder: (_, _, _) => ColoredBox(
                        color: tokens.surface,
                        child: Icon(
                          Icons.broken_image_outlined,
                          color: tokens.textSecondary,
                        ),
                      ),
                    ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  path == null ? '未设置' : p.basename(path!),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: tokens.textSecondary, fontSize: 12),
                ),
              ],
            ),
          ),
          if (onClear != null)
            TextButton(
              onPressed: enabled ? onClear : null,
              child: const Text('清除'),
            ),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 38),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.xs,
              ),
            ),
            onPressed: enabled ? onPick : null,
            child: const Text('选择图片'),
          ),
        ],
      ),
    );
  }
}
