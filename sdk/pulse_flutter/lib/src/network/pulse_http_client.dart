import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:pulse_contract/pulse_contract.dart';

final RegExp _manifestScreenIdRe = RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$');
final RegExp _manifestSemverRe = RegExp(r'^\d+\.\d+\.\d+$');
final RegExp _manifestWhitespaceRe = RegExp(r'\s');

/// Validates a decoded manifest JSON map before caching or applying it.
/// Returns a list of human-readable validation errors (empty when valid).
List<String> validateManifestMap(Map<String, dynamic> json) {
  final errors = <String>[];

  final releaseId = json['releaseId'];
  if (releaseId is! String ||
      releaseId.isEmpty ||
      releaseId.length > 128 ||
      _manifestWhitespaceRe.hasMatch(releaseId)) {
    errors.add(
      'Manifest "releaseId" must be a non-empty identifier without whitespace.',
    );
  }

  if (json.containsKey('tokenSetVersion') && json['tokenSetVersion'] != null) {
    final tsv = json['tokenSetVersion'];
    if (tsv is! int || tsv < 1) {
      errors.add(
        'Manifest "tokenSetVersion" must be a positive integer when present.',
      );
    }
  }

  if (json.containsKey('tokenSet') && json['tokenSet'] != null) {
    final rawTokenSet = json['tokenSet'];
    if (rawTokenSet is! Map) {
      errors.add('Manifest "tokenSet" must be an object when present.');
    } else {
      final tokenIssues = validateTokenSet(
        Map<String, dynamic>.from(rawTokenSet),
      );
      for (final issue in tokenIssues) {
        errors.add('Invalid tokenSet (${issue.path}): ${issue.message}');
      }
    }
  }

  final screens = json['screens'];
  if (screens is! List) {
    errors.add('Manifest "screens" must be a JSON array.');
    return errors;
  }

  final seenScreenIds = <String>{};
  for (var i = 0; i < screens.length; i++) {
    final entry = screens[i];
    if (entry is! Map) {
      errors.add('Manifest screens[$i] must be an object.');
      continue;
    }

    final screenId = entry['screenId'];
    if (screenId is! String || !_manifestScreenIdRe.hasMatch(screenId)) {
      errors.add(
        'Manifest screens[$i].screenId must be a valid slug (lowercase alphanumeric and hyphens).',
      );
    } else if (!seenScreenIds.add(screenId)) {
      errors.add('Manifest contains duplicate screenId "$screenId".');
    }

    final version = entry['version'];
    if (version is! int || version < 1) {
      errors.add('Manifest screens[$i].version must be a positive integer.');
    }

    final minSdk = entry['minSdk'];
    if (minSdk is! String || !_manifestSemverRe.hasMatch(minSdk)) {
      errors.add(
        'Manifest screens[$i].minSdk must be a valid semver string (x.y.z).',
      );
    }
  }

  return errors;
}

/// Validates a raw manifest JSON string.
List<String> validateManifestJson(String rawJson) {
  try {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map) {
      return const ['Manifest payload must be a JSON object.'];
    }
    return validateManifestMap(Map<String, dynamic>.from(decoded));
  } catch (err) {
    return ['Manifest payload is not valid JSON: $err'];
  }
}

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
      tokenSet: json['tokenSet'] is Map
          ? Map<String, dynamic>.from(json['tokenSet'] as Map)
          : null,
      screens: screensRaw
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
  const ManifestFetchError(
    this.message, {
    this.statusCode,
    this.code = 'MANIFEST_SYNC_ERROR',
  });

  final String message;
  final int? statusCode;
  final String code;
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
  }) : baseUrl = baseUrl.endsWith('/')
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

      final Object? decoded;
      try {
        decoded = jsonDecode(res.body);
      } catch (err) {
        return ManifestFetchError(
          'Manifest response is not valid JSON: $err',
          code: 'INVALID_MANIFEST',
        );
      }
      if (decoded is! Map) {
        return const ManifestFetchError(
          'Manifest response is not a JSON object.',
          code: 'INVALID_MANIFEST',
        );
      }
      final manifestMap = Map<String, dynamic>.from(decoded);
      final validationErrors = validateManifestMap(manifestMap);
      if (validationErrors.isNotEmpty) {
        return ManifestFetchError(
          'Invalid manifest: ${validationErrors.join(' ')}',
          code: 'INVALID_MANIFEST',
        );
      }
      return ManifestFetched(
        payload: ManifestPayload.fromJson(manifestMap),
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
