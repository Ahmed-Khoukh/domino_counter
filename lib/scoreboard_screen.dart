import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_update_dialog.dart';
import 'app_update_service.dart';
import 'camera_screen.dart';
import 'game_state.dart';

class ScoreboardScreen extends StatefulWidget {
  static const prefsKey = 'domino_state_v1';

  final GameState initialState;

  ScoreboardScreen({super.key, GameState? initialState})
    : initialState = initialState ?? GameState.initial();

  @override
  State<ScoreboardScreen> createState() => _ScoreboardScreenState();
}

class _ScoreboardScreenState extends State<ScoreboardScreen> {
  static const List<Color> _playerColors = [
    Colors.blueAccent,
    Colors.orangeAccent,
    Colors.greenAccent,
    Colors.purpleAccent,
  ];

  late GameState _state = widget.initialState;
  List<CameraDescription>? _cameras;
  bool _openingCamera = false;
  bool _hasCheckedUpdate = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkUpdateOnStart());
  }

  Future<void> _checkUpdateOnStart() async {
    if (_hasCheckedUpdate) return;
    _hasCheckedUpdate = true;
    final update = await AppUpdateService.instance.checkForUpdate(silent: true);
    if (update != null && mounted) {
      await showAppUpdateDialog(context, update);
    }
  }

  Future<void> _handleManualUpdateCheck() async {
    try {
      final update = await AppUpdateService.instance.checkForUpdate(
        silent: false,
      );
      if (!mounted) return;
      if (update != null) {
        await showAppUpdateDialog(context, update);
      } else {
        _showSnackBar("You're up to date.");
      }
    } catch (e) {
      _showSnackBar('Failed to check for updates: $e');
    }
  }

  Future<void> _saveState(GameState state) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(ScoreboardScreen.prefsKey, state.toJsonString());
    } catch (e) {
      debugPrint('Failed to save state: $e');
    }
  }

  void _updateState(GameState next) {
    setState(() => _state = next);
    _saveState(next);
  }

  void _changeScore(int index, int delta) {
    final res = _state.applyScore(index, delta);
    _updateState(res.state);
    if (res.won && mounted) {
      _showWinnerDialog(index);
    }
  }

  void _undoLast() {
    if (_state.history.isEmpty) return;
    final last = _state.history.first;
    _updateState(_state.undoLast());
    final signed = last.delta > 0 ? '+${last.delta}' : '${last.delta}';
    _showSnackBar('Undid $signed for ${last.playerName}');
  }

  void _showSnackBar(String message, {SnackBarAction? action}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), action: action));
  }

  Future<void> _openCamera(int playerIndex) async {
    if (_openingCamera) return;
    _openingCamera = true;
    try {
      final status = await Permission.camera.request();
      if (!mounted) return;

      if (status.isPermanentlyDenied) {
        _showSnackBar(
          'Camera permission is required to scan.',
          action: const SnackBarAction(
            label: 'Open Settings',
            onPressed: openAppSettings,
          ),
        );
        return;
      }

      if (!status.isGranted) {
        _showSnackBar('Camera permission is required to scan.');
        return;
      }

      try {
        _cameras ??= await availableCameras();
      } catch (e) {
        _showSnackBar('Could not access camera: $e');
        return;
      }

      if (_cameras!.isEmpty) {
        _showSnackBar('No camera available on this device.');
        return;
      }

      if (!mounted) return;
      final scoreToAdd = await Navigator.push<int>(
        context,
        MaterialPageRoute(
          builder: (context) => CameraScreen(
            cameras: _cameras!,
            targetTeamName: _state.players[playerIndex].name,
          ),
        ),
      );

      if (scoreToAdd != null && scoreToAdd > 0 && mounted) {
        _changeScore(playerIndex, scoreToAdd);
      }
    } finally {
      _openingCamera = false;
    }
  }

  void _editName(int playerIndex) {
    final currentName = _state.players[playerIndex].name;
    String value = currentName;
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Edit Team Name'),
        content: TextFormField(
          initialValue: currentName,
          decoration: const InputDecoration(hintText: "Enter team name"),
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          onChanged: (v) => value = v,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              if (value.trim().isNotEmpty) {
                _updateState(_state.renamePlayer(playerIndex, value));
              }
              Navigator.pop(dialogContext);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _resetGame() {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Reset Game?'),
        content: const Text(
          'Are you sure you want to reset all scores and history to zero?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              _updateState(_state.resetScores());
              Navigator.pop(dialogContext);
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
  }

  void _showWinnerDialog(int winnerIndex) {
    final winner = _state.players[winnerIndex];
    final summary = List.generate(
      _state.playerCount,
      (i) => '${_state.players[i].name}: ${_state.players[i].score}',
    ).join('  •  ');

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('${winner.name} Wins!'),
        content: Text(
          'Reached target of ${_state.targetScore} points.\n\n$summary',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Keep Playing'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              _updateState(_state.resetScores());
            },
            child: const Text('New Game'),
          ),
        ],
      ),
    );
  }

  void _showDarkSheet(WidgetBuilder builder) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: const Color(0xFF1E1E1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: builder,
    );
  }

  void _showScoreAdjustSheet(int playerIndex) {
    final player = _state.players[playerIndex];
    final color = _playerColors[playerIndex];
    _showDarkSheet(
      (context) => _ScoreAdjustSheet(
        teamName: player.name,
        currentScore: player.score,
        color: color,
        onScoreDelta: (delta) => _changeScore(playerIndex, delta),
      ),
    );
  }

  void _showSettingsSheet() {
    _showDarkSheet(
      (sheetContext) => _GameSettingsSheet(
        playerCount: _state.playerCount,
        targetScore: _state.targetScore,
        onPlayerCountChanged: (count) =>
            _updateState(_state.setPlayerCount(count)),
        onTargetScoreChanged: (target) =>
            _updateState(_state.setTargetScore(target)),
        onCheckForUpdates: () {
          Navigator.pop(sheetContext);
          _handleManualUpdateCheck();
        },
      ),
    );
  }

  void _showHistorySheet() {
    _showDarkSheet(
      (sheetContext) => _HistorySheet(
        history: _state.history,
        playerColors: _playerColors,
        onUndoLast: () {
          _undoLast();
          Navigator.pop(sheetContext);
        },
      ),
    );
  }

  Widget _buildTeamCard(int index) {
    final player = _state.players[index];
    final color = _playerColors[index];
    return Expanded(
      child: Container(
        margin: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: color.withValues(alpha: 0.5), width: 2),
        ),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                GestureDetector(
                  onTap: () => _editName(index),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        player.name,
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: color,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        Icons.edit,
                        size: 20,
                        color: color.withValues(alpha: 0.7),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                GestureDetector(
                  onTap: () => _showScoreAdjustSheet(index),
                  child: Column(
                    children: [
                      Text(
                        '${player.score}',
                        style: const TextStyle(
                          fontSize: 80,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        "tap to add / sub",
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.white.withValues(alpha: 0.35),
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      onPressed: () => _changeScore(index, -1),
                      icon: const Icon(Icons.remove_circle_outline),
                      color: Colors.white54,
                      iconSize: 32,
                      tooltip: 'Subtract 1',
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonalIcon(
                      onPressed: () => _showScoreAdjustSheet(index),
                      icon: const Icon(Icons.calculate_outlined, size: 18),
                      label: const Text(
                        "Add / Sub",
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: color.withValues(alpha: 0.2),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      onPressed: () => _changeScore(index, 1),
                      icon: const Icon(Icons.add_circle_outline),
                      color: Colors.white54,
                      iconSize: 32,
                      tooltip: 'Add 1',
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: () => _openCamera(index),
                  icon: const Icon(Icons.camera_alt),
                  label: const Text(
                    "Scan Score",
                    style: TextStyle(fontSize: 18),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: color,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 16,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(30),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCardsGrid() {
    switch (_state.playerCount) {
      case 3:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [_buildTeamCard(0), _buildTeamCard(1)],
              ),
            ),
            _buildTeamCard(2),
          ],
        );
      case 4:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [_buildTeamCard(0), _buildTeamCard(1)],
              ),
            ),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [_buildTeamCard(2), _buildTeamCard(3)],
              ),
            ),
          ],
        );
      default:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [_buildTeamCard(0), _buildTeamCard(1)],
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Domino Tracker',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: Colors.white70,
                fontSize: 18,
              ),
            ),
            if (_state.targetScore != null)
              Text(
                'Target: ${_state.targetScore}',
                style: const TextStyle(color: Colors.white38, fontSize: 12),
              ),
          ],
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.undo),
            color: Colors.white54,
            disabledColor: Colors.white12,
            onPressed: _state.history.isNotEmpty ? _undoLast : null,
            tooltip: 'Undo Last',
          ),
          IconButton(
            icon: const Icon(Icons.history, color: Colors.white54),
            onPressed: _showHistorySheet,
            tooltip: 'Score History',
          ),
          IconButton(
            icon: const Icon(Icons.tune, color: Colors.white54),
            onPressed: _showSettingsSheet,
            tooltip: 'Players & Target Score',
          ),
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white54),
            onPressed: _resetGame,
            tooltip: 'Reset Game',
          ),
        ],
      ),
      body: SafeArea(child: _buildCardsGrid()),
    );
  }
}

class _ScoreAdjustSheet extends StatefulWidget {
  final String teamName;
  final int currentScore;
  final Color color;
  final Function(int) onScoreDelta;

  const _ScoreAdjustSheet({
    required this.teamName,
    required this.currentScore,
    required this.color,
    required this.onScoreDelta,
  });

  @override
  State<_ScoreAdjustSheet> createState() => _ScoreAdjustSheetState();
}

class _ScoreAdjustSheetState extends State<_ScoreAdjustSheet> {
  late final TextEditingController _controller;
  int _points = 0;
  bool _isSubtract = false;

  final List<int> _quickPresets = const [5, 10, 15, 20, 25, 50];

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onTextChanged(String value) {
    setState(() {
      _points = int.tryParse(value.trim()) ?? 0;
    });
  }

  void _applyQuickAmount(int amount) {
    final updated = (_points + amount).clamp(0, 9999);
    _controller.text = '$updated';
    _controller.selection = TextSelection.fromPosition(
      TextPosition(offset: _controller.text.length),
    );
    setState(() {
      _points = updated;
    });
  }

  void _submit() {
    if (_points > 0) {
      final delta = _isSubtract ? -_points : _points;
      Navigator.pop(context);
      widget.onScoreDelta(delta);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final activeColor = _isSubtract ? Colors.redAccent : widget.color;
    final projectedTotal = _isSubtract
        ? (widget.currentScore - _points).clamp(0, 999999)
        : widget.currentScore + _points;

    return SingleChildScrollView(
      child: Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 12,
          bottom: bottomInset + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    '${_isSubtract ? 'Subtract' : 'Add'} Points (${widget.teamName})',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: activeColor,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.white54),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Add / Subtract mode toggle
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _ModeTab(
                      label: '+ Add',
                      selected: !_isSubtract,
                      color: widget.color,
                      onTap: () => setState(() => _isSubtract = false),
                    ),
                  ),
                  Expanded(
                    child: _ModeTab(
                      label: '- Subtract',
                      selected: _isSubtract,
                      color: Colors.redAccent,
                      onTap: () => setState(() => _isSubtract = true),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Score projection preview banner
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white12),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  Column(
                    children: [
                      const Text(
                        'Current',
                        style: TextStyle(color: Colors.white54, fontSize: 12),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${widget.currentScore}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  Icon(
                    _isSubtract ? Icons.remove : Icons.add,
                    color: Colors.white38,
                  ),
                  Column(
                    children: [
                      const Text(
                        'Points',
                        style: TextStyle(color: Colors.white54, fontSize: 12),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$_points',
                        style: TextStyle(
                          color: activeColor,
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const Icon(Icons.arrow_forward, color: Colors.white38),
                  Column(
                    children: [
                      const Text(
                        'New Total',
                        style: TextStyle(color: Colors.white54, fontSize: 12),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$projectedTotal',
                        style: TextStyle(
                          color: _isSubtract
                              ? Colors.orangeAccent
                              : Colors.greenAccent,
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Quick preset chips
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: _quickPresets.map((amount) {
                return ActionChip(
                  label: Text('${_isSubtract ? '-' : '+'}$amount'),
                  labelStyle: TextStyle(
                    color: activeColor,
                    fontWeight: FontWeight.bold,
                  ),
                  backgroundColor: activeColor.withValues(alpha: 0.15),
                  side: BorderSide(color: activeColor.withValues(alpha: 0.3)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                  onPressed: () => _applyQuickAmount(amount),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),

            // Numeric Text Input
            TextField(
              controller: _controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(4),
              ],
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
              decoration: InputDecoration(
                hintText: 'Enter custom points',
                hintStyle: const TextStyle(color: Colors.white24, fontSize: 20),
                filled: true,
                fillColor: Colors.white.withValues(alpha: 0.05),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(
                    color: activeColor.withValues(alpha: 0.3),
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(color: activeColor, width: 2),
                ),
                suffixIcon: _points > 0
                    ? IconButton(
                        icon: const Icon(Icons.clear, color: Colors.white54),
                        onPressed: () {
                          _controller.clear();
                          setState(() => _points = 0);
                        },
                      )
                    : null,
              ),
              onChanged: _onTextChanged,
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 16),

            // Confirm button
            ElevatedButton(
              onPressed: _points > 0 ? _submit : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: activeColor,
                foregroundColor: Colors.white,
                disabledBackgroundColor: Colors.white12,
                disabledForegroundColor: Colors.white30,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: Text(
                _points > 0
                    ? (_isSubtract
                          ? 'Subtract -$_points Points'
                          : 'Add +$_points Points')
                    : 'Enter Points',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  final String label;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  const _ModeTab({
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.25) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: selected ? Border.all(color: color) : null,
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: selected ? Colors.white : Colors.white54,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}

class _GameSettingsSheet extends StatefulWidget {
  final int playerCount;
  final int? targetScore;
  final ValueChanged<int> onPlayerCountChanged;
  final ValueChanged<int?> onTargetScoreChanged;
  final VoidCallback onCheckForUpdates;

  const _GameSettingsSheet({
    required this.playerCount,
    required this.targetScore,
    required this.onPlayerCountChanged,
    required this.onTargetScoreChanged,
    required this.onCheckForUpdates,
  });

  @override
  State<_GameSettingsSheet> createState() => _GameSettingsSheetState();
}

class _GameSettingsSheetState extends State<_GameSettingsSheet> {
  static const _targetPresets = [null, 100, 101, 151, 200];

  late int _count;
  late int? _target;
  late final TextEditingController _customController;
  String _currentVersion = '...';

  @override
  void initState() {
    super.initState();
    _count = widget.playerCount;
    _target = widget.targetScore;
    final isCustom = _target != null && !_targetPresets.contains(_target);
    _customController = TextEditingController(
      text: isCustom ? '$_target' : '',
    );
    _loadCurrentVersion();
  }

  Future<void> _loadCurrentVersion() async {
    final version = await AppUpdateService.instance.getCurrentVersion();
    if (mounted) {
      setState(() => _currentVersion = version);
    }
  }

  @override
  void dispose() {
    _customController.dispose();
    super.dispose();
  }

  void _selectCount(int count) {
    setState(() => _count = count);
    widget.onPlayerCountChanged(count);
  }

  void _selectTarget(int? target) {
    setState(() {
      _target = target;
      if (_targetPresets.contains(target)) {
        _customController.clear();
      }
    });
    widget.onTargetScoreChanged(target);
  }

  void _applyCustomTarget() {
    final parsed = int.tryParse(_customController.text.trim());
    if (parsed != null && parsed > 0) {
      _selectTarget(parsed);
      FocusScope.of(context).unfocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return SingleChildScrollView(
      child: Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 12,
          bottom: bottomInset + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Game Settings',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.white54),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 12),

            const Text(
              'Players / Teams',
              style: TextStyle(color: Colors.white70, fontSize: 14),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              children: [2, 3, 4].map((count) {
                return ChoiceChip(
                  label: Text('$count'),
                  selected: _count == count,
                  onSelected: (_) => _selectCount(count),
                );
              }).toList(),
            ),
            const SizedBox(height: 20),

            const Text(
              'Target Score',
              style: TextStyle(color: Colors.white70, fontSize: 14),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _targetPresets.map((preset) {
                return ChoiceChip(
                  label: Text(preset == null ? 'Off' : '$preset'),
                  selected: _target == preset,
                  onSelected: (_) => _selectTarget(preset),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),

            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _customController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(4),
                    ],
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: 'Custom target score',
                      hintStyle: const TextStyle(color: Colors.white38),
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: 0.05),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                    ),
                    onSubmitted: (_) => _applyCustomTarget(),
                  ),
                ),
                const SizedBox(width: 10),
                ElevatedButton(
                  onPressed: _applyCustomTarget,
                  child: const Text('Apply'),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // App Updates card
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.greenAccent.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.system_update,
                          color: Colors.greenAccent,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'App Updates',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                            Text(
                              'Current version: v$_currentVersion',
                              style: const TextStyle(
                                color: Colors.white54,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: widget.onCheckForUpdates,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Check for Updates'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.greenAccent,
                      side: BorderSide(
                        color: Colors.greenAccent.withValues(alpha: 0.4),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HistorySheet extends StatelessWidget {
  final List<HistoryEntry> history;
  final List<Color> playerColors;
  final VoidCallback onUndoLast;

  const _HistorySheet({
    required this.history,
    required this.playerColors,
    required this.onUndoLast,
  });

  String _formatTime(DateTime t) {
    final hh = t.hour.toString().padLeft(2, '0');
    final mm = t.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Score History',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              if (history.isNotEmpty)
                TextButton.icon(
                  onPressed: onUndoLast,
                  icon: const Icon(Icons.undo, size: 18),
                  label: const Text('Undo Last'),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (history.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Text(
                'No score changes yet.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white54),
              ),
            )
          else
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.55,
              ),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: history.length,
                separatorBuilder: (_, _) =>
                    const Divider(color: Colors.white12, height: 1),
                itemBuilder: (context, index) {
                  final entry = history[index];
                  final color =
                      playerColors[entry.playerIndex % playerColors.length];
                  final isPositive = entry.delta > 0;
                  final deltaText = isPositive
                      ? '+${entry.delta}'
                      : '${entry.delta}';
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(radius: 6, backgroundColor: color),
                    title: Text(
                      entry.playerName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      _formatTime(entry.timestamp),
                      style: const TextStyle(
                        color: Colors.white38,
                        fontSize: 12,
                      ),
                    ),
                    trailing: Text(
                      '$deltaText  →  ${entry.newScore}',
                      style: TextStyle(
                        color: isPositive
                            ? Colors.greenAccent
                            : Colors.redAccent,
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
