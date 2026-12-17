/// Abstract filesystem screen store interface + factory for conditional
/// `dart:io` vs Flutter Web compilation (SDK-7).
library;

class StoredPayloadRef {
  const StoredPayloadRef({
    required this.relativePath,
    required this.actualByteSize,
    required this.checksum,
  });

  final String relativePath;
  final int actualByteSize;
  final String checksum;
}

abstract interface class FilesystemScreenStore {
  String get rootDirPath;

  Future<void> init();

  Future<StoredPayloadRef> writePayload(String key, String content);

  Future<String?> readPayload(
    String relativePath, {
    required String expectedChecksum,
  });

  Future<void> deleteFile(String relativePath);

  Future<void> clearAll();

  Future<void> disposeTemp();

  /// Returns the absolute file path for [relativePath], for testing/diagnostics.
  String resolveFilePath(String relativePath);
}

String computePayloadChecksum(List<int> bytes) {
  // Deterministic 32-bit FNV-1a + byte-length checksum (safe on all Dart targets).
  var hash = 0x811c9dc5;
  const prime = 0x01000193;
  for (final byte in bytes) {
    hash ^= byte;
    hash = (hash * prime) & 0xFFFFFFFF;
  }
  return '${hash.toRadixString(16).padLeft(8, '0')}_${bytes.length}';
}
