import 'package:flutter/material.dart';

import '../models/user_profile.dart';
import '../services/auth_service.dart';
import '../services/biometric_service.dart';
import '../services/task_cache.dart';
import '../widgets/password_field.dart';
import '../widgets/user_avatar.dart';
import 'login_screen.dart';

class LockScreen extends StatefulWidget {
  const LockScreen({super.key});

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final _pwdCtrl = TextEditingController();
  bool _biometricReady = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _prepareBiometric();
  }

  @override
  void dispose() {
    _pwdCtrl.dispose();
    super.dispose();
  }

  Future<void> _prepareBiometric() async {
    final bio = BiometricService();
    final account = await bio.account();
    final ready = account != null &&
        account.email.toLowerCase() == currentUser.value.email.toLowerCase() &&
        await bio.isAvailable();
    if (!mounted) return;
    setState(() => _biometricReady = ready);
    if (ready) _unlockWithBiometric();
  }

  Future<void> _unlockWithBiometric() async {
    final ok = await BiometricService().authenticate(
      'Déverrouillez Gestion des Tâches',
    );
    if (ok && mounted) Navigator.pop(context);
  }

  Future<void> _unlockWithPassword() async {
    final password = _pwdCtrl.text;
    if (password.isEmpty) {
      setState(() => _error = 'Saisissez votre mot de passe');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AuthService().login(
        email: currentUser.value.email,
        password: password,
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e is AuthException ? e.message : e.toString();
      });
    }
  }

  Future<void> _logout() async {
    try {
      await TaskCache().clear();
      await AuthService().logout();
    } catch (_) {}
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = currentUser.value;
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(child: UserAvatar(user: user, radius: 40)),
                  const SizedBox(height: 16),
                  const Text(
                    'Application verrouillée',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${user.firstName} ${user.lastName}'.trim(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.black54),
                  ),
                  const SizedBox(height: 28),
                  if (_biometricReady) ...[
                    FilledButton.icon(
                      onPressed: _unlockWithBiometric,
                      icon: const Icon(Icons.fingerprint),
                      label: const Text('Déverrouiller avec la biométrie'),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'ou avec votre mot de passe',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.black54),
                    ),
                    const SizedBox(height: 12),
                  ],
                  PasswordField(
                    controller: _pwdCtrl,
                    label: 'Mot de passe',
                    textInputAction: TextInputAction.done,
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _error!,
                      style: const TextStyle(color: Color(0xFFE53935)),
                    ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _busy ? null : _unlockWithPassword,
                    child: _busy
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Déverrouiller'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _logout,
                    child: const Text('Se déconnecter'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}