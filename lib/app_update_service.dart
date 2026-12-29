import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';

class AppUpdateInfo {
  final String currentVersion;
  final String latestVersion;
  final String releaseNotes;
  final String downloadUrl;
  final String apkFileName;
  final int? apkSizeBytes;

  const AppUpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.releaseNotes,
    required this.downloadUrl,
    required this.apkFileName,
    this.apkSizeBytes,
  });
}

class AppUpdateService {
  static const String repoOwner = 'Ahmed-Khoukh';
  static const String repoName = 'domino_counter';
  static const String allowedDownloadPrefix =
      'https://github.com/$repoOwner/$repoName/releases/download/';
  static const MethodChannel _channel = MethodChannel(
    'com.ahmedkhoukh.domino_counter/updater',
  );

  static final AppUpdateService instance = AppUpdateService();

  String? _cachedVersion;
  List<String>? _cachedAbis;
  String? _cachedCacheDir;

  static String normalizeVersion(String raw) {
    var value = raw.trim();
    if (value.startsWith('v') || value.startsWith('V')) {
      value = value.substring(1);
    }
    final plusIndex = value.indexOf('+');
    if (plusIndex != -1) {
      value = value.substring(0, plusIndex);
    }
    final dashIndex = value.indexOf('-');
    if (dashIndex != -1) {
      value = value.substring(0, dashIndex);
    }
    return value.trim();
  }

  static bool isNewerVersion(String current, String latest) {
    final curParts = normalizeVersion(current)
        .split('.')
        .map((p) => int.tryParse(p) ?? 0)
        .toList();
    final latParts = normalizeVersion(latest)
        .split('.')
        .map((p) => int.tryParse(p) ?? 0)
        .toList();
    final maxLen = curParts.length > latParts.length
        ? curParts.length
        : latParts.length;
    for (var i = 0; i < maxLen; i++) {
      final c = i < curParts.length ? curParts[i] : 0;
      final l = i < latParts.length ? latParts[i] : 0;
      if (l > c) return true;
      if (l < c) return false;
    }
    return false;
  }

  static Map<String, dynamic>? selectApkAsset(
    List<Map<String, dynamic>> assets,
    List<String> supportedAbis,
  ) {
    final valid = assets.where((asset) {
      final name = asset['name'];
      final url = asset['browser_download_url'];
      return name is String &&
          name.toLowerCase().endsWith('.apk') &&
          url is String &&
          url.startsWith(allowedDownloadPrefix);
    }).toList();

    if (valid.isEmpty) return null;

    for (final abi in supportedAbis) {
      final lowerAbi = abi.toLowerCase();
      for (final asset in valid) {
        final name = (asset['name'] as String).toLowerCase();
        if (name.contains(lowerAbi)) {
          return asset;
        }
      }
    }

    return valid.first;
  }

  Future<void> _loadAppInfo() async {
    if (!Platform.isAndroid) return;
    if (_cachedVersion != null &&
        _cachedAbis != null &&
        _cachedCacheDir != null) {
      return;
    }
    final info = await _channel.invokeMapMethod<String, dynamic>('getAppInfo');
    if (info == null) return;
    final rawVersion = info['versionName'];
    if (rawVersion is String) {
      _cachedVersion = normalizeVersion(rawVersion);
    }
    final abis = info['supportedAbis'];
    if (abis is List) {
      _cachedAbis = abis.whereType<String>().toList();
    }
    final dir = info['cacheDir'];
    if (dir is String) {
      _cachedCacheDir = dir;
    }
  }

  Future<String> getCurrentVersion() async {
    if (!Platform.isAndroid) return '0.0.0';
    try {
      await _loadAppInfo();
      return _cachedVersion ?? '0.0.0';
    } catch (_) {
      return '0.0.0';
    }
  }

  Future<AppUpdateInfo?> checkForUpdate({bool silent = true}) async {
    if (!Platform.isAndroid) return null;

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      await _loadAppInfo();
      final currentVersion = _cachedVersion ?? '0.0.0';
      final supportedAbis = _cachedAbis ?? const <String>[];

      final uri = Uri.parse(
        'https://api.github.com/repos/$repoOwner/$repoName/releases/latest',
      );
      final request = await client
          .getUrl(uri)
          .timeout(const Duration(seconds: 8));
      request.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      request.headers.set(HttpHeaders.userAgentHeader, 'DominoCounter-Android');

      final response = await request.close().timeout(const Duration(seconds: 8));
      if (response.statusCode != HttpStatus.ok) {
        if (silent) return null;
        throw HttpException('GitHub returned HTTP ${response.statusCode}');
      }

      final body = await response.transform(utf8.decoder).join();
      final data = jsonDecode(body);
      if (data is! Map<String, dynamic>) return null;

      final tagName = data['tag_name'];
      if (tagName is! String || tagName.trim().isEmpty) return null;

      final latestVersion = normalizeVersion(tagName);
      if (!isNewerVersion(currentVersion, latestVersion)) return null;

      final rawAssets = data['assets'];
      if (rawAssets is! List) return null;
      final assets = rawAssets.whereType<Map<String, dynamic>>().toList();
      final chosen = selectApkAsset(assets, supportedAbis);
      if (chosen == null) return null;

      final rawSize = chosen['size'];
      return AppUpdateInfo(
        currentVersion: currentVersion,
        latestVersion: latestVersion,
        releaseNotes: data['body'] is String ? data['body'] as String : '',
        downloadUrl: chosen['browser_download_url'] as String,
        apkFileName: chosen['name'] as String,
        apkSizeBytes: rawSize is num ? rawSize.toInt() : null,
      );
    } catch (_) {
      if (silent) return null;
      rethrow;
    } finally {
      client.close(force: true);
    }
  }

  Future<String> downloadApk(
    AppUpdateInfo info, {
    void Function(double? progress)? onProgress,
  }) async {
    if (!info.downloadUrl.startsWith(allowedDownloadPrefix)) {
      throw const FormatException('Untrusted update download URL.');
    }

    await _loadAppInfo();
    final cacheDir = _cachedCacheDir;
    if (cacheDir == null || cacheDir.isEmpty) {
      throw StateError('Cache directory is unavailable.');
    }

    final updatesDir = Directory('$cacheDir/updates');
    if (!await updatesDir.exists()) {
      await updatesDir.create(recursive: true);
    }

    // Remove stale downloaded APKs before saving the new one.
    await for (final entity in updatesDir.list()) {
      if (entity is File &&
          entity.path.endsWith('.apk') &&
          entity.uri.pathSegments.last.contains('-update-')) {
        try {
          await entity.delete();
        } catch (_) {}
      }
    }

    final safeVersion = info.latestVersion.replaceAll(RegExp(r'[^0-9.]'), '');
    final targetFile = File(
      '${updatesDir.path}/domino-counter-update-${safeVersion.isEmpty ? 'latest' : safeVersion}.apk',
    );

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    IOSink? sink;
    try {
      final request = await client.getUrl(Uri.parse(info.downloadUrl));
      request.headers.set(HttpHeaders.userAgentHeader, 'DominoCounter-Android');
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('Download failed (HTTP ${response.statusCode})');
      }

      final total = response.contentLength > 0
          ? response.contentLength
          : (info.apkSizeBytes ?? -1);
      var received = 0;

      sink = targetFile.openWrite();
      await for (final chunk in response) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) {
          onProgress?.call((received / total).clamp(0.0, 1.0));
        } else {
          onProgress?.call(null);
        }
      }
      await sink.flush();
      await sink.close();
      sink = null;
      return targetFile.path;
    } catch (_) {
      await sink?.close();
      if (await targetFile.exists()) {
        try {
          await targetFile.delete();
        } catch (_) {}
      }
      rethrow;
    } finally {
      client.close(force: true);
    }
  }

  Future<String> installApk(String filePath) async {
    final result = await _channel.invokeMethod<String>(
      'installApk',
      {'filePath': filePath},
    );
    return result ?? 'error';
  }
}
