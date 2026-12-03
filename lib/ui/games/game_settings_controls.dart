import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/game_library_controller.dart';
import '../../core/games/local_game.dart';
import '../../theme/app_tokens.dart';
import '../widgets/jelly_button.dart';
import '../widgets/local_path_picker.dart';
import '../widgets/message_banner.dart';
import '../widgets/settings_action_row.dart';

class GameDirectoryControls extends StatelessWidget {
  const GameDirectoryControls({
    super.key,
    required this.games,
    this.autofocus = false,
  });

  final GameLibraryController games;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SettingsActionRow(
        autofocus: autofocus,
        icon: Icons.sports_esports_outlined,
        title: '游戏目录',
        detail: games.preferences.root.isEmpty
            ? '尚未设置。每款游戏放在一个子目录。'
            : games.preferences.root,
        onPressed: games.playing || games.scanning
            ? null
            : () async {
                final path = await pickLocalPath(
                  context,
                  title: '选择游戏目录',
                  initialPath: games.preferences.root,
                );
                if (path != null && context.mounted) {
                  await games.setRoot(path);
                }
              },
      ),
      if (games.unreadable)
        const MessageBanner(
          icon: Icons.warning_amber,
          message: '有游戏目录无法读取。目录恢复后可以重新扫描。',
        ),
    ],
  );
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

class IgdbCredentialsControls extends StatefulWidget {
  const IgdbCredentialsControls({super.key, required this.games});

  final GameLibraryController games;

  @override
  State<IgdbCredentialsControls> createState() =>
      _IgdbCredentialsControlsState();
}

class _IgdbCredentialsControlsState extends State<IgdbCredentialsControls> {
  late final _id = TextEditingController(
    text: widget.games.preferences.igdbClientId,
  );
  late final _secret = TextEditingController(
    text: widget.games.preferences.igdbClientSecret,
  );

  @override
  void dispose() {
    _id.dispose();
    _secret.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      TextField(
        controller: _id,
        enabled: !widget.games.playing,
        decoration: const InputDecoration(labelText: 'Twitch 应用 Client ID'),
      ),
      const SizedBox(height: AppSpacing.sm),
      TextField(
        controller: _secret,
        enabled: !widget.games.playing,
        obscureText: true,
        decoration: const InputDecoration(labelText: 'Twitch 应用 Client Secret'),
      ),
      const SizedBox(height: AppSpacing.md),
      if (!widget.games.playing)
        JellyButton(
          icon: Icons.save_outlined,
          label: '保存 IGDB 配置',
          onPressed: () => widget.games.savePreferences(
            widget.games.preferences.copyWith(
              igdbClientId: _id.text.trim(),
              igdbClientSecret: _secret.text.trim(),
            ),
          ),
        ),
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
              detail: game.visibleToFamily
                  ? '已允许家庭游玩'
                  : game.canLaunch
                  ? '尚未允许家庭游玩'
                  : '尚未确认启动程序',
              icon: Icons.sports_esports_outlined,
              onPressed: games.playing
                  ? null
                  : () => _manageGame(context, game.id),
            ),
          if (games.games.isEmpty) const Text('目录中还没有找到包含 EXE 的游戏文件夹。'),
        ],
      ),
    );
  }

  Future<void> _manageGame(BuildContext context, String id) => showDialog<void>(
    context: context,
    builder: (context) => ListenableBuilder(
      listenable: games,
      builder: (context, _) {
        final game = games.games.where((game) => game.id == id).firstOrNull;
        final credentials =
            games.preferences.igdbClientId.isNotEmpty &&
            games.preferences.igdbClientSecret.isNotEmpty;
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
                        title: '匹配 IGDB 资料',
                        detail: credentials ? null : '请先在「资料匹配」设置 Twitch 应用凭据',
                        icon: Icons.search,
                        onPressed: !credentials || games.playing
                            ? null
                            : () => _match(context, game),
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
      ),
    );
    if (result != null && context.mounted) {
      games.applyMetadata(game, result);
    }
  }
}

class _GameMatchDialog extends StatefulWidget {
  const _GameMatchDialog({required this.game, required this.search});
  final LocalGame game;
  final Future<List<GameMetadata>> Function(String title) search;

  @override
  State<_GameMatchDialog> createState() => _GameMatchDialogState();
}

class _GameMatchDialogState extends State<_GameMatchDialog> {
  late final _query = TextEditingController(
    text: widget.game.installation.name,
  );
  Future<List<GameMetadata>>? _results;

  void _search() {
    final title = _query.text.trim();
    if (title.isNotEmpty) {
      setState(() => _results = widget.search(title));
    }
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('匹配游戏资料'),
    content: SizedBox(
      width: 540,
      height: 360,
      child: Column(
        children: [
          TextField(
            controller: _query,
            autofocus: true,
            maxLength: 128,
            decoration: const InputDecoration(labelText: '游戏名称'),
            onSubmitted: (_) => _search(),
          ),
          Expanded(
            child: FutureBuilder<List<GameMetadata>>(
              future: _results,
              builder: (context, snapshot) {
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
                        onTap: () => Navigator.pop(context, result),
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
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      JellyButton(icon: Icons.search, label: '搜索', onPressed: _search),
    ],
  );
}
