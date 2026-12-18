import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'bounding_box_overlay.dart';
import 'detection_screen.dart';

class CameraScreen extends StatefulWidget {
  final List<CameraDescription> cameras;
  final String targetTeamName;

  const CameraScreen({
    super.key,
    required this.cameras,
    required this.targetTeamName,
  });

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen>
    with WidgetsBindingObserver {
  CameraController? _cameraController;
  bool _isInit = false;
  bool _initializing = false;
  bool _isCapturing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initCamera();
  }

  Future<void> _initCamera() async {
    if (_initializing) return;
    if (widget.cameras.isEmpty) {
      if (mounted) setState(() => _error = 'No camera available.');
      return;
    }

    _initializing = true;
    try {
      final controller = CameraController(
        widget.cameras[0],
        ResolutionPreset.high,
        enableAudio: false,
      );
      _cameraController = controller;
      await controller.initialize();

      if (mounted) {
        setState(() {
          _isInit = true;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Could not open camera: $e');
      }
    } finally {
      _initializing = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cameraController?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      if (_cameraController != null && _cameraController!.value.isInitialized) {
        _cameraController?.dispose();
        _cameraController = null;
        if (mounted) {
          setState(() {
            _isInit = false;
          });
        }
      }
    } else if (state == AppLifecycleState.resumed) {
      if (_cameraController == null ||
          !_cameraController!.value.isInitialized) {
        _initCamera();
      }
    }
  }

  Future<void> _capturePhoto() async {
    if (_isCapturing ||
        _cameraController == null ||
        !_cameraController!.value.isInitialized) {
      return;
    }

    _isCapturing = true;
    try {
      final XFile photo = await _cameraController!.takePicture();

      if (!mounted) return;

      final size = MediaQuery.of(context).size;
      final score = await Navigator.push<int>(
        context,
        MaterialPageRoute(
          builder: (context) => DetectionScreen(
            imagePath: photo.path,
            screenWidth: size.width,
            screenHeight: size.height,
            targetTeamName: widget.targetTeamName,
          ),
        ),
      );

      if (score != null && mounted) {
        Navigator.pop(context, score);
      }
    } catch (e) {
      debugPrint("Error taking picture: $e");
    } finally {
      _isCapturing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          foregroundColor: Colors.white,
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              _error!,
              style: const TextStyle(color: Colors.white, fontSize: 16),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    if (!_isInit || _cameraController == null) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // Camera feed
          Positioned.fill(
            child: Center(child: CameraPreview(_cameraController!)),
          ),

          // Guide overlay
          Positioned.fill(child: const BoundingBoxOverlay()),

          // Back button
          Positioned(
            top: MediaQuery.of(context).padding.top + 8,
            left: 8,
            child: IconButton(
              icon: const Icon(Icons.arrow_back, color: Colors.white),
              onPressed: () => Navigator.pop(context),
            ),
          ),

          // Instruction text
          Positioned(
            top: MediaQuery.of(context).padding.top + 20,
            left: 56,
            right: 56,
            child: Text(
              "Scan dominos for ${widget.targetTeamName}",
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
                shadows: [Shadow(color: Colors.black, blurRadius: 4)],
              ),
            ),
          ),

          // Capture button
          Positioned(
            bottom: 40,
            left: 0,
            right: 0,
            child: Center(
              child: GestureDetector(
                onTap: _capturePhoto,
                child: Container(
                  height: 80,
                  width: 80,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 4),
                    color: Colors.white.withValues(alpha: 0.3),
                  ),
                  child: Center(
                    child: Container(
                      height: 60,
                      width: 60,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
