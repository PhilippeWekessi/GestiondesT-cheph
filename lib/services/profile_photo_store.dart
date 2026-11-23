import 'dart:convert';
import 'dart:typed_data';

import 'package:hive_flutter/hive_flutter.dart';

class ProfilePhotoStore {
  static const String _boxName = 'profile_photos';

  /// À appeler dans main(), après TaskCache.init()
  static Future<void> init() async {
    await Hive.openBox<String>(_boxName);
  }

  static Uint8List? load(String email) {
    if (!Hive.isBoxOpen(_boxName)) return null;
    final raw = Hive.box<String>(_boxName).get(email.toLowerCase());
    if (raw == null) return null;
    try {
      return base64Decode(raw);
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(String email, Uint8List bytes) {
    return Hive.box<String>(_boxName).put(
      email.toLowerCase(),
      base64Encode(bytes),
    );
  }
}