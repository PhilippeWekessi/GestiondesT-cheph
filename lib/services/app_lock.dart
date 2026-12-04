import 'package:flutter/material.dart';

import '../models/user_profile.dart';
import '../screens/lock_screen.dart';
import 'auth_service.dart';
import 'biometric_service.dart';

/// Temps passé en arrière-plan avant que l'application se verrouille.
/// Pour tester dans Chrome, mets temporairement Duration(seconds: 10).
const Duration kAutoLockAfter = Duration(minutes: 2);

final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

class AppLock with WidgetsBindingObserver {
  DateTime? _backgroundSince;
  bool _showing = false;

  void start() => WidgetsBinding.instance.addObserver(this);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        _backgroundSince ??= DateTime.now();
      case AppLifecycleState.resumed:
        final since = _backgroundSince;
        _backgroundSince = null;
        if (since != null &&
            DateTime.now().difference(since) >= kAutoLockAfter) {
          _lock();
        }
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  /// Au démarrage : verrouille si la biométrie est activée pour ce compte
  Future<void> lockOnLaunch() async {
    if (!AuthService().isAuthenticated) return;
    final bio = BiometricService();
    final account = await bio.account();
    if (account == null || !await bio.isAvailable()) return;
    if (account.email.toLowerCase() != currentUser.value.email.toLowerCase()) {
      return;
    }
    _lock();
  }

  void _lock() {
    if (_showing || !AuthService().isAuthenticated) return;
    final navigator = rootNavigatorKey.currentState;
    if (navigator == null) return;
    _showing = true;
    navigator
        .push(
          MaterialPageRoute<void>(
            builder: (_) => const LockScreen(),
            fullscreenDialog: true,
          ),
        )
        .whenComplete(() => _showing = false);
  }
}