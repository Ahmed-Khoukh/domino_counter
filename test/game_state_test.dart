import 'package:domino_counter/game_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('GameState scoring & undo', () {
    test('clamps subtract at 0 and undo restores exact pre-clamp score', () {
      var state = GameState.initial();
      state = state.applyScore(0, 15).state;
      final subRes = state.applyScore(0, -40);
      expect(subRes.state.players[0].score, 0);
      expect(subRes.state.history.first.delta, -15);

      final undone = subRes.state.undoLast();
      expect(undone.players[0].score, 15);
      expect(undone.history.length, 1);
    });

    test('triggers win once when crossing targetScore', () {
      var state = GameState.initial().setTargetScore(100);

      final first = state.applyScore(1, 60);
      expect(first.won, isFalse);

      final win = first.state.applyScore(1, 45);
      expect(win.won, isTrue);
      expect(win.state.players[1].score, 105);

      final afterWin = win.state.applyScore(1, 10);
      expect(afterWin.won, isFalse);
    });
  });

  group('GameState players, reset & persistence', () {
    test('preserves names across playerCount changes and resetScores', () {
      var state = GameState.initial()
          .setPlayerCount(4)
          .renamePlayer(2, 'Alpha')
          .setTargetScore(150);
      state = state.applyScore(2, 30).state;

      state = state.setPlayerCount(2).setPlayerCount(4);
      expect(state.players[2].name, 'Alpha');
      expect(state.players[2].score, 30);

      final reset = state.resetScores();
      expect(reset.players[2].name, 'Alpha');
      expect(reset.players[2].score, 0);
      expect(reset.playerCount, 4);
      expect(reset.targetScore, 150);
      expect(reset.history, isEmpty);
    });

    test('round-trips JSON and falls back cleanly on corrupt input', () {
      var state = GameState.initial()
          .setPlayerCount(3)
          .setTargetScore(101)
          .renamePlayer(0, 'Hawks');
      state = state.applyScore(0, 25).state;
      state = state.applyScore(0, -5).state;

      final restored = GameState.fromJsonString(state.toJsonString());
      expect(restored.playerCount, 3);
      expect(restored.targetScore, 101);
      expect(restored.players[0].name, 'Hawks');
      expect(restored.players[0].score, 20);
      expect(restored.history.length, 2);
      expect(restored.history.first.delta, -5);

      final corrupt = GameState.fromJsonString('{not valid json');
      expect(corrupt.playerCount, 2);
      expect(corrupt.players.length, 4);
      expect(corrupt.history, isEmpty);
    });
  });
}
