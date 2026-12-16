import 'package:flutter/foundation.dart';

/// Tracks dismissed banners per banner ID on the device (SDK-10).
/// In Phase 2 this is in-memory; Phase 4 backs it with persistent cache.
class BannerDismissStore extends ChangeNotifier {
  final Set<String> _dismissedIds = <String>{};

  bool isDismissed(String bannerId) => _dismissedIds.contains(bannerId);

  void dismiss(String bannerId) {
    if (_dismissedIds.add(bannerId)) {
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
