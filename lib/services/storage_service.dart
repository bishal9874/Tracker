import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/alert_location.dart';

/// Persists alert locations to SharedPreferences so they survive app restarts.
class StorageService {
  StorageService._();
  static final StorageService instance = StorageService._();

  static const _key = 'saved_alerts';

  Future<void> saveAlerts(List<AlertLocation> alerts) async {
    final prefs = await SharedPreferences.getInstance();
    final jsonList = alerts.map((a) => jsonEncode(a.toJson())).toList();
    await prefs.setStringList(_key, jsonList);
  }

  Future<List<AlertLocation>> loadAlerts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonList = prefs.getStringList(_key);
      if (jsonList == null) return [];
      return jsonList
          .map((s) => AlertLocation.fromJson(jsonDecode(s)))
          .toList();
    } catch (e) {
      debugPrint('Error loading alerts: $e');
      return [];
    }
  }
}
