import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../app/app_section.dart';
import '../../app/library_search.dart';
import '../../core/games/local_game.dart';
import '../../core/tmdb/tmdb_client.dart';
import '../../theme/app_assets.dart';
import '../../theme/app_tokens.dart';
import '../games/game_card.dart';
import '../games/rawg_attribution.dart';
import 'block_asset.dart';
import 'cached_tmdb_image.dart';
import 'gamepad_actions.dart';

class ImmersiveTopNav extends StatefulWidget {
  const ImmersiveTopNav({
    super.key,
    required this.selected,
    required this.onSelected,
    required this.searchResults,
    required this.onSearch,
    required this.onOpenResult,
    this.sections = AppSection.values,
  });

  final AppSection selected;
  final ValueChanged<AppSection> onSelected;
  final List<LibrarySearchResult> searchResults;
  final ValueChanged<String> onSearch;
  final ValueChanged<LibrarySearchResult> onOpenResult;
  final List<AppSection> sections;

  @override
  State<ImmersiveTopNav> createState() => _ImmersiveTopNavState();
}

class _ImmersiveTopNavState extends State<ImmersiveTopNav> {
  final _searchController = TextEditingController();
  final _searchFocusNode = FocusNode();
  final _searchButtonFocus = FocusNode();
  final _firstResultFocus = FocusNode();
  var _searching = false;
  var _submitted = false;

  @override
  void didUpdateWidget(covariant ImmersiveTopNav oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selected != oldWidget.selected && _searching) {
      _searching = false;
      _submitted = false;
      _searchController.clear();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    _searchButtonFocus.dispose();
    _firstResultFocus.dispose();
    super.dispose();
  }

  void _openSearch() {
    if (_searching) {
      return;
    }
    setState(() {
      _searching = true;
      _submitted = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _searchFocusNode.requestFocus();
      }
    });
  }

  void _closeSearch({bool restoreFocus = true}) {
    _searchFocusNode.unfocus();
    _searchController.clear();
    widget.onSearch('');
    setState(() {
      _searching = false;
      _submitted = false;
    });
    if (restoreFocus) {
      _searchButtonFocus.requestFocus();
    }
  }

  void _submitSearch() {
    final query = _searchController.text.trim();
    if (query.isEmpty) {
      return;
    }
    setState(() => _submitted = true);
    widget.onSearch(query);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _searching && widget.searchResults.isNotEmpty) {
        _firstResultFocus.requestFocus();
        if (_firstResultFocus.context case final BuildContext resultContext) {
          Scrollable.ensureVisible(resultContext);
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.escape): DismissIntent(),
        SingleActivator(LogicalKeyboardKey.goBack): DismissIntent(),
        SingleActivator(LogicalKeyboardKey.browserBack): DismissIntent(),
        SingleActivator(LogicalKeyboardKey.keyK, control: true):
            _OpenSearchIntent(),
      },
      child: Actions(
        actions: {
          if (_searching)
            GamepadBackIntent: CallbackAction<GamepadBackIntent>(
              onInvoke: (_) {
                _closeSearch();
                return null;
              },
            ),
          DismissIntent: CallbackAction<DismissIntent>(
            onInvoke: (_) {
              if (_searching) {
                _closeSearch();
              }
              return null;
            },
          ),
          _OpenSearchIntent: CallbackAction<_OpenSearchIntent>(
            onInvoke: (_) {
              _openSearch();
              return null;
            },
          ),
        },
        child: LayoutBuilder(
          builder: (context, constraints) {
            final maxWidth = math.max(0.0, constraints.maxWidth);
            final searchWidth = math.min(maxWidth, 980.0);
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedSize(
                  duration: const Duration(milliseconds: 320),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: _searching ? searchWidth : maxWidth,
                    ),
                    child: SizedBox(
                      height: 64,
                      width: _searching ? searchWidth : null,
                      child: _GlassSurface(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 260),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          transitionBuilder: (child, animation) {
                            return FadeTransition(
                              opacity: animation,
                              child: SizeTransition(
                                sizeFactor: animation,
                                axis: Axis.horizontal,
                                alignment: Alignment.centerLeft,
                                child: child,
                              ),
                            );
                          },
                          child: _searching
                              ? SizedBox(
                                  key: const ValueKey('search'),
                                  width: searchWidth,
                                  child: _SearchBar(
                                    controller: _searchController,
                                    focusNode: _searchFocusNode,
                                    onBack: _closeSearch,
                                    onSubmit: _submitSearch,
                                  ),
                                )
                              : _NavigationBar(
                                  key: const ValueKey('navigation'),
                                  selected: widget.selected,
                                  sections: widget.sections,
                                  onSearch: _openSearch,
                                  searchButtonFocus: _searchButtonFocus,
                                  onSelected: widget.onSelected,
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: _searching && _submitted
                      ? Padding(
                          key: const ValueKey('results'),
                          padding: const EdgeInsets.only(top: AppSpacing.sm),
                          child: SizedBox(
                            width: searchWidth,
                            child: _SearchResults(
                              results: widget.searchResults,
                              firstResultFocus: _firstResultFocus,
                              onOpen: (result) {
                                _closeSearch(restoreFocus: false);
                                widget.onOpenResult(result);
                              },
                            ),
                          ),
                        )
                      : const SizedBox.shrink(key: ValueKey('no-results')),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _OpenSearchIntent extends Intent {
  const _OpenSearchIntent();
}

class _GlassSurface extends StatelessWidget {
  const _GlassSurface({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ClipRRect(
      borderRadius: const BorderRadius.all(Radius.circular(AppRadius.xl)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.surface.withValues(alpha: isDark ? 0.84 : 0.88),
            borderRadius: const BorderRadius.all(Radius.circular(AppRadius.xl)),
            border: Border.all(
              color: isDark
                  ? tokens.brickHighlight.withValues(alpha: 0.14)
                  : tokens.cardBorder,
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: tokens.hardShadow.withValues(alpha: isDark ? 0.42 : 0.16),
                blurRadius: 16,
                offset: const Offset(0, 8),
              ),
              BoxShadow(
                color: tokens.accent.withValues(alpha: isDark ? 0.16 : 0.10),
                blurRadius: 24,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 1.5,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          tokens.brickHighlight.withValues(alpha: 0.0),
                          tokens.brickHighlight.withValues(
                            alpha: isDark ? 0.28 : 0.72,
                          ),
                          tokens.brickHighlight.withValues(alpha: 0.0),
                        ],
                        stops: const [0.06, 0.5, 0.94],
                      ),
                    ),
                  ),
                ),
              ),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

class _NavigationBar extends StatelessWidget {
  const _NavigationBar({
    super.key,
    required this.selected,
    required this.sections,
    required this.onSearch,
    required this.searchButtonFocus,
    required this.onSelected,
  });

  final AppSection selected;
  final List<AppSection> sections;
  final VoidCallback onSearch;
  final FocusNode searchButtonFocus;
  final ValueChanged<AppSection> onSelected;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 36,
              child: SvgPicture.asset(AppAssets.brickStuds, height: 24),
            ),
            const _MovieHubWordmark(),
            const SizedBox(width: AppSpacing.sm),
            IconButton(
              focusNode: searchButtonFocus,
              tooltip: '搜索（Ctrl+K）',
              onPressed: onSearch,
              icon: BlockIcon(
                AppAssets.search,
                size: 22,
                color: tokens.textPrimary,
              ),
            ),
            Container(
              width: 1,
              height: 24,
              margin: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
              color: tokens.cardBorder,
            ),
            for (final section in sections)
              Padding(
                key: ValueKey(section),
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: _NavigationItem(
                  section: section,
                  selected: section == selected,
                  onPressed: () => onSelected(section),
                ),
              ),
            SizedBox(
              width: 36,
              child: SvgPicture.asset(AppAssets.brickStuds, height: 24),
            ),
          ],
        ),
      ),
    );
  }
}

class _MovieHubWordmark extends StatelessWidget {
  const _MovieHubWordmark();

  static const _letters = 'MOVIEHUB';

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    const sections = [
      AppSection.home,
      AppSection.anime,
      AppSection.movies,
      AppSection.tv,
      AppSection.gacha,
      AppSection.favorites,
      AppSection.settings,
    ];
    final shadow = Shadow(
      color: tokens.hardShadow.withValues(alpha: 0.35),
      offset: const Offset(1, 1),
    );
    return Text.rich(
      key: const ValueKey('moviehub-wordmark'),
      TextSpan(
        children: [
          for (var index = 0; index < _letters.length; index++)
            TextSpan(
              text: _letters[index],
              style: TextStyle(
                color: sections[index % sections.length].color,
                shadows: [shadow],
              ),
            ),
        ],
      ),
      style: const TextStyle(
        fontFamily: AppFonts.pixelLatin,
        fontSize: 10,
        height: 1,
      ),
    );
  }
}

class _NavigationItem extends StatefulWidget {
  const _NavigationItem({
    required this.section,
    required this.selected,
    required this.onPressed,
  });

  final AppSection section;
  final bool selected;
  final VoidCallback onPressed;

  @override
  State<_NavigationItem> createState() => _NavigationItemState();
}

class _NavigationItemState extends State<_NavigationItem> {
  final _focusNode = FocusNode();
  var _focused = false;
  var _hovered = false;
  var _pressed = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_handleFocus);
    if (widget.selected) {
      _reveal();
    }
  }

  @override
  void didUpdateWidget(covariant _NavigationItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selected && !oldWidget.selected) {
      _reveal();
    }
  }

  void _handleFocus() {
    if (_focused == _focusNode.hasFocus) {
      return;
    }
    setState(() => _focused = _focusNode.hasFocus);
    if (_focusNode.hasFocus) {
      _reveal();
    }
  }

  void _reveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        Scrollable.ensureVisible(
          context,
          alignment: 0.5,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  void dispose() {
    _focusNode
      ..removeListener(_handleFocus)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final sectionColor = widget.section.color;
    // 规范 §9.3：默认态 = 深灰文字 + 彩色小图标；选中态 = 彩色积木底 +
    // 高对比前景（积木黄/天空青等浅底自动切换深色文字）。
    final foreground = widget.selected
        ? widget.section.foreground
        : tokens.textPrimary;
    final iconColor = widget.selected
        ? widget.section.foreground
        : sectionColor;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) {
        setState(() {
          _hovered = false;
          _pressed = false;
        });
      },
      child: Listener(
        onPointerDown: (_) => setState(() => _pressed = true),
        onPointerUp: (_) => setState(() => _pressed = false),
        onPointerCancel: (_) => setState(() => _pressed = false),
        child: AnimatedScale(
          scale: _pressed
              ? 0.96
              : _focused
              ? 1.05
              : _hovered
              ? 1.02
              : 1,
          duration: AppDurations.hover,
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: AppDurations.hover,
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.all(
                Radius.circular(AppRadius.md),
              ),
              boxShadow: widget.selected || _focused
                  ? [
                      BoxShadow(
                        color: sectionColor.withValues(
                          alpha: _focused ? 0.45 : 0.30,
                        ),
                        blurRadius: _focused ? 16 : 12,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : const [],
            ),
            child: TextButton.icon(
              focusNode: _focusNode,
              onPressed: widget.onPressed,
              style:
                  TextButton.styleFrom(
                    foregroundColor: foreground,
                    backgroundColor: widget.selected
                        ? sectionColor
                        : _focused || _hovered
                        ? sectionColor.withValues(alpha: 0.15)
                        : tokens.surface.withValues(alpha: 0),
                    elevation: 0,
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.all(
                        Radius.circular(AppRadius.md),
                      ),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm + 2,
                      vertical: AppSpacing.sm,
                    ),
                  ).copyWith(
                    overlayColor: WidgetStateProperty.resolveWith((states) {
                      if (states.contains(WidgetState.pressed)) {
                        return tokens.brickHighlight.withValues(alpha: 0.2);
                      }
                      if (states.contains(WidgetState.focused) ||
                          states.contains(WidgetState.hovered)) {
                        return tokens.brickHighlight.withValues(alpha: 0.1);
                      }
                      return tokens.surface.withValues(alpha: 0);
                    }),
                    side: WidgetStatePropertyAll(
                      BorderSide(
                        color: _focused
                            ? tokens.brickHighlight
                            : widget.selected
                            ? sectionColor
                            : tokens.surface.withValues(alpha: 0),
                        width: _focused ? 2.5 : 1.5,
                      ),
                    ),
                  ),
              icon: BlockIcon(
                _sectionAsset(widget.section),
                size: 26,
                color: iconColor,
              ),
              label: Text(
                _navLabel(widget.section),
                style: const TextStyle(
                  fontFamily: AppFonts.pixelLabel,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String _sectionAsset(AppSection section) {
  return switch (section) {
    AppSection.home => AppAssets.home,
    AppSection.games => AppAssets.play,
    AppSection.anime => AppAssets.animation,
    AppSection.movies => AppAssets.movie,
    AppSection.tv => AppAssets.tv,
    AppSection.gacha => AppAssets.draw,
    AppSection.favorites => AppAssets.favorite,
    AppSection.settings => AppAssets.settings,
  };
}

class _SearchBar extends StatelessWidget {
  const _SearchBar({
    required this.controller,
    required this.focusNode,
    required this.onBack,
    required this.onSubmit,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onBack;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      child: Row(
        children: [
          IconButton(
            tooltip: '返回',
            onPressed: onBack,
            icon: BlockIcon(
              AppAssets.back,
              size: 22,
              color: tokens.textPrimary,
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Actions(
              actions: {
                GamepadSubmitIntent: CallbackAction<GamepadSubmitIntent>(
                  onInvoke: (_) {
                    onSubmit();
                    return null;
                  },
                ),
              },
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                style: TextStyle(color: tokens.textPrimary, fontSize: 15),
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => onSubmit(),
                decoration: InputDecoration(
                  hintText: '搜索游戏、电影、剧集或视频文件名',
                  hintStyle: TextStyle(color: tokens.textSecondary),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          FilledButton.icon(
            onPressed: onSubmit,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 42),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md + 2,
                vertical: AppSpacing.sm,
              ),
            ),
            icon: const BlockIcon(
              AppAssets.search,
              size: 18,
              color: Colors.white,
            ),
            label: const Text('确认'),
          ),
        ],
      ),
    );
  }
}

class _SearchResults extends StatelessWidget {
  const _SearchResults({
    required this.results,
    required this.firstResultFocus,
    required this.onOpen,
  });

  final List<LibrarySearchResult> results;
  final FocusNode firstResultFocus;
  final ValueChanged<LibrarySearchResult> onOpen;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.surface.withValues(alpha: 0.97),
        borderRadius: const BorderRadius.all(Radius.circular(AppRadius.lg)),
        border: Border.all(color: tokens.cardBorder, width: 3),
        boxShadow: [
          BoxShadow(
            color: tokens.accent.withValues(alpha: 0.18),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 390),
          child: results.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(AppSpacing.xl),
                  child: Center(child: Text('没有找到匹配内容')),
                )
              : ListView(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  shrinkWrap: true,
                  children: [
                    for (final (index, result) in results.indexed)
                      _SearchResultRow(
                        result: result,
                        focusNode: index == 0 ? firstResultFocus : null,
                        onOpen: () => onOpen(result),
                      ),
                    if (results.any(
                      (result) =>
                          result is GameSearchResult &&
                          result.game.metadata?.source ==
                              GameMetadataSource.rawg,
                    ))
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: RawgAttribution(),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _SearchResultRow extends StatelessWidget {
  const _SearchResultRow({
    required this.result,
    required this.focusNode,
    required this.onOpen,
  });

  final LibrarySearchResult result;
  final FocusNode? focusNode;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final (title, subtitle, artwork) = switch (result) {
      GameSearchResult(:final game) => (
        game.title,
        '游戏',
        GameArtwork(game: game, cacheWidth: 100),
      ),
      MediaSearchResult(:final group) => (
        group.title,
        group.isSeries
            ? '剧集 · ${group.episodes.length} 集'
            : [
                '电影',
                if (group.representative.releaseDate case final date?) date,
              ].join(' · '),
        CachedTmdbImage(
          url: switch (group.representative.posterPath) {
            final String path when path.isNotEmpty => TmdbClient.posterUrl(
              path,
            ),
            _ => null,
          },
          cacheWidth: 100,
          placeholderIconSize: 20,
        ),
      ),
    };
    final tokens = AppTokens.of(context);
    return ListTile(
      focusNode: focusNode,
      focusColor: tokens.accent.withValues(alpha: 0.22),
      onTap: onOpen,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppRadius.md)),
      ),
      leading: SizedBox(
        width: 42,
        height: 54,
        child: ClipRRect(
          borderRadius: const BorderRadius.all(Radius.circular(AppRadius.sm)),
          child: artwork,
        ),
      ),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right_rounded),
    );
  }
}

String _navLabel(AppSection section) {
  return switch (section) {
    AppSection.anime => '动画',
    AppSection.favorites => '收藏',
    _ => section.title,
  };
}
