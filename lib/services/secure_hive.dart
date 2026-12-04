import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_flutter/hive_flutter.dart';

class SecureHive {
  static const String tasksBox = 'tasks_cache_v2';
  static const String photosBox = 'profile_photos_v2';
  static const String _keyName = 'hive_encryption_key';

  /// À appeler une seule fois, dans main()
  static Future<void> init() async {
    await Hive.initFlutter();

    const storage = FlutterSecureStorage();
    var encoded = await storage.read(key: _keyName);
    if (encoded == null) {
      encoded = base64UrlEncode(Hive.generateSecureKey());
      await storage.write(key: _keyName, value: encoded);
    }
    final cipher = HiveAesCipher(base64Url.decode(encoded));

    // Anciennes boîtes non chiffrées : on les supprime
    for (final old in ['tasks_cache', 'profile_photos']) {
      try {
        await Hive.deleteBoxFromDisk(old);
      } catch (_) {}
    }

    await _open(tasksBox, cipher);
    await _open(photosBox, cipher);
  }

  static Future<void> _open(String name, HiveCipher cipher) async {
    try {
      await Hive.openBox<String>(name, encryptionCipher: cipher);
    } catch (_) {
      // Clé perdue ou boîte illisible : on repart d'une boîte vide
      await Hive.deleteBoxFromDisk(name);
      await Hive.openBox<String>(name, encryptionCipher: cipher);
    }
  }
}