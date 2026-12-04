import 'dart:convert';
import 'dart:typed_data';

import 'package:hive_flutter/hive_flutter.dart';

import 'secure_hive.dart';

class ProfilePhotoStore {
  static Uint8List? load(String email) {
    if (!Hive.isBoxOpen(SecureHive.photosBox)) return null;
    final raw = Hive.box<String>(SecureHive.photosBox).get(email.toLowerCase());
    if (raw == null) return null;
    try {
      return base64Decode(raw);
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(String email, Uint8List bytes) {
    return Hive.box<String>(SecureHive.photosBox).put(
      email.toLowerCase(),
      base64Encode(bytes),
    );
  }
}