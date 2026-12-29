import 'package:flutter/material.dart';
import 'app_update_service.dart';

Future<void> showAppUpdateDialog(BuildContext context, AppUpdateInfo info) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _AppUpdateDialog(info: info),
  );
}

class _AppUpdateDialog extends StatefulWidget {
  final AppUpdateInfo info;

  const _AppUpdateDialog({required this.info});

  @override
  State<_AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends State<_AppUpdateDialog> {
  bool _isDownloading = false;
  double? _progress;
  String? _downloadedPath;
  bool _needsPermission = false;
  String? _error;

  String get _cleanNotes =>
      widget.info.releaseNotes.replaceAll(RegExp(r'[#*`]+'), '').trim();

  Future<void> _onUpdatePressed() async {
    setState(() {
      _error = null;
      _needsPermission = false;
    });

    try {
      String path;
      if (_downloadedPath != null) {
        path = _downloadedPath!;
      } else {
        setState(() {
          _isDownloading = true;
          _progress = 0;
        });
        path = await AppUpdateService.instance.downloadApk(
          widget.info,
          onProgress: (progress) {
            if (mounted) {
              setState(() => _progress = progress);
            }
          },
        );
        if (!mounted) return;
        setState(() {
          _downloadedPath = path;
          _isDownloading = false;
        });
      }

      final status = await AppUpdateService.instance.installApk(path);
      if (!mounted) return;

      if (status == 'needs_permission') {
        setState(() => _needsPermission = true);
      } else if (status == 'launched') {
        Navigator.of(context).pop();
      } else {
        setState(() => _error = 'Could not launch the installer.');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isDownloading = false;
        _error = 'Update failed: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final notes = _cleanNotes;
    final pct = _progress != null ? (_progress! * 100).round() : null;

    return PopScope(
      canPop: !_isDownloading,
      child: AlertDialog(
        backgroundColor: const Color(0xFF1E1E1E),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text(
          'Update Available',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.greenAccent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: Colors.greenAccent.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(
                    'v${widget.info.currentVersion} → v${widget.info.latestVersion}',
                    style: const TextStyle(
                      color: Colors.greenAccent,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
            ),
            if (notes.isNotEmpty) ...[
              const SizedBox(height: 14),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 180),
                child: SingleChildScrollView(
                  child: Text(
                    notes,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                ),
              ),
            ],
            if (_isDownloading) ...[
              const SizedBox(height: 18),
              LinearProgressIndicator(
                value: _progress,
                backgroundColor: Colors.white12,
                color: Colors.greenAccent,
                borderRadius: BorderRadius.circular(4),
              ),
              const SizedBox(height: 8),
              Text(
                pct != null ? 'Downloading update... $pct%' : 'Downloading update...',
                style: const TextStyle(color: Colors.white70, fontSize: 12),
                textAlign: TextAlign.center,
              ),
            ],
            if (_needsPermission) ...[
              const SizedBox(height: 14),
              const Text(
                'Enable "Allow from this source" in Settings, then return and tap Update Now again.',
                style: TextStyle(color: Colors.orangeAccent, fontSize: 13),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 14),
              Text(
                _error!,
                style: const TextStyle(color: Colors.redAccent, fontSize: 13),
              ),
            ],
          ],
        ),
        actions: [
          if (!_isDownloading)
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text(
                'Later',
                style: TextStyle(color: Colors.white54),
              ),
            ),
          ElevatedButton(
            onPressed: _isDownloading ? null : _onUpdatePressed,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.greenAccent,
              foregroundColor: Colors.black,
              disabledBackgroundColor: Colors.white12,
              disabledForegroundColor: Colors.white30,
            ),
            child: const Text(
              'Update Now',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }
}
