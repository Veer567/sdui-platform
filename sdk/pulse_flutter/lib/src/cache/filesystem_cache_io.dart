import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'filesystem_cache_interface.dart';

FilesystemScreenStore createFilesystemScreenStore({
  String? directoryPath,
  bool isTemporary = false,
}) {
  return IoFilesystemScreenStore(
    directoryPath: directoryPath,
    isTemporary: isTemporary,
  );
}

/// Filesystem payload store for mobile [SqlitePulseCache] (SDK-7).
class IoFilesystemScreenStore implements FilesystemScreenStore {
  IoFilesystemScreenStore({String? directoryPath, this.isTemporary = false})
    : _configuredPath = directoryPath;

  final String? _configuredPath;
  final bool isTemporary;

  Directory? _rootDir;
  int _writeSequence = 0;

  @override
  String get rootDirPath => _rootDir?.path ?? _configuredPath ?? '';

  @override
  Future<void> init() async {
    if (_rootDir != null) {
      if (!await _rootDir!.exists()) {
        await _rootDir!.create(recursive: true);
      }
      return;
    }

    final Directory dir;
    if (_configuredPath != null) {
      dir = Directory(_configuredPath);
    } else {
      dir = await Directory.systemTemp.createTemp('pulse_cache_files_');
    }
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final screensDir = Directory(p.join(dir.path, 'screens'));
    if (!await screensDir.exists()) {
      await screensDir.create(recursive: true);
    }
    _rootDir = dir;
  }

  String _safeKeyPrefix(String key) {
    final encoded = base64Url.encode(utf8.encode(key)).replaceAll('=', '');
    return encoded.length > 64 ? encoded.substring(0, 64) : encoded;
  }

  @override
  String resolveFilePath(String relativePath) {
    final root = _rootDir;
    if (root == null) {
      throw StateError('FilesystemScreenStore has not been initialized.');
    }
    final normalized = p.normalize(relativePath);
    if (p.isAbsolute(normalized) ||
        normalized == '..' ||
        normalized.startsWith('..${p.separator}')) {
      throw ArgumentError('Unsafe cache file path: $relativePath');
    }
    return p.join(root.path, normalized);
  }

  @override
  Future<StoredPayloadRef> writePayload(String key, String content) async {
    await init();
    final bytes = utf8.encode(content);
    final checksum = computePayloadChecksum(bytes);
    final seq = ++_writeSequence;
    final ts = DateTime.now().microsecondsSinceEpoch;
    final fileName = '${_safeKeyPrefix(key)}_${ts}_$seq.json';
    final relativePath = p.join('screens', fileName);
    final targetPath = resolveFilePath(relativePath);
    final tempPath = '$targetPath.tmp';

    final tempFile = File(tempPath);
    try {
      await tempFile.writeAsBytes(bytes, flush: true);
      await tempFile.rename(targetPath);
    } catch (_) {
      if (await tempFile.exists()) {
        try {
          await tempFile.delete();
        } catch (_) {}
      }
      rethrow;
    }

    return StoredPayloadRef(
      relativePath: relativePath,
      actualByteSize: bytes.length,
      checksum: checksum,
    );
  }

  @override
  Future<String?> readPayload(
    String relativePath, {
    required String expectedChecksum,
  }) async {
    await init();
    try {
      final path = resolveFilePath(relativePath);
      final file = File(path);
      if (!await file.exists()) {
        return null;
      }
      final bytes = await file.readAsBytes();
      final actualChecksum = computePayloadChecksum(bytes);
      if (actualChecksum != expectedChecksum) {
        return null;
      }
      return utf8.decode(bytes);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> deleteFile(String relativePath) async {
    if (_rootDir == null) return;
    try {
      final file = File(resolveFilePath(relativePath));
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // Safe best-effort file cleanup.
    }
  }

  @override
  Future<void> clearAll() async {
    if (_rootDir == null) return;
    final screensDir = Directory(p.join(_rootDir!.path, 'screens'));
    if (await screensDir.exists()) {
      await screensDir.delete(recursive: true);
    }
    await screensDir.create(recursive: true);
  }

  @override
  Future<void> disposeTemp() async {
    final dir = _rootDir;
    _rootDir = null;
    if (isTemporary && dir != null && await dir.exists()) {
      try {
        await dir.delete(recursive: true);
      } catch (_) {}
    }
  }
}
