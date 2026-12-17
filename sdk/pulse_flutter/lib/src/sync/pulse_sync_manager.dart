import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:pulse_contract/pulse_contract.dart';

import '../banner_store.dart';
import '../cache/pulse_cache.dart';
import '../network/pulse_http_client.dart';
import '../pulse_config.dart';
import '../pulse_theme.dart';

class PulseUpdateRequiredException implements Exception {
  const PulseUpdateRequiredException({
    required this.screenId,
    required this.minSdk,
    required this.clientSdk,
    required this.message,
  });

  final String screenId;
  final String minSdk;
  final String clientSdk;
  final String message;

  @override
  String toString() => 'PulseUpdateRequiredException($screenId): $message';
}

/// Coordinates manifest-first sync, prefetch, ETag validation, offline fallback,
/// foreground/periodic update triggers, and release-ID following (SDK-3 to SDK-8).
class PulseSyncManager extends ChangeNotifier with WidgetsBindingObserver {
  PulseSyncManager({
    required this.cache,
    required this.bannerStore,
    this.httpClient,
    this.prefetchScreenIds = const [],
    this.updateInterval = const Duration(minutes: 5),
    this.onDiagnostic,
    this.onThemeUpdated,
  });

  final PulseCache cache;
  final BannerDismissStore bannerStore;
  final PulseHttpClient? httpClient;
  final List<String> prefetchScreenIds;
  final Duration updateInterval;
  final PulseDiagnosticCallback? onDiagnostic;
  final void Function(PulseTheme theme)? onThemeUpdated;

  Timer? _timer;
  String? _activeReleaseId;
  bool _started = false;
  bool _disposed = false;
  bool _observerRegistered = false;
  Future<void>? _startFuture;
  Future<void>? _inFlightSync;
  Future<void>? _closeFuture;

  String? get activeReleaseId => _activeReleaseId;
  bool get isDisposed => _disposed;

  Future<void> start() {
    if (_disposed) {
      return Future<void>.error(
        StateError('PulseSyncManager has been disposed.'),
      );
    }
    if (_started) {
      return Future<void>.value();
    }
    final existing = _startFuture;
    if (existing != null) {
      return existing;
    }

    final future = _performStart();
    _startFuture = future;
    future.then(
      (_) {
        if (identical(_startFuture, future)) {
          _startFuture = null;
        }
      },
      onError: (Object _) {
        if (identical(_startFuture, future)) {
          _startFuture = null;
        }
      },
    );
    return future;
  }

  Future<void> _performStart() async {
    try {
      await cache.init();
      if (_disposed) return;

      bannerStore.attachCache(cache);
      await bannerStore.loadFromCache();
      if (_disposed) return;

      // Hydrate last-known-good manifest & theme from cache before initial sync (SDK-8).
      final cachedManifest = await cache.getManifest();
      if (_disposed) return;
      if (cachedManifest != null) {
        final errors = validateManifestJson(cachedManifest.rawJson);
        if (errors.isEmpty) {
          _activeReleaseId = cachedManifest.releaseId;
          _applyTokenSetFromManifestJson(cachedManifest.rawJson);
        } else {
          onDiagnostic?.call(
            PulseDiagnostic(
              code: 'INVALID_CACHED_MANIFEST',
              message: 'Cached manifest failed validation: ${errors.join(' ')}',
              severity: DiagnosticSeverity.warning,
            ),
          );
        }
      }

      if (httpClient != null) {
        if (!_observerRegistered) {
          try {
            WidgetsBinding.instance.addObserver(this);
            _observerRegistered = true;
          } catch (_) {
            // Binding may not be initialized in pure Dart unit tests.
          }
        }

        if (_timer == null && updateInterval > Duration.zero) {
          _timer = Timer.periodic(updateInterval, (_) {
            unawaited(syncNow());
          });
        }

        await syncNow();
        if (_disposed) return;
      }

      _started = true;
    } catch (_) {
      _cleanupLifecycleAndTimer();
      rethrow;
    }
  }

  void _cleanupLifecycleAndTimer() {
    _timer?.cancel();
    _timer = null;
    if (_observerRegistered) {
      try {
        WidgetsBinding.instance.removeObserver(this);
      } catch (_) {}
      _observerRegistered = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(syncNow());
    }
  }

  Future<void> syncNow() {
    if (_inFlightSync != null) return _inFlightSync!;
    _inFlightSync = _performSync().whenComplete(() {
      _inFlightSync = null;
    });
    return _inFlightSync!;
  }

  Future<void> _performSync() async {
    final client = httpClient;
    if (client == null) return;

    final cached = await cache.getManifest();
    final res = await client.fetchManifest(etag: cached?.etag);

    switch (res) {
      case ManifestNotModified():
        return;

      case ManifestFetchError(:final message, :final code):
        onDiagnostic?.call(
          PulseDiagnostic(
            code: code,
            message: message,
            severity: code == 'INVALID_MANIFEST'
                ? DiagnosticSeverity.error
                : DiagnosticSeverity.warning,
          ),
        );
        return;

      case ManifestFetched(:final payload, :final rawJson, :final etag):
        final manifestErrors = validateManifestJson(rawJson);
        if (manifestErrors.isNotEmpty) {
          onDiagnostic?.call(
            PulseDiagnostic(
              code: 'INVALID_MANIFEST',
              message:
                  'Manifest failed validation; keeping last-known-good: ${manifestErrors.join(' ')}',
              severity: DiagnosticSeverity.error,
            ),
          );
          return;
        }

        if (payload.tokenSet != null) {
          final tokenIssues = validateTokenSet(payload.tokenSet);
          if (tokenIssues.isNotEmpty) {
            onDiagnostic?.call(
              PulseDiagnostic(
                code: 'INVALID_TOKEN_SET',
                message:
                    'Manifest tokenSet failed validation; keeping last-known-good manifest and theme.',
                severity: DiagnosticSeverity.error,
              ),
            );
            return;
          }
        }

        if (_disposed) return;

        final prevReleaseId = _activeReleaseId;
        _activeReleaseId = payload.releaseId;

        await cache.putManifest(
          CachedManifest(
            releaseId: payload.releaseId,
            etag: etag,
            rawJson: rawJson,
            updatedAtMs: DateTime.now().millisecondsSinceEpoch,
          ),
        );

        if (_disposed) return;

        if (payload.tokenSet != null) {
          onThemeUpdated?.call(
            PulseTheme.fromTokenSet(TokenSet.fromJson(payload.tokenSet!)),
          );
        }

        // Follow release ID regardless of version ordering (SDK-5).
        if (payload.releaseId != prevReleaseId) {
          final manifestSlugs = payload.screens.map((s) => s.screenId).toSet();
          for (final id in prefetchScreenIds) {
            if (_disposed) return;
            if (manifestSlugs.contains(id)) {
              await _fetchAndCacheScreen(id, releaseId: payload.releaseId);
            }
          }
          if (!_disposed) {
            notifyListeners();
          }
        }
        return;
    }
  }

  Future<String> loadScreen(String screenId) async {
    await start();
    final cached = await cache.getScreen(screenId);
    final client = httpClient;

    // Offline or no remote configured: serve cached screen if available (SDK-8).
    if (client == null) {
      if (cached != null) return cached.rawJson;
      throw StateError('No cached screen found for "$screenId".');
    }

    // If cached screen already matches the active releaseId, return immediately.
    if (cached != null &&
        _activeReleaseId != null &&
        cached.releaseId == _activeReleaseId) {
      return cached.rawJson;
    }

    final fetched = await _fetchAndCacheScreen(
      screenId,
      releaseId: _activeReleaseId,
      existingCached: cached,
    );
    if (fetched != null) {
      return fetched;
    }

    // Fallback to last-known-good cached screen on any failure (SDK-4, SDK-8).
    if (cached != null) {
      return cached.rawJson;
    }

    throw StateError(
      'Unable to load screen "$screenId" from network or cache.',
    );
  }

  Future<String?> _fetchAndCacheScreen(
    String screenId, {
    required String? releaseId,
    CachedScreen? existingCached,
  }) async {
    final client = httpClient;
    if (client == null) return null;

    final cached = existingCached ?? await cache.getScreen(screenId);
    if (_disposed) return null;
    final res = await client.fetchScreen(screenId, etag: cached?.etag);
    if (_disposed) return null;

    switch (res) {
      case ScreenNotModified():
        if (cached != null) {
          await cache.putScreen(
            CachedScreen(
              screenId: cached.screenId,
              releaseId: releaseId,
              etag: cached.etag,
              rawJson: cached.rawJson,
              byteSize: cached.byteSize,
              updatedAtMs: cached.updatedAtMs,
              lastAccessedAtMs: DateTime.now().millisecondsSinceEpoch,
            ),
          );
          return cached.rawJson;
        }
        return null;

      case ScreenUpdateRequired(
        :final minSdk,
        :final clientSdk,
        :final message,
      ):
        onDiagnostic?.call(
          PulseDiagnostic(
            code: 'UPDATE_REQUIRED',
            message: message,
            severity: DiagnosticSeverity.warning,
            screenId: screenId,
          ),
        );
        if (cached != null) {
          return cached.rawJson;
        }
        throw PulseUpdateRequiredException(
          screenId: screenId,
          minSdk: minSdk,
          clientSdk: clientSdk,
          message: message,
        );

      case ScreenFetchError(:final message):
        onDiagnostic?.call(
          PulseDiagnostic(
            code: 'SCREEN_FETCH_ERROR',
            message: message,
            severity: DiagnosticSeverity.warning,
            screenId: screenId,
          ),
        );
        return null;

      case ScreenFetched(:final rawJson, :final etag):
        // SDK-4: Validate before replacing cache!
        final validation = validateScreen(rawJson);
        for (final issue in validation.issues) {
          onDiagnostic?.call(
            PulseDiagnostic(
              code: issue.code,
              message: issue.message,
              severity: issue.severity == IssueSeverity.fatal
                  ? DiagnosticSeverity.error
                  : DiagnosticSeverity.warning,
              componentId: issue.componentId,
              screenId: screenId,
            ),
          );
        }

        if (validation.hasFatalIssues) {
          return null; // Keep last-known-good!
        }

        final now = DateTime.now().millisecondsSinceEpoch;
        await cache.putScreen(
          CachedScreen(
            screenId: screenId,
            releaseId: releaseId,
            etag: etag,
            rawJson: rawJson,
            byteSize: utf8.encode(rawJson).length,
            updatedAtMs: now,
            lastAccessedAtMs: now,
          ),
        );
        return rawJson;
    }
  }

  void _applyTokenSetFromManifestJson(String rawJson) {
    try {
      final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
      final payload = ManifestPayload.fromJson(decoded);
      if (payload.tokenSet != null &&
          validateTokenSet(payload.tokenSet).isEmpty) {
        onThemeUpdated?.call(
          PulseTheme.fromTokenSet(TokenSet.fromJson(payload.tokenSet!)),
        );
      }
    } catch (_) {
      // Ignore malformed cached manifest tokens
    }
  }

  Future<void> close() {
    _disposed = true;
    _cleanupLifecycleAndTimer();
    return _closeFuture ??= cache.close();
  }

  @override
  void dispose() {
    unawaited(close());
    super.dispose();
  }
}
