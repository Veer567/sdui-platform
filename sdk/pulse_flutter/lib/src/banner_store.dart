import 'dart:async';

import 'package:flutter/foundation.dart';

import 'cache/pulse_cache.dart';

/// Tracks dismissed banners per banner ID on the device (SDK-10).
/// Persists to [PulseCache] when attached.
class BannerDismissStore extends ChangeNotifier {
  final Set<String> _dismissedIds = <String>{};
  PulseCache? _cache;

  void attachCache(PulseCache cache) {
    _cache = cache;
  }

  Future<void> loadFromCache() async {
    final cache = _cache;
    if (cache == null) return;
    final stored = await cache.getDismissedBanners();
    if (stored.isNotEmpty) {
      _dismissedIds.addAll(stored);
      notifyListeners();
    }
  }

  bool isDismissed(String bannerId) => _dismissedIds.contains(bannerId);

  void dismiss(String bannerId) {
    if (_dismissedIds.add(bannerId)) {
      final cache = _cache;
      if (cache != null) {
        unawaited(cache.markBannerDismissed(bannerId));
      }
      notifyListeners();
    }
  }

  void reset() {
    if (_dismissedIds.isNotEmpty) {
      _dismissedIds.clear();
      notifyListeners();
    }
  }
}
