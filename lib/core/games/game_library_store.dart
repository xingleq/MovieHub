import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../system/platform_services.dart';
import 'game_budget.dart';
import 'game_directory.dart';
import 'local_game.dart';

class GamePreferences {
  const GamePreferences({
    this.directories = const [],
    this.roundMinutes = 30,
    this.dailyRounds = 1,
    this.restMinutes = 10,
    this.unlimitedPlay = false,
    this.openGames = false,
    this.rawgApiKey = '',
  });

  factory GamePreferences.fromJson(Map<String, Object?> json) =>
      GamePreferences(
        directories: List.unmodifiable(switch (json['directories']) {
          final List values => [
            for (final value in values.whereType<Map<String, Object?>>())
              GameDirectory.fromJson(value),
          ],
          _ => [
            if (json['root'] case final String root when root.isNotEmpty)
              GameDirectory(id: GameDirectory.legacyId, path: root),
          ],
        }),
        roundMinutes: (json['roundMinutes'] as int? ?? 30).clamp(1, 600),
        dailyRounds: (json['dailyRounds'] as int? ?? 1).clamp(1, 99),
        restMinutes: (json['restMinutes'] as int? ?? 10).clamp(1, 600),
        unlimitedPlay: json['unlimitedPlay'] == true,
        openGames: json['openGames'] == true,
        rawgApiKey: json['rawgApiKey'] as String? ?? '',
      );

  final List<GameDirectory> directories;
  final int roundMinutes;
  final int dailyRounds;
  final int restMinutes;
  final bool unlimitedPlay;
  final bool openGames;
  final String rawgApiKey;

  GamePreferences copyWith({
    List<GameDirectory>? directories,
    int? roundMinutes,
    int? dailyRounds,
    int? restMinutes,
    bool? unlimitedPlay,
    bool? openGames,
    String? rawgApiKey,
  }) => GamePreferences(
    directories: directories == null
        ? this.directories
        : List.unmodifiable(directories),
    roundMinutes: roundMinutes ?? this.roundMinutes,
    dailyRounds: dailyRounds ?? this.dailyRounds,
    restMinutes: restMinutes ?? this.restMinutes,
    unlimitedPlay: unlimitedPlay ?? this.unlimitedPlay,
    openGames: openGames ?? this.openGames,
    rawgApiKey: rawgApiKey ?? this.rawgApiKey,
  );

  Map<String, Object?> toJson() => {
    'directories': directories.map((directory) => directory.toJson()).toList(),
    'roundMinutes': roundMinutes,
    'dailyRounds': dailyRounds,
    'restMinutes': restMinutes,
    'unlimitedPlay': unlimitedPlay,
    'openGames': openGames,
    'rawgApiKey': rawgApiKey,
  };
}

class GameLibraryStore {
  GameLibraryStore({Directory? storageDirectory})
    : _storageDirectory =
          storageDirectory ?? PlatformServices.instance.paths.appDataDirectory;

  final Directory _storageDirectory;
  Database? _database;

  Database get _db => _database ??= _open();

  Database _open() {
    _storageDirectory.createSync(recursive: true);
    final database = sqlite3.open(
      p.join(_storageDirectory.path, 'moviehub_games.db'),
    );
    database.execute('PRAGMA busy_timeout = 5000;');
    database.execute('PRAGMA journal_mode = WAL;');
    database.execute('''
      CREATE TABLE IF NOT EXISTS game_preferences (
        key TEXT PRIMARY KEY, value TEXT NOT NULL
      );
      CREATE TABLE IF NOT EXISTS local_games (
        id TEXT PRIMARY KEY,
        executable TEXT,
        family_allowed INTEGER NOT NULL DEFAULT 0,
        favorite INTEGER NOT NULL DEFAULT 0,
        last_played_at TEXT,
        metadata TEXT
      );
    ''');
    return database;
  }

  GamePreferences loadPreferences() =>
      GamePreferences.fromJson(_loadValue('preferences'));

  void savePreferences(GamePreferences preferences) =>
      _saveValue('preferences', preferences.toJson());

  Map<String, GameRecord> loadRecords() => {
    for (final row in _db.select('SELECT * FROM local_games'))
      row['id'] as String: GameRecord(
        executable: row['executable'] as String?,
        familyAllowed: row['family_allowed'] == 1,
        favorite: row['favorite'] == 1,
        lastPlayedAt: DateTime.tryParse(row['last_played_at'] as String? ?? ''),
        metadata: switch (row['metadata']) {
          final String value => GameMetadata.fromJson(
            jsonDecode(value) as Map<String, Object?>,
          ),
          _ => null,
        },
      ),
  };

  void setExecutable(String id, String executable) => _db.execute(
    '''
    INSERT INTO local_games (id, executable) VALUES (?, ?)
    ON CONFLICT(id) DO UPDATE SET
      executable = excluded.executable,
      family_allowed = CASE WHEN local_games.executable = excluded.executable
        THEN local_games.family_allowed ELSE 0 END
    ''',
    [id, executable],
  );

  void setFamilyAllowed(String id, bool allowed) => _db.execute(
    'UPDATE local_games SET family_allowed = ? WHERE id = ?',
    [allowed ? 1 : 0, id],
  );

  void setFavorite(String id, bool favorite) => _db.execute(
    '''
    INSERT INTO local_games (id, favorite) VALUES (?, ?)
    ON CONFLICT(id) DO UPDATE SET favorite = excluded.favorite
    ''',
    [id, favorite ? 1 : 0],
  );

  void setMetadata(String id, GameMetadata metadata) => _db.execute(
    '''
    INSERT INTO local_games (id, metadata) VALUES (?, ?)
    ON CONFLICT(id) DO UPDATE SET metadata = excluded.metadata
    ''',
    [id, jsonEncode(metadata.toJson())],
  );

  void recordLaunch(String id, DateTime now) => _db.execute(
    '''
    INSERT INTO local_games (id, last_played_at) VALUES (?, ?)
    ON CONFLICT(id) DO UPDATE SET last_played_at = excluded.last_played_at
    ''',
    [id, now.toIso8601String()],
  );

  GameBudget budgetAt(DateTime now) => _budget.at(now);

  GameLease reserve(
    String launchId,
    GamePreferences preferences,
    DateTime now,
  ) {
    return _transaction(() {
      final budget = budgetAt(now);
      final blocked = budget.blockedReason(now, preferences.dailyRounds);
      if (blocked != null) {
        throw FormatException(blocked);
      }
      final milliseconds = Duration(
        minutes: preferences.roundMinutes,
      ).inMilliseconds;
      final remaining = (milliseconds - budget.usedMilliseconds).clamp(
        0,
        milliseconds,
      );
      final lease = GameLease(
        id: launchId,
        playMilliseconds: remaining,
        restMinutes: preferences.restMinutes,
        expiresAt: now.add(
          Duration(milliseconds: remaining) + GameLease.saveWindow,
        ),
        startedAt: now,
      );
      _saveValue('budget', budget.reserve(lease).toJson());
      return lease;
    });
  }

  GameLease? pendingLease(DateTime now) => budgetAt(now).lease;

  void settleOrphanLease(DateTime now) {
    _transaction(() {
      final current = _budget;
      if (current.lease == null) {
        return;
      }
      _saveValue('budget', current.settleOrphanLease(now).toJson());
    });
  }

  void settle(GameLease lease, int elapsedMilliseconds, DateTime now) {
    _transaction(() {
      final current = _budget;
      _saveValue(
        'budget',
        current.finish(lease, elapsedMilliseconds, now).toJson(),
      );
    });
  }

  void cancelReservation(GameLease lease) {
    _transaction(() {
      final current = _budget;
      if (current.lease?.id == lease.id) {
        _saveValue('budget', current.withoutLease().toJson());
      }
    });
  }

  GameBudget get _budget => GameBudget.fromJson(_loadValue('budget'));

  Map<String, Object?> _loadValue(String key) {
    final row = _db.select('SELECT value FROM game_preferences WHERE key = ?', [
      key,
    ]);
    return row.isEmpty
        ? const {}
        : jsonDecode(row.single['value'] as String) as Map<String, Object?>;
  }

  void _saveValue(String key, Map<String, Object?> value) => _db.execute(
    '''
    INSERT INTO game_preferences (key, value) VALUES (?, ?)
    ON CONFLICT(key) DO UPDATE SET value = excluded.value
    ''',
    [key, jsonEncode(value)],
  );

  T _transaction<T>(T Function() action) {
    _db.execute('BEGIN IMMEDIATE');
    try {
      final result = action();
      _db.execute('COMMIT');
      return result;
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  void dispose() {
    _database?.dispose();
    _database = null;
  }
}
