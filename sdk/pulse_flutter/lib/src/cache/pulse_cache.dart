/// Cache abstraction and models for Pulse SDK (SDK-4, SDK-5, SDK-7, SDK-8).
library;

class CachedManifest {
  const CachedManifest({
    required this.releaseId,
    required this.etag,
    required this.rawJson,
    required this.updatedAtMs,
  });

  final String? releaseId;
  final String? etag;
  final String rawJson;
  final int updatedAtMs;
}

class CachedScreen {
  const CachedScreen({
    required this.screenId,
    required this.releaseId,
    required this.etag,
    required this.rawJson,
    required this.byteSize,
    required this.updatedAtMs,
    required this.lastAccessedAtMs,
  });

  final String screenId;
  final String? releaseId;
  final String? etag;
  final String rawJson;
  final int byteSize;
  final int updatedAtMs;
  final int lastAccessedAtMs;
}

abstract interface class PulseCache {
  static const int defaultMaxCacheBytes = 10 * 1024 * 1024; // 10 MB (O-07)

  Future<void> init();

  Future<CachedManifest?> getManifest();
  Future<void> putManifest(CachedManifest manifest);

  Future<CachedScreen?> getScreen(String screenId);
  Future<void> putScreen(CachedScreen screen);

  Future<Set<String>> getDismissedBanners();
  Future<void> markBannerDismissed(String bannerId);

  Future<void> clear();
  Future<void> close();
}
