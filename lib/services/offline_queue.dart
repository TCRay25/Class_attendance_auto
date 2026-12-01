import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/domain.dart';

class OfflineQueue {
  static const _key = 'gstu_offline_proofs_v1';
  final SharedPreferences _prefs;

  OfflineQueue(this._prefs);

  List<PendingProof> all() {
    final raw = _prefs.getString(_key);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded
          .whereType<Map>()
          .map((item) => PendingProof.fromJson(Map<String, dynamic>.from(item)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  int get count => all().length;

  Future<void> add(PendingProof proof) async {
    final items = all();
    if (items.any((item) => item.id == proof.id)) return;
    items.add(proof);
    await _save(items);
  }

  Future<void> remove(String id) async {
    final items = all()..removeWhere((item) => item.id == id);
    await _save(items);
  }

  Future<void> update(PendingProof proof) async {
    final items = all();
    final index = items.indexWhere((item) => item.id == proof.id);
    if (index < 0) {
      items.add(proof);
    } else {
      items[index] = proof;
    }
    await _save(items);
  }

  Future<void> clear() async {
    await _prefs.remove(_key);
  }

  Future<void> _save(List<PendingProof> items) async {
    await _prefs.setString(
      _key,
      jsonEncode(items.map((item) => item.toJson()).toList()),
    );
  }
}
