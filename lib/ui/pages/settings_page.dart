import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../app/app_section.dart';
import '../../app/gacha_packs_controller.dart';
import '../../app/game_library_controller.dart';
import '../../app/library_controller.dart';
import '../../app/library_scope.dart';
import '../../app/settings_controller.dart';
import '../../app/settings_scope.dart';
import '../../core/gacha/gacha_store.dart';
import '../../core/system/platform_services.dart';
import '../../theme/app_assets.dart';
import '../../theme/app_tokens.dart';
import '../games/game_settings_controls.dart';
import '../format/formatters.dart';
import '../widgets/block_asset.dart';
import '../widgets/local_path_picker.dart';
import '../widgets/message_banner.dart';
import '../widgets/section_header.dart';
import '../widgets/settings_action_row.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    this.gachaPacks,
    this.games,
    this.openGameSettings = false,
  });

  final GachaPacksController? gachaPacks;
  final GameLibraryController? games;
  final bool openGameSettings;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  var _category = _SettingsCategory.library;
  final _contentFocus = FocusNode(debugLabel: '设置列表');

  @override
  void dispose() {
    _contentFocus.dispose();
    super.dispose();
  }

  void _selectCategory(_SettingsCategory category) {
    if (_category != category) {
      setState(() => _category = category);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _category == category) {
        _contentFocus.traversalDescendants.firstOrNull?.requestFocus();
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) {
    final controller = LibraryScope.of(context);
    final settings = SettingsScope.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.lg,
        AppSpacing.xl,
        AppSpacing.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(
            title: '设置',
            iconAsset: AppAssets.settings,
            accentColor: AppTokens.of(context).accent,
            subtitle: _category.subtitle,
          ),
          const SizedBox(height: AppSpacing.lg),
          if (settings.error != null) ...[
            MessageBanner(
              icon: Icons.error_outline,
              message: settings.error!,
              onClose: settings.clearError,
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          if (controller.error != null) ...[
            MessageBanner(
              icon: Icons.error_outline,
              message: controller.error!,
              onClose: controller.clearError,
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          if (controller.skippedPaths.isNotEmpty) ...[
            MessageBanner(
              icon: Icons.warning_amber,
              message: '有 ${controller.skippedPaths.length} 个路径无法读取或不存在。',
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          if (widget.games?.error case final String error) ...[
            MessageBanner(
              icon: Icons.error_outline,
              message: error,
              onClose: widget.games!.clearError,
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          Expanded(
            child: FocusTraversalGroup(
              policy: ReadingOrderTraversalPolicy(),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _SettingsCategoryNav(
                    selected: _category,
                    onSelected: _selectCategory,
                  ),
                  const SizedBox(width: AppSpacing.lg),
                  Expanded(
                    child: Focus(
                      focusNode: _contentFocus,
                      canRequestFocus: false,
                      skipTraversal: true,
                      child: SingleChildScrollView(
                        key: ValueKey(_category),
                        padding: const EdgeInsets.only(bottom: AppSpacing.xl),
                        child: _buildCategoryContent(controller, settings),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryContent(
    LibraryController controller,
    SettingsController settings,
  ) {
    return switch (_category) {
      _SettingsCategory.library => _LibraryTab(
        controller: controller,
        settings: settings,
        games: widget.games,
        focusGameDirectory: widget.openGameSettings,
      ),
      _SettingsCategory.scraper => _ScraperTab(
        controller: controller,
        settings: settings,
        games: widget.games,
      ),
      _SettingsCategory.playback => _PlaybackTab(
        controller: controller,
        settings: settings,
        games: widget.games,
      ),
      _SettingsCategory.appearance => _AppearanceTab(settings: settings),
      _SettingsCategory.gacha => _SettingsRows(
        children: [
          if (widget.gachaPacks case final GachaPacksController packs)
            _GachaPacksSettingsCard(packs: packs),
          _GachaDrawsSettingsCard(settings: settings),
        ],
      ),
      _SettingsCategory.system => _SystemTab(
        settings: settings,
        games: widget.games,
      ),
    };
  }
}

enum _SettingsCategory {
  library('本地库', '管理影视和游戏目录、扫描与启动文件。', AppAssets.mediaLibrary),
  scraper('资料匹配', '配置影视和游戏的资料来源。', AppAssets.scrape),
  playback('播放与时长', '调整轨道偏好、影视和游戏时长及家长密码。', AppAssets.parentalControl),
  appearance('外观', '调整主题、背景和视觉风格。', AppAssets.appearance),
  gacha('抽卡', '导入卡包和管理抽卡次数。', AppAssets.draw),
  system('系统与关于', '管理启动行为并查看本机数据位置和版本。', AppAssets.dinosaur);

  const _SettingsCategory(this.title, this.subtitle, this.icon);

  final String title;
  final String subtitle;
  final String icon;

  /// 规范 §4.3 分区色：媒体库=积木黄、刮削=冒险蓝、家长=草地绿、
  /// 外观=魔法紫、关于=天空青。
  Color blockColor(AppTokens tokens) {
    return switch (this) {
      _SettingsCategory.library => tokens.brickYellow,
      _SettingsCategory.scraper => tokens.accent,
      _SettingsCategory.playback => tokens.brickGreen,
      _SettingsCategory.appearance => tokens.brickPurple,
      _SettingsCategory.gacha => tokens.brickYellow,
      _SettingsCategory.system => AppTokens.cyanAccent,
    };
  }
}

/// 左侧积木分类导航：白色积木按钮，选中时变为该分类的品牌色积木块。
class _SettingsCategoryNav extends StatelessWidget {
  const _SettingsCategoryNav({
    required this.selected,
    required this.onSelected,
  });

  final _SettingsCategory selected;
  final ValueChanged<_SettingsCategory> onSelected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 216,
      child: ListView(
        padding: const EdgeInsets.only(right: AppSpacing.xs),
        children: [
          for (final category in _SettingsCategory.values)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: _SettingsNavItem(
                category: category,
                selected: category == selected,
                onPressed: () => onSelected(category),
              ),
            ),
        ],
      ),
    );
  }
}

class _SettingsNavItem extends StatefulWidget {
  const _SettingsNavItem({
    required this.category,
    required this.selected,
    required this.onPressed,
  });

  final _SettingsCategory category;
  final bool selected;
  final VoidCallback onPressed;

  @override
  State<_SettingsNavItem> createState() => _SettingsNavItemState();
}

class _SettingsNavItemState extends State<_SettingsNavItem> {
  final _focusNode = FocusNode();
  var _focused = false;
  var _hovered = false;
  var _pressed = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(() {
      setState(() => _focused = _focusNode.hasFocus);
    });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  /// 浅色积木底（积木黄/天空青）配深色文字，其余配白字。
  static Color _foregroundOn(Color color) => AppTokens.contrastOn(color);

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final color = widget.category.blockColor(tokens);
    final selected = widget.selected;
    final highlighted = _hovered || _focused;
    final foreground = selected ? _foregroundOn(color) : tokens.textPrimary;

    return Tooltip(
      message: widget.category.subtitle,
      waitDuration: const Duration(milliseconds: 500),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() {
          _hovered = false;
          _pressed = false;
        }),
        child: Listener(
          onPointerDown: (_) => setState(() => _pressed = true),
          onPointerUp: (_) => setState(() => _pressed = false),
          onPointerCancel: (_) => setState(() => _pressed = false),
          child: AnimatedScale(
            scale: _pressed
                ? 0.97
                : highlighted && !selected
                ? 1.02
                : 1,
            duration: AppDurations.hover,
            curve: Curves.easeOutBack,
            child: AnimatedContainer(
              duration: AppDurations.hover,
              decoration: BoxDecoration(
                color: selected
                    ? color
                    : highlighted
                    ? Color.alphaBlend(
                        color.withValues(alpha: 0.14),
                        tokens.surface,
                      )
                    : tokens.surface.withValues(alpha: 0.92),
                borderRadius: const BorderRadius.all(
                  Radius.circular(AppRadius.md),
                ),
                border: Border.all(
                  color: _focused
                      ? tokens.accent
                      : selected
                      ? color
                      : tokens.cardBorder,
                  width: _focused ? 2.5 : 1.5,
                ),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: tokens.hardShadow.withValues(alpha: 0.4),
                          blurRadius: 0,
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : const [],
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  focusNode: _focusNode,
                  borderRadius: const BorderRadius.all(
                    Radius.circular(AppRadius.md),
                  ),
                  onTap: widget.onPressed,
                  enableFeedback: true,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.md,
                    ),
                    child: Row(
                      children: [
                        BlockIcon(
                          widget.category.icon,
                          size: 24,
                          color: selected ? foreground : color,
                        ),
                        const SizedBox(width: AppSpacing.sm + 2),
                        Expanded(
                          child: Text(
                            widget.category.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: foreground,
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LibraryTab extends StatelessWidget {
  const _LibraryTab({
    required this.controller,
    required this.settings,
    required this.games,
    required this.focusGameDirectory,
  });

  final LibraryController controller;
  final SettingsController settings;
  final GameLibraryController? games;
  final bool focusGameDirectory;

  @override
  Widget build(BuildContext context) {
    final games = this.games;
    return _SettingsRows(
      children: [
        _SettingsGroup(
          title: '内容目录',
          children: [
            SettingsActionRow(
              autofocus: !focusGameDirectory || games == null,
              title: '影视目录',
              icon: Icons.video_library_outlined,
              detail: controller.roots.isEmpty
                  ? '尚未添加，可添加多个文件夹'
                  : '${controller.roots.length} 个目录 · ${controller.roots.first}',
              onPressed: () => _manageFilmDirectories(context),
            ),
            if (games != null)
              GameDirectoryControls(
                games: games,
                autofocus: focusGameDirectory,
              ),
          ],
        ),
        _SettingsGroup(
          title: '扫描与管理',
          children: [
            SettingsActionRow(
              title: '重新扫描影视',
              icon: Icons.sync,
              detail: controller.scanning
                  ? '扫描中…'
                  : '${controller.items.length} 个视频 · ${controller.favoriteCount} 个收藏',
              onPressed: controller.roots.isEmpty || controller.scanning
                  ? null
                  : () => _scanFilms(context),
            ),
            if (controller.supportsAutoScan)
              SwitchListTile(
                secondary: const Icon(Icons.autorenew),
                title: const Text('自动扫描影视目录'),
                subtitle: const Text('目录有变化时自动更新，播放中会推迟扫描'),
                value: settings.autoScanEnabled,
                onChanged: settings.setAutoScanEnabled,
              ),
            if (games != null) ...[
              SettingsActionRow(
                title: '重新扫描游戏',
                icon: Icons.sync,
                detail: games.scanning ? '扫描中…' : '${games.games.length} 款游戏',
                onPressed:
                    games.preferences.directories.isEmpty ||
                        games.scanning ||
                        games.playing
                    ? null
                    : games.rescan,
              ),
              SettingsActionRow(
                title: '管理游戏',
                icon: Icons.sports_esports_outlined,
                detail: '确认启动 EXE、设置家庭可见性和匹配资料',
                onPressed: games.games.isEmpty || games.playing
                    ? null
                    : () => _manageGames(context, games),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Future<void> _scanFilms(BuildContext context) async {
    await controller.scan();
    if (!context.mounted || controller.error != null) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('扫描完成，媒体库共 ${controller.items.length} 个视频。')),
    );
  }

  Future<void> _manageFilmDirectories(BuildContext context) => showDialog<void>(
    context: context,
    builder: (context) => ListenableBuilder(
      listenable: controller,
      builder: (context, _) => AlertDialog(
        title: const Text('影视目录'),
        scrollable: true,
        content: SizedBox(
          width: 540,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SettingsActionRow(
                autofocus: true,
                title: '添加影视目录',
                icon: Icons.create_new_folder_outlined,
                onPressed: () async {
                  final path = await pickLocalPath(
                    context,
                    title: '选择影视目录',
                    initialPath: controller.roots.firstOrNull,
                  );
                  if (path != null && context.mounted) {
                    await controller.addRoot(path);
                  }
                },
              ),
              for (final root in controller.roots)
                SettingsActionRow(
                  key: ValueKey(root),
                  title: '移除目录',
                  icon: Icons.folder_off_outlined,
                  detail: root,
                  onPressed: () => _confirmRemoveRoot(context, root),
                ),
              if (controller.error case final String error)
                MessageBanner(
                  icon: Icons.error_outline,
                  message: error,
                  onClose: controller.clearError,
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
      ),
    ),
  );

  Future<void> _confirmRemoveRoot(BuildContext context, String root) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('移除影视目录？'),
        content: Text(root),
        actions: [
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('移除'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await controller.removeRoot(root);
    }
  }

  Future<void> _manageGames(
    BuildContext context,
    GameLibraryController games,
  ) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('管理游戏'),
      scrollable: true,
      content: SizedBox(
        width: 560,
        child: GameSetupList(games: games, proxy: settings.tmdbProxy),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('完成'),
        ),
      ],
    ),
  );
}

class _ScraperTab extends StatelessWidget {
  const _ScraperTab({
    required this.controller,
    required this.settings,
    required this.games,
  });

  final LibraryController controller;
  final SettingsController settings;
  final GameLibraryController? games;

  @override
  Widget build(BuildContext context) {
    final games = this.games;
    return _SettingsRows(
      children: [
        _SettingsGroup(
          title: '资料来源',
          children: [
            SettingsActionRow(
              autofocus: true,
              title: '影视资料 · TMDB',
              icon: Icons.movie_outlined,
              detail: settings.hasTmdbToken ? '已设置访问令牌' : '未设置访问令牌',
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => _ConnectionFieldDialog(settings: settings),
              ),
            ),
            if (games != null)
              SettingsActionRow(
                title: '游戏资料 · RAWG',
                icon: Icons.sports_esports_outlined,
                detail: games.preferences.rawgApiKey.isEmpty
                    ? '未设置 API Key'
                    : '已设置 API Key',
                onPressed: games.playing
                    ? null
                    : () => showDialog<void>(
                        context: context,
                        builder: (_) => RawgApiKeyDialog(
                          games: games,
                          proxy: settings.tmdbProxy,
                        ),
                      ),
              ),
            SettingsActionRow(
              title: '资料匹配代理',
              icon: Icons.settings_ethernet,
              detail: settings.tmdbProxy.isEmpty
                  ? '使用环境变量或直连'
                  : settings.tmdbProxy,
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) =>
                    _ConnectionFieldDialog(settings: settings, editProxy: true),
              ),
            ),
            SettingsActionRow(
              title: '批量匹配影视资料',
              icon: Icons.cloud_sync_outlined,
              detail: controller.metadataBatchRunning
                  ? '正在匹配 ${controller.metadataBatchDone} / ${controller.metadataBatchTotal}'
                  : '匹配尚未获取资料的电影和剧集',
              onPressed:
                  controller.metadataBatchRunning || controller.items.isEmpty
                  ? null
                  : controller.matchAllTmdb,
            ),
            if (controller.metadataBatchRunning)
              LinearProgressIndicator(
                value: controller.metadataBatchTotal == 0
                    ? null
                    : controller.metadataBatchDone /
                          controller.metadataBatchTotal,
              ),
          ],
        ),
      ],
    );
  }
}

class _ConnectionFieldDialog extends StatefulWidget {
  const _ConnectionFieldDialog({
    required this.settings,
    this.editProxy = false,
  });

  final bool editProxy;

  final SettingsController settings;

  @override
  State<_ConnectionFieldDialog> createState() => _ConnectionFieldDialogState();
}

class _ConnectionFieldDialogState extends State<_ConnectionFieldDialog> {
  late final _value = TextEditingController(
    text: widget.editProxy
        ? widget.settings.tmdbProxy
        : widget.settings.tmdbAccessToken,
  );
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) {
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.settings.saveTmdbConnection(
        accessToken: widget.editProxy
            ? widget.settings.tmdbAccessToken
            : _value.text,
        proxy: widget.editProxy ? _value.text : widget.settings.tmdbProxy,
      );
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context);
      }
    } catch (error) {
      if (mounted) {
        setState(() => _error = '保存设置失败：$error');
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.editProxy ? '资料匹配代理' : '影视资料 · TMDB'),
    scrollable: true,
    content: SizedBox(
      width: 460,
      child: TextField(
        autofocus: true,
        enabled: !_saving,
        controller: _value,
        obscureText: !widget.editProxy,
        decoration: InputDecoration(
          labelText: widget.editProxy ? '代理地址（可选）' : 'TMDB API 读取令牌',
          helperText: widget.editProxy
              ? 'TMDB 和 RAWG 共用。留空时读取代理环境变量，未设置则直连。'
              : null,
          hintText: widget.editProxy ? '127.0.0.1:7890' : null,
          errorText: _error,
        ),
        onSubmitted: (_) => _save(),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(onPressed: _saving ? null : _save, child: const Text('保存')),
    ],
  );
}

class _PlaybackTab extends StatelessWidget {
  const _PlaybackTab({
    required this.controller,
    required this.settings,
    required this.games,
  });

  final LibraryController controller;
  final SettingsController settings;
  final GameLibraryController? games;

  @override
  Widget build(BuildContext context) {
    final games = this.games;
    return _SettingsRows(
      children: [
        _SettingsGroup(
          title: '家庭时长',
          children: [
            SettingsActionRow(
              autofocus: true,
              title: '默认影视观看限制',
              icon: Icons.timer_outlined,
              detail:
                  '单次 ${settings.watchLimitMinutes} 分钟 · 休息 ${settings.breakMinutes} 分钟',
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => _ScreenTimeDialog(settings: settings),
              ),
            ),
            SettingsActionRow(
              title: '今日影视观看次数',
              icon: Icons.today_outlined,
              detail:
                  '${settings.todayViewingCount}/${settings.todayDailyWatchLimit}'
                  ' · ${settings.todayDayTypeLabel}'
                  '${settings.hasTodayTemporaryWatchLimit ? ' · 临时' : ''}'
                  ' · 本轮已看 ${formatDuration(settings.currentViewingElapsed)}',
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => _TodayWatchLimitDialog(settings: settings),
              ),
            ),
            if (games != null) GamePolicyControls(games: games),
            SettingsActionRow(
              title: '家长密码',
              icon: Icons.lock_outline,
              detail: settings.hasManagementPassword ? '已设置' : '未设置',
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => _ManagementPasswordDialog(settings: settings),
              ),
            ),
          ],
        ),
        _SettingsGroup(
          title: '影视播放',
          children: [
            _ChoiceRow(
              title: '默认字幕',
              icon: Icons.subtitles_outlined,
              value: settings.subtitlePreference,
              choices: const {
                'zh-hans': '简体中文优先',
                'zh-hant': '繁体中文优先',
                'en': '英文优先',
                'off': '默认关闭字幕',
              },
              onChanged: (value) =>
                  settings.savePlaybackPreferences(subtitlePreference: value),
            ),
            _ChoiceRow(
              title: '默认音轨',
              icon: Icons.graphic_eq,
              value: settings.audioPreference,
              choices: const {'zh': '中文优先', 'ja': '日语优先', 'en': '英语优先'},
              onChanged: (value) =>
                  settings.savePlaybackPreferences(audioPreference: value),
            ),
            _SettingsInfoRow(
              title: '播放记录',
              icon: Icons.history,
              detail:
                  '${controller.continueWatchingItems.length} 个视频可继续观看 · 自动播放下一集',
            ),
          ],
        ),
      ],
    );
  }
}

class _GachaPacksSettingsCard extends StatelessWidget {
  const _GachaPacksSettingsCard({required this.packs});

  final GachaPacksController packs;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: packs,
      builder: (context, _) {
        final library = packs.library;
        return _SettingsGroup(
          title: '抽卡卡包',
          children: [
            if (packs.error case final String error) ...[
              MessageBanner(
                icon: Icons.error_outline,
                message: error,
                onClose: packs.clearError,
              ),
            ],
            SettingsActionRow(
              title: '导入卡包',
              detail: packs.loading
                  ? '正在读取卡包…'
                  : packs.importing
                  ? '正在导入卡包…'
                  : '选择带有卡片清单和图片的 ZIP 文件',
              icon: Icons.file_upload_outlined,
              onPressed: packs.loading || packs.importing
                  ? null
                  : () async {
                      final path = await pickLocalPath(
                        context,
                        title: '选择抽卡卡包',
                        extensions: const {'.zip'},
                      );
                      if (path != null && context.mounted) {
                        await packs.importZip(path);
                      }
                    },
            ),
            for (final pack in library.installed)
              _SettingsInfoRow(
                title: pack.name,
                detail: '版本 ${pack.version} · ${pack.cards.length} 张',
                icon: Icons.style_outlined,
              ),
            if (library.unreadableCount > 0)
              MessageBanner(
                icon: Icons.warning_amber,
                message: '有 ${library.unreadableCount} 个卡包版本无法读取。',
              ),
          ],
        );
      },
    );
  }
}

class _GachaDrawsSettingsCard extends StatefulWidget {
  const _GachaDrawsSettingsCard({required this.settings});

  final SettingsController settings;

  @override
  State<_GachaDrawsSettingsCard> createState() =>
      _GachaDrawsSettingsCardState();
}

class _GachaDrawsSettingsCardState extends State<_GachaDrawsSettingsCard> {
  late Future<GachaSnapshot> _snapshotFuture = _loadSnapshot();

  Future<GachaSnapshot> _loadSnapshot() {
    return Future.microtask(() {
      final store = GachaStore();
      try {
        return store.load();
      } finally {
        store.dispose();
      }
    });
  }

  Future<void> _addDraws() async {
    await showDialog<void>(
      context: context,
      builder: (_) => _AddGachaDrawsDialog(settings: widget.settings),
    );
    if (mounted) {
      setState(() => _snapshotFuture = _loadSnapshot());
    }
  }

  @override
  Widget build(BuildContext context) {
    return _SettingsGroup(
      title: '抽卡次数',
      children: [
        FutureBuilder<GachaSnapshot>(
          future: _snapshotFuture,
          builder: (context, snapshot) {
            final bonusDraws = snapshot.data?.bonusDraws ?? 0;
            return SettingsActionRow(
              onPressed: _addDraws,
              icon: Icons.add_card_outlined,
              title: '增加抽卡次数',
              detail: '额外次数 $bonusDraws 次 · 每天免费抽一张',
            );
          },
        ),
      ],
    );
  }
}

class _ManagementPasswordDialog extends StatefulWidget {
  const _ManagementPasswordDialog({required this.settings});

  final SettingsController settings;

  @override
  State<_ManagementPasswordDialog> createState() =>
      _ManagementPasswordDialogState();
}

class _ManagementPasswordDialogState extends State<_ManagementPasswordDialog> {
  final _passwordController = TextEditingController();
  final _newPasswordController = TextEditingController();

  @override
  void dispose() {
    _passwordController.dispose();
    _newPasswordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.settings;
    return AlertDialog(
      title: Text(settings.hasManagementPassword ? '修改家长密码' : '设置家长密码'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (settings.hasManagementPassword &&
                !settings.settingsUnlocked) ...[
              TextField(
                controller: _passwordController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: '当前家长密码',
                  prefixIcon: Icon(Icons.lock_outline),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            TextField(
              controller: _newPasswordController,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: '新家长密码',
                prefixIcon: Icon(Icons.password_outlined),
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
        FilledButton(
          onPressed: () async {
            final saved = await settings.saveManagementPassword(
              password: _passwordController.text,
              newPassword: _newPasswordController.text,
            );
            if (saved && context.mounted) {
              Navigator.of(context).pop();
            }
          },
          child: const Text('保存'),
        ),
      ],
    );
  }
}

class _AddGachaDrawsDialog extends StatefulWidget {
  const _AddGachaDrawsDialog({required this.settings});

  final SettingsController settings;

  @override
  State<_AddGachaDrawsDialog> createState() => _AddGachaDrawsDialogState();
}

class _AddGachaDrawsDialogState extends State<_AddGachaDrawsDialog> {
  final _countController = TextEditingController(text: '1');
  final _passwordController = TextEditingController();

  @override
  void dispose() {
    _countController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('增加抽卡次数'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _countController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: '增加次数',
                prefixIcon: Icon(Icons.confirmation_num_outlined),
              ),
            ),
            if (!widget.settings.settingsUnlocked) ...[
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _passwordController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: '家长密码',
                  prefixIcon: Icon(Icons.lock_outline),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () {
            final count = int.tryParse(_countController.text.trim()) ?? 0;
            if (count <= 0) {
              widget.settings.clearError();
              return;
            }
            if (!widget.settings.settingsUnlocked &&
                !widget.settings.verifyManagementPassword(
                  _passwordController.text,
                )) {
              return;
            }
            final store = GachaStore();
            try {
              store.addBonusDraws(count.clamp(1, 999));
            } finally {
              store.dispose();
            }
            if (context.mounted) {
              Navigator.of(context).pop();
            }
          },
          child: const Text('确认增加'),
        ),
      ],
    );
  }
}

class _TodayWatchLimitDialog extends StatefulWidget {
  const _TodayWatchLimitDialog({required this.settings});

  final SettingsController settings;

  @override
  State<_TodayWatchLimitDialog> createState() => _TodayWatchLimitDialogState();
}

class _TodayWatchLimitDialogState extends State<_TodayWatchLimitDialog> {
  late final TextEditingController _countController;
  final _passwordController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _countController = TextEditingController(
      text:
          (widget.settings.todayTemporaryWatchLimit ??
                  widget.settings.todayDailyWatchLimit)
              .toString(),
    );
  }

  @override
  void dispose() {
    _countController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _save(int? watchLimit) async {
    final saved = await widget.settings.saveTodayTemporaryWatchLimit(
      watchLimit: watchLimit,
      password: _passwordController.text,
    );
    if (saved && mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.settings;
    return AlertDialog(
      title: const Text('设置今日临时次数'),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '只影响今天；明天自动恢复默认值。今日已完成 ${settings.todayViewingCount} 次。',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _countController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: '今天允许的总次数',
                prefixIcon: Icon(Icons.today_outlined),
              ),
            ),
            if (!settings.settingsUnlocked) ...[
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _passwordController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: '家长密码',
                  prefixIcon: Icon(Icons.lock_outline),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        if (settings.hasTodayTemporaryWatchLimit)
          TextButton(onPressed: () => _save(null), child: const Text('恢复默认')),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () {
            final count = int.tryParse(_countController.text.trim());
            if (count == null || count < 0) {
              return;
            }
            _save(count);
          },
          child: const Text('保存今日次数'),
        ),
      ],
    );
  }
}

class _ScreenTimeDialog extends StatefulWidget {
  const _ScreenTimeDialog({required this.settings});

  final SettingsController settings;

  @override
  State<_ScreenTimeDialog> createState() => _ScreenTimeDialogState();
}

class _ScreenTimeDialogState extends State<_ScreenTimeDialog> {
  late final TextEditingController _watchController;
  late final TextEditingController _breakController;
  late final TextEditingController _workdayCountController;
  late final TextEditingController _restDayCountController;
  final _passwordController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _watchController = TextEditingController(
      text: widget.settings.watchLimitMinutes.toString(),
    );
    _breakController = TextEditingController(
      text: widget.settings.breakMinutes.toString(),
    );
    _workdayCountController = TextEditingController(
      text: widget.settings.workdayDailyWatchLimit.toString(),
    );
    _restDayCountController = TextEditingController(
      text: widget.settings.restDayDailyWatchLimit.toString(),
    );
  }

  @override
  void dispose() {
    _watchController.dispose();
    _breakController.dispose();
    _workdayCountController.dispose();
    _restDayCountController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('默认影视观看限制'),
      scrollable: true,
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _watchController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: '单次观看时长（分钟）',
                prefixIcon: Icon(Icons.timer_outlined),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _breakController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: '休息时长（分钟）',
                prefixIcon: Icon(Icons.self_improvement),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _workdayCountController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: '工作日/补班次数',
                prefixIcon: Icon(Icons.work_outline),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _restDayCountController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: '周末/节假日次数',
                prefixIcon: Icon(Icons.weekend_outlined),
              ),
            ),
            if (!widget.settings.settingsUnlocked) ...[
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _passwordController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: '家长密码',
                  prefixIcon: Icon(Icons.lock_outline),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () async {
            final saved = await widget.settings.saveScreenTimeLimits(
              watchLimitMinutes:
                  int.tryParse(_watchController.text.trim()) ?? 45,
              breakMinutes: int.tryParse(_breakController.text.trim()) ?? 10,
              workdayDailyWatchLimit:
                  int.tryParse(_workdayCountController.text.trim()) ?? 1,
              restDayDailyWatchLimit:
                  int.tryParse(_restDayCountController.text.trim()) ?? 3,
              password: _passwordController.text,
            );
            if (saved && context.mounted) {
              Navigator.of(context).pop();
            }
          },
          child: const Text('保存'),
        ),
      ],
    );
  }
}

class _AppearanceTab extends StatelessWidget {
  const _AppearanceTab({required this.settings});

  final SettingsController settings;

  @override
  Widget build(BuildContext context) => _SettingsRows(
    children: [
      _SettingsGroup(
        title: '主题与背景',
        children: [
          _ChoiceRow(
            title: '外观模式',
            icon: Icons.brightness_6_outlined,
            value: settings.themeMode,
            choices: const {'dark': '深色', 'light': '浅色', 'system': '跟随系统'},
            onChanged: settings.saveThemeMode,
          ),
          SettingsActionRow(
            title: '选择本地壁纸',
            icon: Icons.wallpaper_outlined,
            detail: settings.backgroundImagePath.isEmpty
                ? '正在使用默认背景'
                : settings.backgroundImagePath,
            onPressed: () async {
              final path = await pickLocalPath(
                context,
                title: '选择背景图片',
                initialPath: settings.backgroundImagePath,
                extensions: const {
                  '.png',
                  '.jpg',
                  '.jpeg',
                  '.webp',
                  '.bmp',
                  '.gif',
                },
              );
              if (path != null && context.mounted) {
                await settings.saveBackgroundImage(path);
              }
            },
          ),
          if (settings.backgroundImagePath.isNotEmpty)
            SettingsActionRow(
              title: '恢复默认背景',
              icon: Icons.restore_outlined,
              onPressed: settings.clearBackgroundImage,
            ),
        ],
      ),
      _SettingsGroup(
        title: '顶部导航',
        children: [
          for (final section in AppSection.values.where(
            (section) => section.canHide,
          ))
            SwitchListTile(
              title: Text('显示${section.title}'),
              value: settings.isSectionVisible(section),
              onChanged: (visible) =>
                  settings.setSectionVisible(section, visible),
            ),
          const _SettingsInfoRow(
            title: '首页和设置',
            icon: Icons.home_outlined,
            detail: '固定显示',
          ),
        ],
      ),
    ],
  );
}

class _SystemTab extends StatefulWidget {
  const _SystemTab({required this.settings, this.games});

  final SettingsController settings;
  final GameLibraryController? games;

  @override
  State<_SystemTab> createState() => _SystemTabState();
}

class _SystemTabState extends State<_SystemTab> {
  late final Future<String> _applicationVersion = _loadApplicationVersion();

  static Future<String> _loadApplicationVersion() async {
    try {
      return (await PackageInfo.fromPlatform()).version;
    } catch (_) {
      return '未知';
    }
  }

  @override
  Widget build(BuildContext context) {
    final games = widget.games;
    final startupSupported = PlatformServices.instance.startup.isSupported;
    return _SettingsRows(
      children: [
        if (startupSupported || games != null)
          _SettingsGroup(
            title: '启动',
            children: [
              if (startupSupported)
                SwitchListTile(
                  secondary: const Icon(Icons.rocket_launch_outlined),
                  title: const Text('登录 Windows 时启动 MovieHub'),
                  value: widget.settings.launchAtStartup,
                  onChanged: widget.settings.setLaunchAtStartup,
                ),
              if (games != null)
                SwitchListTile(
                  secondary: const Icon(Icons.sports_esports_outlined),
                  title: const Text('启动时打开游戏页'),
                  value: games.preferences.openGames,
                  onChanged: games.playing
                      ? null
                      : (value) => games.savePreferences(
                          games.preferences.copyWith(openGames: value),
                        ),
                ),
            ],
          ),
        _SettingsGroup(
          title: '应用信息',
          children: [
            _SettingsInfoRow(
              title: '本机数据位置',
              icon: Icons.folder_outlined,
              detail: PlatformServices.instance.paths.appDataDirectory.path,
            ),
            FutureBuilder<String>(
              future: _applicationVersion,
              builder: (context, snapshot) => SettingsActionRow(
                title: '关于 MovieHub',
                icon: Icons.info_outline,
                detail: '版本 ${snapshot.data ?? '读取中'}',
                onPressed: () async {
                  final version = await _applicationVersion;
                  if (context.mounted) {
                    showAboutDialog(
                      context: context,
                      applicationName: 'MovieHub',
                      applicationVersion: version,
                    );
                  }
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SettingsRows extends StatelessWidget {
  const _SettingsRows({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
    child: Column(
      key: const ValueKey('settings-single-column'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, child) in children.indexed) ...[
          if (index > 0) const SizedBox(height: AppSpacing.lg),
          child,
        ],
      ],
    ),
  );
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.sm,
            AppSpacing.xs,
            AppSpacing.sm,
            AppSpacing.sm,
          ),
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: tokens.textPrimary,
            ),
          ),
        ),
        Material(
          color: tokens.surface,
          elevation: 2,
          shadowColor: tokens.accent.withValues(alpha: 0.12),
          shape: RoundedRectangleBorder(
            borderRadius: const BorderRadius.all(Radius.circular(AppRadius.lg)),
            side: BorderSide(color: tokens.cardBorder, width: 1.5),
          ),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xs + 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ],
    );
  }
}

class _SettingsInfoRow extends StatelessWidget {
  const _SettingsInfoRow({
    required this.title,
    required this.icon,
    required this.detail,
  });

  final String title;
  final IconData icon;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      leading: Container(
        width: 38,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: tokens.surfaceVariant,
          borderRadius: const BorderRadius.all(Radius.circular(AppRadius.sm)),
        ),
        child: Icon(icon, size: 20, color: tokens.textSecondary),
      ),
      title: Text(title),
      subtitle: Text(detail),
    );
  }
}

class _ChoiceRow extends StatelessWidget {
  const _ChoiceRow({
    required this.title,
    required this.icon,
    required this.value,
    required this.choices,
    required this.onChanged,
  });

  final String title;
  final IconData icon;
  final String value;
  final Map<String, String> choices;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => SettingsActionRow(
    title: title,
    icon: icon,
    detail: choices[value],
    onPressed: () async {
      final selected = await showDialog<String>(
        context: context,
        builder: (context) => SimpleDialog(
          title: Text(title),
          children: [
            for (final choice in choices.entries)
              SettingsActionRow(
                title: choice.value,
                icon: choice.key == value ? Icons.check : Icons.circle_outlined,
                autofocus: choice.key == value,
                onPressed: () => Navigator.pop(context, choice.key),
              ),
          ],
        ),
      );
      if (selected != null && selected != value && context.mounted) {
        onChanged(selected);
      }
    },
  );
}
