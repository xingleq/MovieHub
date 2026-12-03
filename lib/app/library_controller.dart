import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/media/media_group.dart';
import '../core/media/media_item.dart';
import '../core/media/media_library_sqlite_store.dart';
import '../core/media/media_library_store.dart';
import '../core/media/media_scanner.dart';
import '../core/media/sources/media_source.dart';
import '../core/system/platform_services.dart';
import '../core/tmdb/tmdb_client.dart';
import 'settings_controller.dart';

/// Owns the media library data: items, roots, scanning, TMDB matching and
/// playback progress. UI-agnostic: never holds a BuildContext; navigation
/// stays in the widget layer. User preferences live in [SettingsController];
/// this class only reads the TMDB token/proxy from it.
class LibraryController extends ChangeNotifier {
  LibraryController({
    required SettingsController settings,
    MediaLibraryStorage? store,
    MediaScanner? scanner,
    Iterable<MediaSource> mediaSources = const [],
    TmdbClient? tmdbClient,
    Duration? autoScanQuietPeriod,
  }) : _settings = settings,
       _store =
           store ?? MediaLibrarySqliteStore(legacyStore: MediaLibraryStore()),
       _scanner = scanner ?? MediaScanner(),
       _tmdbClient = tmdbClient ?? TmdbClient(),
       _autoScanQuietPeriod =
           autoScanQuietPeriod ?? _defaultAutoScanQuietPeriod,
       _autoScanEnabled = settings.autoScanEnabled {
    _sources = {
      _scanner.source.id: _scanner.source,
      for (final source in mediaSources) source.id: source,
    };
    _settings.addListener(_handleSettingsChanged);
  }

  final SettingsController _settings;
  final MediaLibraryStorage _store;
  final MediaScanner _scanner;
  late final Map<String, MediaSource> _sources;
  final TmdbClient _tmdbClient;

  /// Pause between TMDB matches during a batch run, to stay far away from
  /// the API rate limit.
  static const _batchMatchInterval = Duration(milliseconds: 250);

  /// Quiet period after the last filesystem change before an automatic scan
  /// starts. Copying a large file in fires events the whole way through, so
  /// waiting for silence turns one import into one scan at the end rather
  /// than several mid-copy.
  static const _defaultAutoScanQuietPeriod = Duration(seconds: 5);

  final Duration _autoScanQuietPeriod;
  StreamSubscription<void>? _sourceWatch;
  Timer? _autoScanDebounce;
  bool _autoScanEnabled;

  var _roots = <String>[];
  var _items = <MediaItem>[];
  List<MediaGroup>? _groupsCache;
  List<MediaItem>? _homeShelfCache;
  var _skippedPaths = <String>[];
  var _loading = true;
  var _scanning = false;
  MediaIdentity? _metadataLoadingIdentity;
  var _metadataBatchRunning = false;
  var _metadataBatchDone = 0;
  var _metadataBatchTotal = 0;
  String? _error;
  var _disposed = false;

  List<String> get roots => List.unmodifiable(_roots);
  List<MediaItem> get items => List.unmodifiable(_items);
  List<String> get skippedPaths => List.unmodifiable(_skippedPaths);
  bool get loading => _loading;
  bool get scanning => _scanning;
  MediaIdentity? get metadataLoadingIdentity => _metadataLoadingIdentity;
  bool get metadataBatchRunning => _metadataBatchRunning;
  int get metadataBatchDone => _metadataBatchDone;
  int get metadataBatchTotal => _metadataBatchTotal;
  String? get error => _error;

  /// Wall entries derived from [items]. Cached — grouping is O(n log n) and
  /// every page reads this on rebuild, so it must not recompute per caller.
  List<MediaGroup> get groups => _groupsCache ??= groupMediaItems(_items);

  int get favoriteCount {
    return _items.where((item) => item.favorite).length;
  }

  List<MediaItem> get continueWatchingItems {
    final items =
        _items.where((item) {
          return item.playbackProgress > 0.01 && item.playbackProgress < 0.95;
        }).toList()..sort((a, b) {
          final aDate =
              a.lastPlayedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
          final bDate =
              b.lastPlayedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
          return bDate.compareTo(aDate);
        });

    // Episodes of a series share one home-shelf card across ALL seasons.
    // Use tmdbId for matched series, or seriesTitle for unmatched ones.
    // Items are already newest-first, so the first one retained is always
    // the most recently watched episode.
    final uniqueItems = <String, MediaItem>{};
    for (final item in items) {
      final key = item.isEpisode
          ? (item.tmdbMediaType == 'tv' && item.tmdbId != null
                ? 'series:${item.sourceId}:tmdb:${item.tmdbId}'
                : 'series:${item.sourceId}:${(item.seriesTitle ?? item.title).toLowerCase()}')
          : 'movie:${item.sourceId}:${item.path}';
      uniqueItems.putIfAbsent(key, () => _withGroupArtwork(item));
    }

    return uniqueItems.values.take(12).toList(growable: false);
  }

  MediaItem _withGroupArtwork(MediaItem item) {
    if (!item.isEpisode) {
      return item;
    }
    for (final group in groups) {
      if (!group.contains(item)) {
        continue;
      }
      final rep = group.episodes.firstWhere(
        (episode) =>
            (episode.backdropPath ?? '').isNotEmpty ||
            (episode.posterPath ?? '').isNotEmpty,
        orElse: () => group.representative,
      );
      return item.copyWith(
        tmdbTitle: item.tmdbTitle ?? rep.tmdbTitle,
        overview: item.overview ?? rep.overview,
        posterPath: item.posterPath ?? rep.posterPath,
        backdropPath: item.backdropPath ?? rep.backdropPath,
        releaseDate: item.releaseDate ?? rep.releaseDate,
        voteAverage: item.voteAverage ?? rep.voteAverage,
        tmdbMediaType: item.tmdbMediaType ?? rep.tmdbMediaType,
        genreIds: item.genreIds ?? rep.genreIds,
        genres: item.genres ?? rep.genres,
        directors: item.directors ?? rep.directors,
        cast: item.cast ?? rep.cast,
        runtimeMinutes: item.runtimeMinutes ?? rep.runtimeMinutes,
      );
    }
    return item;
  }

  List<MediaItem> get recentlyAddedItems {
    final sorted = [..._items]..sort((a, b) => b.addedAt.compareTo(a.addedAt));
    return sorted.take(16).toList(growable: false);
  }

  /// The item featured in the home hero banner: prefer something in progress
  /// with a backdrop, then the newest item with a backdrop, then anything.
  MediaItem? get spotlightItem {
    final items = spotlightItems;
    return items.isEmpty ? null : items.first;
  }

  List<MediaItem> get spotlightItems {
    final continueItems = continueWatchingItems;
    final candidates = <MediaItem>[
      ...continueItems,
      ...recentlyAddedItems,
      ..._items,
    ];
    final seen = <MediaIdentity>{};
    final withBackdrop = <MediaItem>[];
    final fallback = <MediaItem>[];
    for (final item in candidates) {
      if (!seen.add(item.identity)) {
        continue;
      }
      if ((item.backdropPath ?? '').isNotEmpty) {
        withBackdrop.add(item);
      } else {
        fallback.add(item);
      }
    }
    return [...withBackdrop, ...fallback].take(3).toList(growable: false);
  }

  /// Home shelf items: merge recent playback with library items. If there's
  /// playback history, insert those items at the front and fill remaining
  /// slots with items from the library; otherwise return the first 8 items.
  List<MediaItem> get homeShelfItems =>
      _homeShelfCache ??= List.unmodifiable(_buildHomeShelfItems());

  List<MediaItem> _buildHomeShelfItems() {
    const maxItems = 8;

    if (_items.isEmpty) {
      return const [];
    }

    // Resolve every file identity to the actual wall group it belongs to.
    // This is intentionally based on [groups], rather than MediaGroup.keyOf
    // per item: an unmatched episode can share a group with a matched sibling
    // whose TMDB id becomes the group's final key.
    final groupKeyByIdentity = <MediaIdentity, String>{
      for (final group in groups)
        for (final identity in group.identities) identity: group.key,
    };
    String groupKeyOf(MediaItem item) =>
        groupKeyByIdentity[item.identity] ??
        'item:${item.sourceId}:${item.path}';

    final result = <MediaItem>[];
    final seenGroupKeys = <String>{};

    void addIfNewGroup(MediaItem item) {
      if (result.length >= maxItems || !seenGroupKeys.add(groupKeyOf(item))) {
        return;
      }
      result.add(item);
    }

    final recentlyPlayed =
        _items.where((item) => item.lastPlayedAt != null).toList()
          ..sort((a, b) => b.lastPlayedAt!.compareTo(a.lastPlayedAt!));
    for (final item in recentlyPlayed) {
      addIfNewGroup(item);
    }
    // Older indexes may contain progress without a playback timestamp.
    for (final item in continueWatchingItems) {
      addIfNewGroup(item);
    }
    for (final item in _items) {
      addIfNewGroup(item);
    }

    return result;
  }

  MediaItem? itemByIdentity(MediaIdentity identity) {
    for (final item in _items) {
      if (item.identity == identity) {
        return item;
      }
    }
    return null;
  }

  /// The episode that follows [item] in its series' season/episode order.
  /// Located by path containment (group keys can differ from the item's own
  /// key for partially matched series); order-based rather than
  /// `episode + 1`, so a missing episode doesn't break auto-play-next.
  MediaItem? nextEpisodeOf(MediaItem item) {
    final episodes = episodesOf(item);
    final index = episodes.indexWhere(
      (episode) => episode.identity == item.identity,
    );
    return index >= 0 && index + 1 < episodes.length
        ? episodes[index + 1]
        : null;
  }

  /// The episode before [item] in its series' ordered episode list.
  MediaItem? previousEpisodeOf(MediaItem item) {
    final episodes = episodesOf(item);
    final index = episodes.indexWhere(
      (episode) => episode.identity == item.identity,
    );
    return index > 0 ? episodes[index - 1] : null;
  }

  List<MediaItem> episodesOf(MediaItem item) {
    if (!item.isEpisode) {
      return const [];
    }
    for (final group in groups) {
      if (group.episodes.any((episode) => episode.identity == item.identity)) {
        return group.episodes;
      }
    }
    return const [];
  }

  @override
  void dispose() {
    _disposed = true;
    _settings.removeListener(_handleSettingsChanged);
    _autoScanDebounce?.cancel();
    unawaited(_sourceWatch?.cancel());
    final store = _store;
    if (store is MediaLibrarySqliteStore) {
      store.dispose();
    }
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (_disposed) {
      return;
    }
    super.notifyListeners();
  }

  void clearError() {
    if (_error == null) {
      return;
    }
    _error = null;
    notifyListeners();
  }

  /// Whether the scanned source can report its own changes — the settings
  /// toggle hides itself when it cannot.
  bool get supportsAutoScan => _scanner.source is WatchableMediaSource;

  /// (Re)subscribes to source change notifications for the current roots.
  /// Called whenever the roots or the preference change.
  ///
  /// Watches only the scanner's source, mirroring [scan]: a change from any
  /// other configured source could not be picked up anyway until the scan
  /// path itself becomes multi-source (see the second-source checklist in
  /// the architecture notes).
  void _restartWatching() {
    _autoScanDebounce?.cancel();
    _autoScanDebounce = null;
    unawaited(_sourceWatch?.cancel());
    _sourceWatch = null;

    if (_disposed || !_autoScanEnabled || _roots.isEmpty) {
      return;
    }
    final source = _scanner.source;
    if (source is! WatchableMediaSource) {
      return;
    }
    _sourceWatch = source.watchRoots(_roots).listen((_) => _scheduleAutoScan());
  }

  void _scheduleAutoScan() {
    _autoScanDebounce?.cancel();
    _autoScanDebounce = Timer(_autoScanQuietPeriod, _runAutoScan);
  }

  void _runAutoScan() {
    if (_disposed || !_autoScanEnabled) {
      return;
    }
    // Never cut in front of work already running, and never compete with a
    // movie for disk and CPU — re-arm instead, so the change is still picked
    // up once things go quiet.
    if (_scanning || _metadataBatchRunning || _settings.playbackActive) {
      _scheduleAutoScan();
      return;
    }
    unawaited(scan());
  }

  /// [SettingsController] notifies once per second while screen time is
  /// counting, so this must stay O(1) and only act on a real change.
  void _handleSettingsChanged() {
    if (_settings.autoScanEnabled == _autoScanEnabled) {
      return;
    }
    _autoScanEnabled = _settings.autoScanEnabled;
    _restartWatching();
  }

  /// Replaces the item list and invalidates every derived cache.
  void _setItems(List<MediaItem> items) {
    _items = items;
    _groupsCache = null;
    _homeShelfCache = null;
  }

  /// Merges [updated] into the item list (matched by source id + path) and persists
  /// exactly those rows.
  Future<void> _applyItemUpdates(List<MediaItem> updated) async {
    if (updated.isEmpty) {
      return;
    }
    final updatedByIdentity = {for (final item in updated) item.identity: item};
    await _store.upsertItems(updated);
    _setItems([
      for (final item in _items) updatedByIdentity[item.identity] ?? item,
    ]);
  }

  Future<void> load() async {
    try {
      final snapshot = await _store.load();
      _roots = snapshot.roots;
      _setItems(snapshot.items);
      _loading = false;
      _restartWatching();
      notifyListeners();
    } catch (error) {
      _error = '读取媒体库失败：$error';
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> addRoot(String path) async {
    if (path.trim().isEmpty || _roots.contains(path)) {
      return;
    }

    final updatedRoots = [..._roots, path];
    await _store.saveRoots(updatedRoots);

    _roots = updatedRoots;
    _restartWatching();
    notifyListeners();
  }

  Future<void> removeRoot(String path) async {
    final updatedRoots = _roots.where((root) => root != path).toList();
    await _store.saveRoots(updatedRoots);

    _roots = updatedRoots;
    _restartWatching();
    notifyListeners();
  }

  Future<void> scan() async {
    if (_roots.isEmpty || _scanning) {
      return;
    }

    _scanning = true;
    _error = null;
    _skippedPaths = [];
    notifyListeners();

    try {
      final result = await _scanner.scanRoots(_roots, existingItems: _items);
      await _store.save(
        MediaLibrarySnapshot(roots: _roots, items: result.items),
      );

      _setItems(result.items);
      _skippedPaths = result.skippedPaths;
      _scanning = false;
      notifyListeners();
    } catch (error) {
      _error = '扫描失败：$error';
      _scanning = false;
      notifyListeners();
    }
  }

  Future<void> openItemLocation(MediaItem item) async {
    try {
      if (!canOpenItemLocation(item)) {
        throw UnsupportedError('当前媒体源不支持打开文件位置。');
      }
      await PlatformServices.instance.shell.revealInFileManager(item.path);
    } catch (error) {
      _error = '打开文件位置失败：$error';
      notifyListeners();
    }
  }

  bool canOpenItemLocation(MediaItem item) {
    return item.sourceId == localMediaSourceId &&
        PlatformServices.instance.shell.canRevealInFileManager;
  }

  /// Where the player opens [item] from: local items play by file path;
  /// future NAS/网盘 sources return streamable URLs. Once more than one
  /// source is configured, this looks the source up by [MediaItem.sourceId].
  String playbackUriOf(MediaItem item) {
    final source = _sources[item.sourceId];
    if (source == null) {
      throw StateError('未配置媒体源：${item.sourceId}');
    }
    return source.playbackUriOf(item.path);
  }

  Future<void> toggleFavorite(MediaItem item) async {
    final current = itemByIdentity(item.identity);
    if (current == null) {
      return;
    }
    await _applyItemUpdates([current.copyWith(favorite: !current.favorite)]);
    notifyListeners();
  }

  Future<void> toggleGroupFavorite(MediaGroup group) async {
    final favorite = !group.anyFavorite;
    await _applyItemUpdates([
      for (final episode in group.episodes)
        if (itemByIdentity(episode.identity) case final current?)
          current.copyWith(favorite: favorite),
    ]);
    notifyListeners();
  }

  Future<void> updateEpisodeInfo(
    MediaItem item, {
    required int seasonNumber,
    required int episodeNumber,
  }) async {
    final current = itemByIdentity(item.identity);
    if (current == null || seasonNumber <= 0 || episodeNumber <= 0) {
      return;
    }
    await _applyItemUpdates([
      current.copyWith(
        seasonNumber: seasonNumber,
        episodeNumber: episodeNumber,
      ),
    ]);
    notifyListeners();
  }

  Future<void> savePlaybackProgress(
    MediaItem item,
    Duration position,
    Duration duration,
  ) async {
    if (duration.inMilliseconds <= 0) {
      return;
    }
    final current = itemByIdentity(item.identity);
    if (current == null) {
      return;
    }

    await _applyItemUpdates([
      current.copyWith(
        playbackPositionMs: position.inMilliseconds,
        playbackDurationMs: duration.inMilliseconds,
        lastPlayedAt: DateTime.now(),
      ),
    ]);
    notifyListeners();
  }

  Future<void> recordPlaybackStarted(MediaItem item) async {
    final current = itemByIdentity(item.identity);
    if (current != null) {
      await _applyItemUpdates([current.copyWith(lastPlayedAt: DateTime.now())]);
      notifyListeners();
    }
  }

  Future<void> matchTmdb(MediaItem item) async {
    await _matchItems(
      identities: {item.identity},
      query: item.title,
      preferTv: false,
      loadingIdentity: item.identity,
    );
  }

  /// Matches one wall entry: a whole series gets a single TMDB lookup whose
  /// result is applied to every episode; a movie matches itself.
  Future<void> matchGroup(MediaGroup group) async {
    final rep = group.representative;
    await _matchItems(
      identities: group.identities.toSet(),
      query: group.isSeries ? (rep.seriesTitle ?? group.title) : rep.title,
      preferTv: group.isSeries,
      loadingIdentity: rep.identity,
    );
  }

  Future<void> _matchItems({
    required Set<MediaIdentity> identities,
    required String query,
    required bool preferTv,
    required MediaIdentity loadingIdentity,
  }) async {
    if (!_settings.hasTmdbToken) {
      _error = '请先在设置中填写 TMDB 令牌。';
      notifyListeners();
      return;
    }

    _metadataLoadingIdentity = loadingIdentity;
    _error = null;
    notifyListeners();

    try {
      final match = await _tmdbClient.searchMovie(
        accessToken: _settings.tmdbAccessToken,
        query: query,
        proxy: _settings.tmdbProxy,
        preferTv: preferTv,
      );

      if (match == null) {
        _metadataLoadingIdentity = null;
        _error = 'TMDB 未找到匹配结果：$query';
        notifyListeners();
        return;
      }

      final details = await _tmdbClient.fetchDetails(
        accessToken: _settings.tmdbAccessToken,
        id: match.id,
        mediaType: match.mediaType,
        proxy: _settings.tmdbProxy,
      );

      await _applyItemUpdates(
        _matchedItems(_items, identities, match, details),
      );
      _metadataLoadingIdentity = null;
      notifyListeners();
    } catch (error) {
      _metadataLoadingIdentity = null;
      _error = 'TMDB 匹配失败：$error';
      notifyListeners();
    }
  }

  /// Manual match chosen from the search dialog — applied to all [identities]
  /// (one movie, or every episode of a series).
  Future<void> applyManualMatch(
    List<MediaIdentity> identities,
    TmdbMovieMatch match, {
    int? seasonNumber,
    int? episodeNumber,
  }) async {
    if (identities.isEmpty) {
      return;
    }
    _metadataLoadingIdentity = identities.first;
    _error = null;
    notifyListeners();

    try {
      final details = await _tmdbClient.fetchDetails(
        accessToken: _settings.tmdbAccessToken,
        id: match.id,
        mediaType: match.mediaType,
        proxy: _settings.tmdbProxy,
      );

      await _applyItemUpdates(
        _matchedItems(
          _items,
          identities.toSet(),
          match,
          details,
          seasonNumber: seasonNumber,
          episodeNumber: episodeNumber,
        ),
      );
    } catch (error) {
      _error = 'TMDB 匹配失败：$error';
    }
    _metadataLoadingIdentity = null;
    notifyListeners();
  }

  /// Candidate list for the manual match dialog. Network errors surface as
  /// the shared error banner and return an empty list.
  Future<List<TmdbMovieMatch>> searchTmdbCandidates(String query) async {
    if (!_settings.hasTmdbToken) {
      _error = '请先在设置中填写 TMDB 令牌。';
      notifyListeners();
      return const [];
    }
    try {
      return await _tmdbClient.searchCandidates(
        accessToken: _settings.tmdbAccessToken,
        query: query,
        proxy: _settings.tmdbProxy,
      );
    } catch (error) {
      _error = 'TMDB 搜索失败：$error';
      notifyListeners();
      return const [];
    }
  }

  Future<List<TmdbSeasonInfo>> fetchTmdbSeasons(TmdbMovieMatch match) async {
    if (!_settings.hasTmdbToken || match.mediaType != 'tv') {
      return const [];
    }
    try {
      return await _tmdbClient.fetchTvSeasons(
        accessToken: _settings.tmdbAccessToken,
        tvId: match.id,
        proxy: _settings.tmdbProxy,
      );
    } catch (error) {
      _error = 'TMDB 读取季信息失败：$error';
      notifyListeners();
      return const [];
    }
  }

  Future<List<TmdbEpisodeInfo>> fetchTmdbEpisodes(
    TmdbMovieMatch match,
    int seasonNumber,
  ) async {
    if (!_settings.hasTmdbToken || match.mediaType != 'tv') {
      return const [];
    }
    try {
      return await _tmdbClient.fetchTvSeasonEpisodes(
        accessToken: _settings.tmdbAccessToken,
        tvId: match.id,
        seasonNumber: seasonNumber,
        proxy: _settings.tmdbProxy,
      );
    } catch (error) {
      _error = 'TMDB 读取分集失败：$error';
      notifyListeners();
      return const [];
    }
  }

  Future<void> matchAllTmdb() async {
    if (_metadataBatchRunning) {
      return;
    }

    if (!_settings.hasTmdbToken) {
      _error = '请先在设置中填写 TMDB 令牌。';
      notifyListeners();
      return;
    }

    final pendingGroups = groups
        .where((group) => group.episodes.any((item) => item.tmdbId == null))
        .toList();
    if (pendingGroups.isEmpty) {
      _error = '没有需要匹配的影片。';
      notifyListeners();
      return;
    }

    _metadataBatchRunning = true;
    _metadataBatchDone = 0;
    _metadataBatchTotal = pendingGroups.length;
    _metadataLoadingIdentity = null;
    _error = null;
    notifyListeners();

    var failedCount = 0;

    for (final group in pendingGroups) {
      if (_disposed) {
        return;
      }

      final rep = group.representative;
      _metadataLoadingIdentity = rep.identity;
      notifyListeners();

      try {
        final match = await _tmdbClient.searchMovie(
          accessToken: _settings.tmdbAccessToken,
          query: group.isSeries ? (rep.seriesTitle ?? group.title) : rep.title,
          proxy: _settings.tmdbProxy,
          preferTv: group.isSeries,
        );

        if (match == null) {
          failedCount++;
        } else {
          final details = await _tmdbClient.fetchDetails(
            accessToken: _settings.tmdbAccessToken,
            id: match.id,
            mediaType: match.mediaType,
            proxy: _settings.tmdbProxy,
          );
          await _applyItemUpdates(
            _matchedItems(_items, group.identities.toSet(), match, details),
          );
        }
      } catch (_) {
        failedCount++;
      }

      if (_disposed) {
        return;
      }
      _metadataBatchDone++;
      notifyListeners();

      if (_metadataBatchDone < _metadataBatchTotal) {
        await Future<void>.delayed(_batchMatchInterval);
      }
    }

    _metadataBatchRunning = false;
    _metadataLoadingIdentity = null;
    _error = failedCount == 0 ? null : '批量匹配完成，$failedCount 个条目未匹配。';
    notifyListeners();
  }

  /// The items in [identities] with the TMDB match applied — only the changed
  /// rows, ready for an upsert.
  static List<MediaItem> _matchedItems(
    List<MediaItem> items,
    Set<MediaIdentity> identities,
    TmdbMovieMatch match,
    TmdbDetails? details, {
    int? seasonNumber,
    int? episodeNumber,
  }) {
    return [
      for (final item in items)
        if (identities.contains(item.identity))
          item.copyWith(
            tmdbId: match.id,
            tmdbTitle: match.title,
            overview: match.overview,
            posterPath: match.posterPath,
            backdropPath: match.backdropPath,
            releaseDate: match.releaseDate,
            voteAverage: match.voteAverage,
            tmdbMediaType: match.mediaType,
            seriesTitle: match.mediaType == 'tv'
                ? (item.seriesTitle ?? match.title)
                : item.seriesTitle,
            seasonNumber: seasonNumber ?? item.seasonNumber,
            episodeNumber: episodeNumber ?? item.episodeNumber,
            genreIds: details?.genreIds ?? match.genreIds,
            genres: details?.genres,
            directors: details?.directors,
            cast: details?.cast,
            runtimeMinutes: details?.runtimeMinutes,
          ),
    ];
  }
}
