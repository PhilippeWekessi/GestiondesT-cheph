import 'dart:typed_data';

import 'package:flutter/material.dart';

class UserProfile {
  final String lastName;
  final String firstName;
  final String email;
  final String phone;
  final Uint8List? photoBytes;

  const UserProfile({
    required this.lastName,
    required this.firstName,
    required this.email,
    required this.phone,
    this.photoBytes,
  });

  static const empty = UserProfile(
    lastName: '',
    firstName: '',
    email: '',
    phone: '',
  );

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    final fullName = (json['fullName'] ?? '').toString().trim();
    final nameParts = fullName.split(RegExp(r'\s+'));
    return UserProfile(
      lastName: nameParts.isEmpty ? '' : nameParts.first,
      firstName: nameParts.length < 2 ? '' : nameParts.skip(1).join(' '),
      email: (json['email'] ?? '').toString(),
      phone: (json['phone'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'fullName': '$lastName $firstName'.trim(),
        'email': email,
        'phone': phone,
      };

  String get initials {
    final f = firstName.isNotEmpty ? firstName[0] : '';
    final l = lastName.isNotEmpty ? lastName[0] : '';
    return (f + l).toUpperCase();
  }

  UserProfile copyWith({
    String? lastName,
    String? firstName,
    String? email,
    String? phone,
    Uint8List? photoBytes,
  }) {
    return UserProfile(
      lastName: lastName ?? this.lastName,
      firstName: firstName ?? this.firstName,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      photoBytes: photoBytes ?? this.photoBytes,
    );
  }
}

final ValueNotifier<UserProfile> currentUser = ValueNotifier(
  UserProfile.empty,
);