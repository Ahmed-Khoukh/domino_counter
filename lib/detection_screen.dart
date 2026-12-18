import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_vision/flutter_vision.dart';
import 'package:image/image.dart' as img;

// shortcut: model stays loaded for app lifetime; fine for single-user phone app
final FlutterVision _sharedVision = FlutterVision();
bool _sharedModelLoaded = false;

class CropParams {
  final String imagePath;
  final double screenWidth;
  final double screenHeight;

  CropParams({
    required this.imagePath,
    required this.screenWidth,
    required this.screenHeight,
  });
}

({int x, int y, int width, int height}) computeCropRect({
  required int imageWidth,
  required int imageHeight,
  required double screenWidth,
  required double screenHeight,
}) {
  final boxW = screenWidth * 0.9;
  final boxH = screenHeight * 0.15;

  final scale = math.min(
    screenWidth / imageWidth,
    screenHeight / imageHeight,
  );

  final previewW = imageWidth * scale;
  final previewH = imageHeight * scale;

  final offsetX = (screenWidth - previewW) / 2;
  final offsetY = (screenHeight - previewH) / 2;

  final boxX = (screenWidth - boxW) / 2;
  final boxY = (screenHeight - boxH) / 2;

  final cropX = ((boxX - offsetX) / scale).round().clamp(0, imageWidth - 1);
  final cropY = ((boxY - offsetY) / scale).round().clamp(0, imageHeight - 1);
  final cropW = (boxW / scale).round().clamp(1, imageWidth - cropX);
  final cropH = (boxH / scale).round().clamp(1, imageHeight - cropY);

  return (x: cropX, y: cropY, width: cropW, height: cropH);
}

int calculateTotalDots(List<Map<String, dynamic>> results) {
  int total = 0;
  for (final result in results) {
    final tag = result['tag'];
    if (tag is String && tag.startsWith('d-')) {
      final dots = int.tryParse(tag.substring(2));
      if (dots != null) {
        total += dots;
      }
    }
  }
  return total;
}

Future<({Uint8List bytes, int size})> processAndCropImage(
  CropParams params,
) async {
  final bytes = await File(params.imagePath).readAsBytes();
  img.Image? decodedImage = img.decodeImage(bytes);
  if (decodedImage == null) {
    return (bytes: bytes, size: 0);
  }

  decodedImage = img.bakeOrientation(decodedImage);

  final rect = computeCropRect(
    imageWidth: decodedImage.width,
    imageHeight: decodedImage.height,
    screenWidth: params.screenWidth,
    screenHeight: params.screenHeight,
  );

  final cropped = img.copyCrop(
    decodedImage,
    x: rect.x,
    y: rect.y,
    width: rect.width,
    height: rect.height,
  );

  final size = math.max(rect.width, rect.height);
  final padX = (size - rect.width) ~/ 2;
  final padY = (size - rect.height) ~/ 2;

  final padded = img.Image(width: size, height: size);
  img.compositeImage(padded, cropped, dstX: padX, dstY: padY);

  return (bytes: img.encodeJpg(padded), size: size);
}

class DetectionScreen extends StatefulWidget {
  final String imagePath;
  final double screenWidth;
  final double screenHeight;
  final String targetTeamName;

  const DetectionScreen({
    super.key,
    required this.imagePath,
    required this.screenWidth,
    required this.screenHeight,
    required this.targetTeamName,
  });

  @override
  State<DetectionScreen> createState() => _DetectionScreenState();
}

class _DetectionScreenState extends State<DetectionScreen> {
  List<Map<String, dynamic>> _yoloResults = [];
  bool _isLoaded = false;
  bool _isDetecting = false;
  bool _hasDetected = false;
  String? _error;

  Uint8List? _processedBytes;
  Image? _image;
  double _imageSize = 0;

  @override
  void initState() {
    super.initState();
    _processImage();
    _loadModel();
  }

  Future<void> _processImage() async {
    try {
      final result = await compute(
        processAndCropImage,
        CropParams(
          imagePath: widget.imagePath,
          screenWidth: widget.screenWidth,
          screenHeight: widget.screenHeight,
        ),
      );

      if (!mounted) return;
      if (result.size == 0) {
        setState(() => _error = 'Could not read captured image.');
        return;
      }

      setState(() {
        _processedBytes = result.bytes;
        _image = Image.memory(result.bytes, fit: BoxFit.contain);
        _imageSize = result.size.toDouble();
      });
      _checkReadyForDetection();
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Failed to process image: $e');
      }
    }
  }

  void _checkReadyForDetection() {
    if (_isLoaded && _imageSize > 0 && !_isDetecting && !_hasDetected) {
      _runDetection();
    }
  }

  Future<void> _loadModel() async {
    if (_sharedModelLoaded) {
      _isLoaded = true;
      _checkReadyForDetection();
      return;
    }

    try {
      await _sharedVision.loadYoloModel(
        labels: 'assets/models/labels.txt',
        modelPath: 'assets/models/best_float32.tflite',
        modelVersion: 'yolov8',
        numThreads: 2,
        useGpu: false,
      );
      _sharedModelLoaded = true;
      if (mounted) {
        setState(() => _isLoaded = true);
        _checkReadyForDetection();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Failed to load model: $e');
      }
    }
  }

  Future<void> _runDetection() async {
    if (!_isLoaded || _processedBytes == null) return;

    setState(() => _isDetecting = true);

    try {
      final size = _imageSize.toInt();
      final result = await _sharedVision.yoloOnImage(
        bytesList: _processedBytes!,
        imageHeight: size,
        imageWidth: size,
        iouThreshold: 0.25,
        confThreshold: 0.25,
        classThreshold: 0.25,
      );

      if (mounted) {
        setState(() => _yoloResults = result);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Detection failed: $e');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isDetecting = false;
          _hasDetected = true;
        });
      }
    }
  }

  @override
  void dispose() {
    File(widget.imagePath).delete().catchError((_) => File(widget.imagePath));
    super.dispose();
  }

  void _showTotalPopup() {
    final total = calculateTotalDots(_yoloResults);
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text('Add $total Points?'),
          content: Text(
            'Do you want to add $total points to ${widget.targetTeamName}?',
            style: const TextStyle(fontSize: 18),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                Navigator.of(context).pop();
              },
              style: TextButton.styleFrom(foregroundColor: Colors.red),
              child: const Text('Retake'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                Navigator.of(context).pop(total);
              },
              child: const Text('Confirm'),
            ),
          ],
        );
      },
    );
  }

  List<Widget> displayBoxesAroundRecognizedObjects(Size screen) {
    if (_yoloResults.isEmpty || _imageSize == 0) return [];

    final scale = math.min(
      screen.width / _imageSize,
      screen.height / _imageSize,
    );

    final displaySize = _imageSize * scale;
    final offsetX = (screen.width - displaySize) / 2;
    final offsetY = (screen.height - displaySize) / 2;

    return _yoloResults.map((result) {
      return Positioned(
        left: offsetX + result["box"][0] * scale,
        top: offsetY + result["box"][1] * scale,
        width: (result["box"][2] - result["box"][0]) * scale,
        height: (result["box"][3] - result["box"][1]) * scale,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(5.0),
            border: Border.all(color: Colors.pink, width: 2.0),
          ),
          child: DefaultTextStyle(
            style: const TextStyle(
              color: Colors.pink,
              fontSize: 14.0,
              fontWeight: FontWeight.bold,
              backgroundColor: Colors.white70,
            ),
            child: Text(
              "${result['tag']} ${(result['box'][4] * 100).toStringAsFixed(0)}%",
            ),
          ),
        ),
      );
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    Widget? fab;
    if (_error == null && _yoloResults.isNotEmpty) {
      fab = FloatingActionButton.extended(
        onPressed: _showTotalPopup,
        icon: const Icon(Icons.add),
        label: Text('Add to ${widget.targetTeamName}'),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
      );
    } else if (_error == null && _hasDetected && !_isDetecting) {
      fab = FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.camera_alt),
        label: const Text('Retake'),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('Detection Result'),
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
      ),
      body: _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _error!,
                      style: const TextStyle(color: Colors.redAccent, fontSize: 16),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Retake'),
                    ),
                  ],
                ),
              ),
            )
          : LayoutBuilder(
              builder: (context, constraints) {
                if (_imageSize == 0) {
                  return const Center(child: CircularProgressIndicator());
                }

                final screen = Size(constraints.maxWidth, constraints.maxHeight);

                return Stack(
                  fit: StackFit.expand,
                  children: [
                    ?_image,
                    if (_isDetecting)
                      const Center(
                        child: CircularProgressIndicator(color: Colors.white),
                      ),
                    ...displayBoxesAroundRecognizedObjects(screen),
                    if (_hasDetected && !_isDetecting && _yoloResults.isEmpty)
                      const Positioned(
                        bottom: 96,
                        left: 24,
                        right: 24,
                        child: Card(
                          color: Colors.black87,
                          child: Padding(
                            padding: EdgeInsets.all(12),
                            child: Text(
                              'No dominos detected. Tap Retake and align them in the green box.',
                              style: TextStyle(color: Colors.white, fontSize: 15),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
      floatingActionButton: fab,
    );
  }
}
