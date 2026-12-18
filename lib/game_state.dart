import 'dart:convert';

class Player {
  final String name;
  final int score;

  const Player({required this.name, required this.score});

  Player copyWith({String? name, int? score}) =>
      Player(name: name ?? this.name, score: score ?? this.score);

  Map<String, dynamic> toJson() => {'name': name, 'score': score};

  factory Player.fromJson(Map<String, dynamic> json, int index) {
    final rawName = json['name'];
    final rawScore = json['score'];
    return Player(
      name: rawName is String && rawName.trim().isNotEmpty
          ? rawName
          : 'Team ${index + 1}',
      score: rawScore is num ? rawScore.toInt().clamp(0, 999999) : 0,
    );
  }
}

class HistoryEntry {
  final int playerIndex;
  final String playerName;
  final int delta;
  final int newScore;
  final DateTime timestamp;

  const HistoryEntry({
    required this.playerIndex,
    required this.playerName,
    required this.delta,
    required this.newScore,
    required this.timestamp,
  });

  Map<String, dynamic> toJson() => {
    'playerIndex': playerIndex,
    'playerName': playerName,
    'delta': delta,
    'newScore': newScore,
    'timestamp': timestamp.toIso8601String(),
  };

  factory HistoryEntry.fromJson(Map<String, dynamic> json) {
    final idx = json['playerIndex'] is num
        ? (json['playerIndex'] as num).toInt().clamp(0, 3)
        : 0;
    final name = json['playerName'] is String
        ? json['playerName'] as String
        : 'Team ${idx + 1}';
    final delta = json['delta'] is num ? (json['delta'] as num).toInt() : 0;
    final newScore = json['newScore'] is num
        ? (json['newScore'] as num).toInt()
        : 0;
    final ts = json['timestamp'] is String
        ? DateTime.tryParse(json['timestamp'] as String) ?? DateTime.now()
        : DateTime.now();
    return HistoryEntry(
      playerIndex: idx,
      playerName: name,
      delta: delta,
      newScore: newScore,
      timestamp: ts,
    );
  }
}

class GameState {
  static const int maxHistory = 200;

  final List<Player> players;
  final int playerCount;
  final int? targetScore;
  final List<HistoryEntry> history;

  const GameState({
    required this.players,
    required this.playerCount,
    required this.targetScore,
    required this.history,
  });

  factory GameState.initial() => const GameState(
    players: [
      Player(name: 'Team 1', score: 0),
      Player(name: 'Team 2', score: 0),
      Player(name: 'Team 3', score: 0),
      Player(name: 'Team 4', score: 0),
    ],
    playerCount: 2,
    targetScore: null,
    history: [],
  );

  ({GameState state, bool won}) applyScore(int playerIndex, int delta) {
    if (playerIndex < 0 || playerIndex >= players.length) {
      return (state: this, won: false);
    }

    final player = players[playerIndex];
    final oldScore = player.score;
    final newScore = (oldScore + delta).clamp(0, 999999);
    final actualDelta = newScore - oldScore;
    if (actualDelta == 0) {
      return (state: this, won: false);
    }

    final updatedPlayers = List<Player>.from(players);
    updatedPlayers[playerIndex] = player.copyWith(score: newScore);

    final entry = HistoryEntry(
      playerIndex: playerIndex,
      playerName: player.name,
      delta: actualDelta,
      newScore: newScore,
      timestamp: DateTime.now(),
    );
    final updatedHistory = [entry, ...history];
    if (updatedHistory.length > maxHistory) {
      updatedHistory.removeRange(maxHistory, updatedHistory.length);
    }

    final won =
        targetScore != null && oldScore < targetScore! && newScore >= targetScore!;

    return (
      state: GameState(
        players: updatedPlayers,
        playerCount: playerCount,
        targetScore: targetScore,
        history: updatedHistory,
      ),
      won: won,
    );
  }

  GameState undoLast() {
    if (history.isEmpty) return this;
    final last = history.first;
    final updatedPlayers = List<Player>.from(players);
    if (last.playerIndex >= 0 && last.playerIndex < updatedPlayers.length) {
      final p = updatedPlayers[last.playerIndex];
      updatedPlayers[last.playerIndex] = p.copyWith(
        score: (p.score - last.delta).clamp(0, 999999),
      );
    }
    return GameState(
      players: updatedPlayers,
      playerCount: playerCount,
      targetScore: targetScore,
      history: history.sublist(1),
    );
  }

  GameState renamePlayer(int index, String name) {
    if (index < 0 || index >= players.length) return this;
    final trimmed = name.trim();
    if (trimmed.isEmpty) return this;
    final updatedPlayers = List<Player>.from(players);
    updatedPlayers[index] = updatedPlayers[index].copyWith(name: trimmed);
    return GameState(
      players: updatedPlayers,
      playerCount: playerCount,
      targetScore: targetScore,
      history: history,
    );
  }

  GameState setPlayerCount(int count) => GameState(
    players: players,
    playerCount: count.clamp(2, 4),
    targetScore: targetScore,
    history: history,
  );

  GameState setTargetScore(int? target) => GameState(
    players: players,
    playerCount: playerCount,
    targetScore: target != null && target > 0 ? target : null,
    history: history,
  );

  GameState resetScores() => GameState(
    players: players.map((p) => p.copyWith(score: 0)).toList(),
    playerCount: playerCount,
    targetScore: targetScore,
    history: const [],
  );

  String toJsonString() => jsonEncode({
    'players': players.map((p) => p.toJson()).toList(),
    'playerCount': playerCount,
    'targetScore': targetScore,
    'history': history.map((h) => h.toJson()).toList(),
  });

  static GameState fromJsonString(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return GameState.initial();

      final rawPlayers = decoded['players'];
      final players = List<Player>.generate(4, (i) {
        if (rawPlayers is List &&
            i < rawPlayers.length &&
            rawPlayers[i] is Map<String, dynamic>) {
          return Player.fromJson(rawPlayers[i] as Map<String, dynamic>, i);
        }
        return Player(name: 'Team ${i + 1}', score: 0);
      });

      final count = decoded['playerCount'] is num
          ? (decoded['playerCount'] as num).toInt().clamp(2, 4)
          : 2;

      final rawTarget = decoded['targetScore'];
      final target = rawTarget is num && rawTarget.toInt() > 0
          ? rawTarget.toInt()
          : null;

      final rawHistory = decoded['history'];
      final history = <HistoryEntry>[];
      if (rawHistory is List) {
        for (final item in rawHistory.take(maxHistory)) {
          if (item is Map<String, dynamic>) {
            history.add(HistoryEntry.fromJson(item));
          }
        }
      }

      return GameState(
        players: players,
        playerCount: count,
        targetScore: target,
        history: history,
      );
    } catch (_) {
      return GameState.initial();
    }
  }
}
