import 'package:domino_counter/game_state.dart';
import 'package:domino_counter/scoreboard_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'shows winner dialog when reaching target score via Add / Sub sheet',
    (tester) async {
      final initialState = GameState.initial().setTargetScore(151);
      await tester.pumpWidget(
        MaterialApp(home: ScoreboardScreen(initialState: initialState)),
      );

      await tester.tap(find.text('Add / Sub').first);
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), '151');
      await tester.pump();

      await tester.tap(find.text('Add +151 Points'));
      await tester.pumpAndSettle();

      expect(find.text('Team 1 Wins!'), findsOneWidget);
      expect(find.text('Reached target of 151 points.\n\nTeam 1: 151  •  Team 2: 0'), findsOneWidget);
    },
  );
}
