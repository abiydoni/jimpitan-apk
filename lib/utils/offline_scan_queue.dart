import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jimpitan/utils/api_service.dart';

/// Mengelola antrean scan QR jimpitan saat perangkat kehilangan sinyal (Mode Offline)
/// beserta cache ringan daftar warga & tarif agar scan tetap jalan di area tanpa sinyal.
class OfflineScanQueue {
  static String _queueKey(String villageId) => 'offline_scan_queue_$villageId';
  static String _usersCacheKey(String villageId) => 'offline_scan_users_$villageId';
  static String _tariffsCacheKey(String villageId) => 'offline_scan_tariffs_$villageId';

  static Future<List<Map<String, dynamic>>> getPending(String villageId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_queueKey(villageId));
      if (raw == null || raw.isEmpty) return [];
      final decoded = json.decode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
      return [];
    } catch (e) {
      debugPrint('OfflineScanQueue.getPending error: $e');
      return [];
    }
  }

  static Future<int> enqueue(
    String villageId,
    Map<String, dynamic> scanDoc,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = await getPending(villageId);
      final id = scanDoc['id']?.toString() ?? '';
      if (id.isNotEmpty && list.any((e) => e['id']?.toString() == id)) {
        return list.length;
      }
      final copy = Map<String, dynamic>.from(scanDoc);
      copy['isPendingOffline'] = true;
      list.add(copy);
      await prefs.setString(_queueKey(villageId), json.encode(list));
      return list.length;
    } catch (e) {
      debugPrint('OfflineScanQueue.enqueue error: $e');
      return 0;
    }
  }

  /// Mencoba mengirim ulang seluruh scan offline yang tertunda ke server.
  static Future<Map<String, int>> syncPending(String villageId) async {
    final list = await getPending(villageId);
    if (list.isEmpty) {
      return {'synced': 0, 'remaining': 0};
    }

    int synced = 0;
    final remaining = <Map<String, dynamic>>[];

    for (final item in list) {
      final payload = Map<String, dynamic>.from(item)
        ..remove('isPendingOffline');
      try {
        final ok = await ApiService.createJimpitanHistory(payload);
        if (ok) {
          synced++;
        } else {
          remaining.add(item);
        }
      } catch (_) {
        remaining.add(item);
      }
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      if (remaining.isEmpty) {
        await prefs.remove(_queueKey(villageId));
      } else {
        await prefs.setString(_queueKey(villageId), json.encode(remaining));
      }
    } catch (e) {
      debugPrint('OfflineScanQueue.syncPending save error: $e');
    }

    return {'synced': synced, 'remaining': remaining.length};
  }

  /// Simpan cache ringan warga (tanpa foto base64 besar) & tarif untuk scan offline.
  static Future<void> saveOfflineLookupCache(
    String villageId,
    List<dynamic> users,
    List<dynamic> tariffs,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final lightUsers = users.whereType<Map>().map((u) {
        return {
          'uid': u['uid'],
          'id': u['id'],
          'name': u['name'],
          'uniqueCode': u['uniqueCode'],
          'kkId': u['kkId'],
          'familyId': u['familyId'],
          'noKK': u['noKK'],
          'status': u['status'],
          'statusHidup': u['statusHidup'],
          'statusHubungan': u['statusHubungan'],
        };
      }).toList();
      await prefs.setString(_usersCacheKey(villageId), json.encode(lightUsers));
      await prefs.setString(_tariffsCacheKey(villageId), json.encode(tariffs));
    } catch (e) {
      debugPrint('saveOfflineLookupCache error: $e');
    }
  }

  static Future<List<dynamic>> loadCachedUsers(String villageId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_usersCacheKey(villageId));
      if (raw == null || raw.isEmpty) return [];
      final decoded = json.decode(raw);
      return decoded is List ? decoded : [];
    } catch (_) {
      return [];
    }
  }

  static Future<List<dynamic>> loadCachedTariffs(String villageId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_tariffsCacheKey(villageId));
      if (raw == null || raw.isEmpty) return [];
      final decoded = json.decode(raw);
      return decoded is List ? decoded : [];
    } catch (_) {
      return [];
    }
  }
}
