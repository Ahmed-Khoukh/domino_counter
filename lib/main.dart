import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'game_state.dart';
import 'scoreboard_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  GameState initialState = GameState.initial();
  try {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(ScoreboardScreen.prefsKey);
    if (raw != null) {
      initialState = GameState.fromJsonString(raw);
    }
  } catch (e) {
    debugPrint('Failed to load state: $e');
  }
  runApp(MyApp(initialState: initialState));
}

class MyApp extends StatelessWidget {
  final GameState initialState;

  const MyApp({super.key, required this.initialState});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Domino Counter',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
      ),
      home: ScoreboardScreen(initialState: initialState),
      debugShowCheckedModeBanner: false,
    );
  }
}
