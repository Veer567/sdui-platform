import 'pulse_cache.dart';

/// In-memory [PulseCache] implementation for Flutter Web and tests (SDK-7).
class MemoryPulseCache implements PulseCache {
  MemoryPulseCache({this.maxCacheBytes = PulseCache.defaultMaxCacheBytes});

  final int maxCacheBytes;
  CachedManifest? _manifest;
  final Map<String, CachedScreen> _screens = <String, CachedScreen>{};
  final Set<String> _dismissedBanners = <String>{};

  @override
  Future<void> init() async {}

  @override
  Future<CachedManifest?> getManifest() async => _manifest;

  @override
  Future<void> putManifest(CachedManifest manifest) async {
    _manifest = manifest;
  }

  @override
  Future<CachedScreen?> getScreen(String screenId) async {
    final existing = _screens[screenId];
    if (existing == null) return null;
    final updated = CachedScreen(
      screenId: existing.screenId,
      releaseId: existing.releaseId,
      etag: existing.etag,
      rawJson: existing.rawJson,
      byteSize: existing.byteSize,
      updatedAtMs: existing.updatedAtMs,
      lastAccessedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    _screens[screenId] = updated;
    return updated;
  }

  @override
  Future<void> putScreen(CachedScreen screen) async {
    _screens[screen.screenId] = screen;
    _evictIfNeeded(protectedScreenId: screen.screenId);
  }

  void _evictIfNeeded({required String protectedScreenId}) {
    var total = _screens.values.fold<int>(0, (sum, s) => sum + s.byteSize);
    if (total <= maxCacheBytes) return;

    final sorted =
        _screens.values.toList()
          ..sort((a, b) => a.lastAccessedAtMs.compareTo(b.lastAccessedAtMs));

    for (final candidate in sorted) {
      if (total <= maxCacheBytes) break;
      if (candidate.screenId == protectedScreenId && _screens.length == 1) {
        break;
      }
      _screens.remove(candidate.screenId);
      total -= candidate.byteSize;
    }
  }

  @override
  Future<Set<String>> getDismissedBanners() async =>
      Set<String>.from(_dismissedBanners);

  @override
  Future<void> markBannerDismissed(String bannerId) async {
    _dismissedBanners.add(bannerId);
  }

  @override
  Future<void> clear() async {
    _manifest = null;
    _screens.clear();
    _dismissedBanners.clear();
  }

  @override
  Future<void> close() async {}
}
