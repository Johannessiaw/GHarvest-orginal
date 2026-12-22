import 'dart:convert';

import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:flutter_map_cache/flutter_map_cache.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SharedPreferencesCacheStore implements CacheStore {
  static const _keyPrefix = 'gharvest_map_tile_cache_';

  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  @override
  Future<bool> exists(String key) async =>
      (await _prefs).containsKey('$_keyPrefix$key');

  @override
  Future<CacheResponse?> get(String key) async {
    final encoded = (await _prefs).getString('$_keyPrefix$key');
    if (encoded == null) return null;
    return _decode(encoded);
  }

  @override
  Future<List<CacheResponse>> getFromPath(
    RegExp pathPattern, {
    Map<String, String?>? queryParams,
  }) async {
    final prefs = await _prefs;
    final responses = <CacheResponse>[];
    for (final key in prefs.getKeys().where(
      (key) => key.startsWith(_keyPrefix),
    )) {
      final response = _decode(prefs.getString(key)!);
      if (pathExists(response.url, pathPattern, queryParams: queryParams)) {
        responses.add(response);
      }
    }
    return responses;
  }

  @override
  Future<void> set(CacheResponse response) async {
    final prefs = await _prefs;
    await prefs.setString(
      '$_keyPrefix${response.key}',
      jsonEncode(_encode(response)),
    );
  }

  @override
  Future<void> delete(String key, {bool staleOnly = false}) async {
    final prefs = await _prefs;
    final prefsKey = '$_keyPrefix$key';
    if (staleOnly) {
      final encoded = prefs.getString(prefsKey);
      if (encoded != null && _decode(encoded).isStaled()) {
        await prefs.remove(prefsKey);
      }
      return;
    }
    await prefs.remove(prefsKey);
  }

  @override
  Future<void> deleteFromPath(
    RegExp pathPattern, {
    Map<String, String?>? queryParams,
  }) async {
    final prefs = await _prefs;
    final keys = prefs.getKeys().where((key) => key.startsWith(_keyPrefix));
    for (final key in keys) {
      final response = _decode(prefs.getString(key)!);
      if (pathExists(response.url, pathPattern, queryParams: queryParams)) {
        await prefs.remove(key);
      }
    }
  }

  @override
  Future<void> clean({
    CachePriority priorityOrBelow = CachePriority.high,
    bool staleOnly = false,
  }) async {
    final prefs = await _prefs;
    final keys = prefs.getKeys().where((key) => key.startsWith(_keyPrefix));
    for (final key in keys) {
      final response = _decode(prefs.getString(key)!);
      if (response.priority.index <= priorityOrBelow.index &&
          (!staleOnly || response.isStaled())) {
        await prefs.remove(key);
      }
    }
  }

  @override
  Future<void> close() async {}

  @override
  bool pathExists(
    String url,
    RegExp pathPattern, {
    Map<String, String?>? queryParams,
  }) {
    if (!pathPattern.hasMatch(url)) return false;
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    if (queryParams == null) return true;
    for (final entry in queryParams.entries) {
      final values = uri.queryParametersAll[entry.key];
      if (values == null) return false;
      if (entry.value != null && !values.contains(entry.value)) {
        return false;
      }
    }
    return true;
  }

  Map<String, dynamic> _encode(CacheResponse response) => {
    'cache_control': {
      'max_age': response.cacheControl.maxAge,
      'privacy': response.cacheControl.privacy,
      'max_stale': response.cacheControl.maxStale,
      'min_fresh': response.cacheControl.minFresh,
      'must_revalidate': response.cacheControl.mustRevalidate,
      'no_cache': response.cacheControl.noCache,
      'no_store': response.cacheControl.noStore,
      'other': response.cacheControl.other,
    },
    'content': response.content == null
        ? null
        : base64Encode(response.content!),
    'date': response.date?.toIso8601String(),
    'etag': response.eTag,
    'expires': response.expires?.toIso8601String(),
    'headers': response.headers == null
        ? null
        : base64Encode(response.headers!),
    'key': response.key,
    'last_modified': response.lastModified,
    'max_stale': response.maxStale?.toIso8601String(),
    'priority': response.priority.name,
    'request_date': response.requestDate.toIso8601String(),
    'response_date': response.responseDate.toIso8601String(),
    'url': response.url,
    'status_code': response.statusCode,
  };

  CacheResponse _decode(String encoded) {
    final json = jsonDecode(encoded) as Map<String, dynamic>;
    final control = json['cache_control'] as Map<String, dynamic>;
    return CacheResponse(
      cacheControl: CacheControl(
        maxAge: control['max_age'] as int,
        privacy: control['privacy'] as String?,
        maxStale: control['max_stale'] as int,
        minFresh: control['min_fresh'] as int,
        mustRevalidate: control['must_revalidate'] as bool,
        noCache: control['no_cache'] as bool,
        noStore: control['no_store'] as bool,
        other: (control['other'] as List<dynamic>).cast<String>(),
      ),
      content: json['content'] == null
          ? null
          : base64Decode(json['content'] as String),
      date: _parseDate(json['date']),
      eTag: json['etag'] as String?,
      expires: _parseDate(json['expires']),
      headers: json['headers'] == null
          ? null
          : base64Decode(json['headers'] as String),
      key: json['key'] as String,
      lastModified: json['last_modified'] as String?,
      maxStale: _parseDate(json['max_stale']),
      priority: CachePriority.values.byName(json['priority'] as String),
      requestDate: DateTime.parse(json['request_date'] as String),
      responseDate: DateTime.parse(json['response_date'] as String),
      url: json['url'] as String,
      statusCode: json['status_code'] as int,
    );
  }

  DateTime? _parseDate(dynamic value) =>
      value == null ? null : DateTime.parse(value as String);
}

class MapTileCache {
  MapTileCache._();

  static final instance = MapTileCache._();

  late final CachedTileProvider provider = CachedTileProvider(
    store: SharedPreferencesCacheStore(),
    cachePolicy: CachePolicy.forceCache,
    maxStale: const Duration(days: 30),
    hitCacheOnNetworkFailure: true,
  );
}
