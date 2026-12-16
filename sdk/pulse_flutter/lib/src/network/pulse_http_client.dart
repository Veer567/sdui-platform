import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

class ManifestScreenEntry {
  const ManifestScreenEntry({
    required this.screenId,
    required this.version,
    required this.minSdk,
  });

  factory ManifestScreenEntry.fromJson(Map<String, dynamic> json) {
    return ManifestScreenEntry(
      screenId: json['screenId'] as String,
      version: (json['version'] as num).toInt(),
      minSdk: (json['minSdk'] as String?) ?? '1.0.0',
    );
  }

  final String screenId;
  final int version;
  final String minSdk;
}

class ManifestPayload {
  const ManifestPayload({
    required this.releaseId,
    required this.tokenSetVersion,
    required this.tokenSet,
    required this.screens,
  });

  factory ManifestPayload.fromJson(Map<String, dynamic> json) {
    final screensRaw = (json['screens'] as List?) ?? const [];
    return ManifestPayload(
      releaseId: json['releaseId'] as String?,
      tokenSetVersion: (json['tokenSetVersion'] as num?)?.toInt(),
      tokenSet:
          json['tokenSet'] is Map
              ? Map<String, dynamic>.from(json['tokenSet'] as Map)
              : null,
      screens:
          screensRaw
              .map(
                (e) => ManifestScreenEntry.fromJson(
                  Map<String, dynamic>.from(e as Map),
                ),
              )
              .toList(),
    );
  }

  final String? releaseId;
  final int? tokenSetVersion;
  final Map<String, dynamic>? tokenSet;
  final List<ManifestScreenEntry> screens;
}

sealed class ManifestFetchResult {
  const ManifestFetchResult();
}

class ManifestFetched extends ManifestFetchResult {
  const ManifestFetched({
    required this.payload,
    required this.rawJson,
    this.etag,
  });

  final ManifestPayload payload;
  final String rawJson;
  final String? etag;
}

class ManifestNotModified extends ManifestFetchResult {
  const ManifestNotModified();
}

class ManifestFetchError extends ManifestFetchResult {
  const ManifestFetchError(this.message, {this.statusCode});

  final String message;
  final int? statusCode;
}

sealed class ScreenFetchResult {
  const ScreenFetchResult();
}

class ScreenFetched extends ScreenFetchResult {
  const ScreenFetched({required this.rawJson, this.etag});

  final String rawJson;
  final String? etag;
}

class ScreenNotModified extends ScreenFetchResult {
  const ScreenNotModified();
}

class ScreenUpdateRequired extends ScreenFetchResult {
  const ScreenUpdateRequired({
    required this.minSdk,
    required this.clientSdk,
    required this.message,
  });

  final String minSdk;
  final String clientSdk;
  final String message;
}

class ScreenFetchError extends ScreenFetchResult {
  const ScreenFetchError(this.message, {this.statusCode});

  final String message;
  final int? statusCode;
}

/// HTTP client for Pulse SDK delivery endpoints (SDK-3, SDK-12).
class PulseHttpClient {
  PulseHttpClient({
    required String baseUrl,
    required this.sdkKey,
    required this.sdkVersion,
    http.Client? client,
    this.timeout = const Duration(seconds: 10),
  }) : baseUrl =
           baseUrl.endsWith('/')
               ? baseUrl.substring(0, baseUrl.length - 1)
               : baseUrl,
       _client = client ?? http.Client();

  final String baseUrl;
  final String sdkKey;
  final String sdkVersion;
  final http.Client _client;
  final Duration timeout;

  Map<String, String> _headers({String? etag}) => {
    'X-Pulse-Key': sdkKey,
    'X-Pulse-SDK-Version': sdkVersion,
    'Accept': 'application/json',
    if (etag != null && etag.isNotEmpty) 'If-None-Match': etag,
  };

  Future<ManifestFetchResult> fetchManifest({String? etag}) async {
    try {
      final uri = Uri.parse('$baseUrl/v1/sdk/manifest');
      final res = await _client
          .get(uri, headers: _headers(etag: etag))
          .timeout(timeout);

      if (res.statusCode == 304) {
        return const ManifestNotModified();
      }
      if (res.statusCode != 200) {
        return ManifestFetchError(
          'Manifest request failed with HTTP ${res.statusCode}.',
          statusCode: res.statusCode,
        );
      }

      final decoded = jsonDecode(res.body);
      if (decoded is! Map<String, dynamic>) {
        return const ManifestFetchError(
          'Manifest response is not a JSON object.',
        );
      }
      return ManifestFetched(
        payload: ManifestPayload.fromJson(decoded),
        rawJson: res.body,
        etag: res.headers['etag'],
      );
    } catch (err) {
      return ManifestFetchError('Manifest request error: $err');
    }
  }

  Future<ScreenFetchResult> fetchScreen(String screenId, {String? etag}) async {
    try {
      final uri = Uri.parse('$baseUrl/v1/sdk/screens/$screenId');
      final res = await _client
          .get(uri, headers: _headers(etag: etag))
          .timeout(timeout);

      if (res.statusCode == 304) {
        return const ScreenNotModified();
      }
      if (res.statusCode == 426) {
        try {
          final body = jsonDecode(res.body) as Map<String, dynamic>;
          return ScreenUpdateRequired(
            minSdk: (body['minSdk'] as String?) ?? 'unknown',
            clientSdk: (body['clientSdk'] as String?) ?? sdkVersion,
            message:
                (body['message'] as String?) ??
                'App update required for screen "$screenId".',
          );
        } catch (_) {
          return ScreenUpdateRequired(
            minSdk: 'unknown',
            clientSdk: sdkVersion,
            message: 'App update required for screen "$screenId".',
          );
        }
      }
      if (res.statusCode != 200) {
        return ScreenFetchError(
          'Screen "$screenId" request failed with HTTP ${res.statusCode}.',
          statusCode: res.statusCode,
        );
      }

      return ScreenFetched(rawJson: res.body, etag: res.headers['etag']);
    } catch (err) {
      return ScreenFetchError('Screen "$screenId" request error: $err');
    }
  }

  void close() {
    _client.close();
  }
}
