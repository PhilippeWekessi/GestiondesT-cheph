import 'package:flutter/material.dart';

import '../main.dart';
import '../models/user_profile.dart';

class UserAvatar extends StatelessWidget {
  final UserProfile user;
  final double radius;

  const UserAvatar({super.key, required this.user, this.radius = 18});

  @override
  Widget build(BuildContext context) {
    final bytes = user.photoBytes;
    return CircleAvatar(
      radius: radius,
      backgroundColor: const Color(0xFFCFD6EE),
      backgroundImage: bytes != null ? MemoryImage(bytes) : null,
      child: bytes == null
          ? Text(
              user.initials,
              style: TextStyle(
                color: kPrimary,
                fontWeight: FontWeight.bold,
                fontSize: radius * 0.8,
              ),
            )
          : null,
    );
  }
}