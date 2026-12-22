import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class OfflineQueueService {
  OfflineQueueService._();

  static final instance = OfflineQueueService._();

  static const _locationUpdatesKey = 'gharvest_offline_location_updates';

  Future<void> enqueueLocationUpdate({
    required Map<String, dynamic> payload,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final pending = prefs.getStringList(_locationUpdatesKey) ?? const [];
    await prefs.setStringList(_locationUpdatesKey, [
      ...pending,
      jsonEncode(payload),
    ]);
  }

  Future<List<Map<String, dynamic>>> getLocationUpdates() async {
    final prefs = await SharedPreferences.getInstance();
    final pending = prefs.getStringList(_locationUpdatesKey) ?? const [];
    return pending
        .map((entry) => jsonDecode(entry) as Map<String, dynamic>)
        .toList();
  }

  Future<void> removeLocationUpdate(Map<String, dynamic> payload) async {
    final prefs = await SharedPreferences.getInstance();
    final pending = prefs.getStringList(_locationUpdatesKey) ?? const [];
    final encoded = jsonEncode(payload);
    final next = pending.where((entry) => entry != encoded).toList();
    await prefs.setStringList(_locationUpdatesKey, next);
  }

  Future<void> clearLocationUpdates() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_locationUpdatesKey);
  }
}
