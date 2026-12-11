import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../main.dart';
import '../models/user_profile.dart';
import '../services/auth_service.dart';
import '../services/biometric_service.dart';
import '../services/profile_photo_store.dart';
import '../services/task_cache.dart';
import '../widgets/user_avatar.dart';
import 'change_password_screen.dart';
import 'login_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _picker = ImagePicker();

  late final TextEditingController _lastNameCtrl;
  late final TextEditingController _firstNameCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _phoneCtrl;

  Uint8List? _photoBytes;
  bool _saving = false;

  Set<BiometricMethod> _availableMethods = {};
  BiometricMethod? _activeMethod; // une seule méthode à la fois
  bool _bioBusy = false;

  @override
  void initState() {
    super.initState();
    final u = currentUser.value;
    _lastNameCtrl = TextEditingController(text: u.lastName);
    _firstNameCtrl = TextEditingController(text: u.firstName);
    _emailCtrl = TextEditingController(text: u.email);
    _phoneCtrl = TextEditingController(text: u.phone);
    _photoBytes = u.photoBytes;
    for (final c in [_lastNameCtrl, _firstNameCtrl, _emailCtrl, _phoneCtrl]) {
      c.addListener(() => setState(() {}));
    }
    _loadBiometric();
  }

  @override
  void dispose() {
    _lastNameCtrl.dispose();
    _firstNameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  bool get _infoChanged {
    final u = currentUser.value;
    return _lastNameCtrl.text.trim() != u.lastName ||
        _firstNameCtrl.text.trim() != u.firstName ||
        _emailCtrl.text.trim().toLowerCase() != u.email.toLowerCase() ||
        _phoneCtrl.text.trim() != u.phone;
  }

  bool get _photoChanged => !identical(_photoBytes, currentUser.value.photoBytes);

  bool get _dirty => _infoChanged || _photoChanged;

  Future<void> _loadBiometric() async {
    final bio = BiometricService();
    final methods = await bio.availableMethods();
    final account = await bio.account();
    if (!mounted) return;
    setState(() {
      _availableMethods = methods;
      _activeMethod = (account != null &&
              account.email.toLowerCase() ==
                  currentUser.value.email.toLowerCase())
          ? account.method
          : null;
    });
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<String?> _askPassword() {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirmez votre mot de passe'),
        content: TextField(
          controller: ctrl,
          obscureText: true,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Mot de passe'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Confirmer'),
          ),
        ],
      ),
    );
  }

  /// Active une méthode (la précédente est remplacée) ou désactive la méthode active
  Future<void> _toggleBiometric(BiometricMethod method, bool value) async {
    if (_bioBusy) return;
    setState(() => _bioBusy = true);
    try {
      if (value) {
        final password = await _askPassword();
        if (password == null || password.isEmpty) return;
        final ok = await BiometricService().authenticate(
          method == BiometricMethod.fingerprint
              ? 'Confirmez avec votre empreinte digitale'
              : 'Confirmez avec votre visage',
        );
        if (!ok) {
          _snack('Vérification biométrique annulée');
          return;
        }
        await AuthService().enableBiometric(password, method);
        if (mounted) setState(() => _activeMethod = method);
        _snack(
          method == BiometricMethod.fingerprint
              ? 'Connexion par empreinte digitale activée'
              : 'Connexion par visage activée',
        );
      } else {
        await AuthService().disableBiometric();
        if (mounted) setState(() => _activeMethod = null);
        _snack('Connexion biométrique désactivée');
      }
    } catch (e) {
      _snack(e is AuthException ? e.message : 'Une erreur est survenue');
    } finally {
      if (mounted) setState(() => _bioBusy = false);
    }
  }

  /// Menu du bas : prendre une photo ou importer depuis la galerie
  Future<void> _choosePhotoSource() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Prendre une photo'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Importer depuis la galerie'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (source != null) await _pickPhoto(source);
  }

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final file = await _picker.pickImage(
        source: source,
        maxWidth: 800,
        imageQuality: 85,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() => _photoBytes = bytes);
    } catch (_) {
      _snack("Impossible d'accéder à la photo");
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    var photoWarning = false;
    try {
      if (_infoChanged) {
        await AuthService().updateProfile(
          fullName:
              '${_lastNameCtrl.text.trim()} ${_firstNameCtrl.text.trim()}',
          phone: _phoneCtrl.text.trim(),
          email: _emailCtrl.text.trim(),
        );
      }
      final bytes = _photoBytes;
      if (bytes != null && _photoChanged) {
        await ProfilePhotoStore.save(currentUser.value.email, bytes);
        currentUser.value = currentUser.value.copyWith(photoBytes: bytes);
        try {
          await AuthService().uploadPhoto(bytes);
        } catch (_) {
          photoWarning = true; // gardée sur cet appareil seulement
        }
      }
      if (!mounted) return;
      _snack(
        photoWarning
            ? "Profil mis à jour, mais la photo n'a pas pu être envoyée au serveur"
            : 'Profil mis à jour',
      );
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _snack(e is AuthException ? e.message : 'Une erreur est survenue');
    }
  }

  Future<bool> _confirm({
    required String title,
    required String message,
    required String confirmLabel,
    bool danger = false,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              confirmLabel,
              style: TextStyle(
                color: danger ? const Color(0xFFE53935) : null,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
    return result == true;
  }

  Future<void> _logout() async {
    final ok = await _confirm(
      title: 'Se déconnecter',
      message: 'Voulez-vous vraiment vous déconnecter ?',
      confirmLabel: 'Se déconnecter',
      danger: true,
    );
    if (!ok) return;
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

  String? _required(String? v, String message) =>
      (v == null || v.trim().isEmpty) ? message : null;

  Widget _card(List<Widget> children) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }

  Widget _sectionTitle(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: Colors.black54,
          letterSpacing: 0.4,
        ),
      ),
    );
  }

  /// Une ligne par méthode : coche verte quand elle est active
  Widget _methodTile(BiometricMethod method) {
    final isFingerprint = method == BiometricMethod.fingerprint;
    final available = _availableMethods.contains(method);
    final active = _activeMethod == method;

    final String subtitle;
    if (kIsWeb) {
      subtitle =
          "Disponible dans l'application Android installée, pas dans le navigateur";
    } else if (!available) {
      subtitle = 'Non disponible sur cet appareil';
    } else if (active) {
      subtitle = 'Activée : proposée sur la page de connexion';
    } else {
      subtitle = 'Une seule méthode peut être activée à la fois';
    }

    return SwitchListTile(
      value: active,
      onChanged: (!available || _bioBusy)
          ? null
          : (v) => _toggleBiometric(method, v),
      secondary: Icon(
        active
            ? Icons.check_circle
            : (isFingerprint ? Icons.fingerprint : Icons.face),
        color: active
            ? const Color(0xFF43A047)
            : (available ? null : Colors.black38),
      ),
      title: Text(
        isFingerprint ? 'Connexion par empreinte digitale' : 'Connexion par visage',
      ),
      subtitle: Text(subtitle),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Aperçu de l'avatar avec la photo choisie avant l'enregistrement
    final preview = currentUser.value.copyWith(
      lastName: _lastNameCtrl.text,
      firstName: _firstNameCtrl.text,
      photoBytes: _photoBytes,
    );
    final fullName =
        '${_firstNameCtrl.text.trim()} ${_lastNameCtrl.text.trim()}'.trim();

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final leave = await _confirm(
          title: 'Modifications non enregistrées',
          message: 'Voulez-vous quitter sans enregistrer vos modifications ?',
          confirmLabel: 'Quitter',
          danger: true,
        );
        if (leave && mounted) Navigator.pop(context);
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Mon profil')),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: GestureDetector(
                    onTap: _choosePhotoSource,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        UserAvatar(user: preview, radius: 55),
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: kPrimary,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 3),
                            ),
                            child: const Icon(
                              Icons.photo_camera,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  fullName,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  currentUser.value.email,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.black54),
                ),
                _sectionTitle('INFORMATIONS PERSONNELLES'),
                _card([
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _lastNameCtrl,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(labelText: 'Nom'),
                          validator: (v) => _required(v, 'Nom requis'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: _firstNameCtrl,
                          textInputAction: TextInputAction.next,
                          decoration:
                              const InputDecoration(labelText: 'Prénom'),
                          validator: (v) => _required(v, 'Prénom requis'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(labelText: 'Email'),
                    validator: (v) {
                      final value = v?.trim() ?? '';
                      if (value.isEmpty) return "L'email est obligatoire";
                      if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                          .hasMatch(value)) {
                        return 'Email invalide';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _phoneCtrl,
                    keyboardType: TextInputType.phone,
                    textInputAction: TextInputAction.done,
                    decoration: const InputDecoration(labelText: 'Téléphone'),
                    validator: (v) =>
                        _required(v, 'Le téléphone est obligatoire'),
                  ),
                ]),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: (_dirty && !_saving) ? _save : null,
                  child: _saving
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Enregistrer les modifications'),
                ),
                _sectionTitle('SÉCURITÉ'),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.lock_outline),
                        title: const Text('Changer le mot de passe'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const ChangePasswordScreen(),
                          ),
                        ),
                      ),
                      const Divider(height: 1),
                      _methodTile(BiometricMethod.fingerprint),
                      const Divider(height: 1),
                      _methodTile(BiometricMethod.face),
                    ],
                  ),
                ),
                const SizedBox(height: 28),
                OutlinedButton.icon(
                  onPressed: _logout,
                  icon: const Icon(Icons.logout),
                  label: const Text('Se déconnecter'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFE53935),
                    side: const BorderSide(color: Color(0xFFE53935)),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}