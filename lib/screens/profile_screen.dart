import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/user_profile.dart';
import '../services/auth_service.dart';
import '../services/biometric_service.dart';
import '../services/profile_photo_store.dart';
import '../utils/password_policy.dart';
import '../widgets/password_field.dart';
import '../widgets/user_avatar.dart';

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
  final _pwdCtrl = TextEditingController();

  Uint8List? _photoBytes;
  bool _biometricAvailable = false;
  bool _biometricEnabled = false;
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
    _loadBiometric();
  }

  @override
  void dispose() {
    _lastNameCtrl.dispose();
    _firstNameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _pwdCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadBiometric() async {
    final bio = BiometricService();
    final available = await bio.isAvailable();
    final account = await bio.account();
    final enabled = account != null &&
        account.email.toLowerCase() == currentUser.value.email.toLowerCase();
    if (!mounted) return;
    setState(() {
      _biometricAvailable = available;
      _biometricEnabled = enabled;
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

  Future<void> _toggleBiometric(bool value) async {
    if (_bioBusy) return;
    setState(() => _bioBusy = true);
    try {
      if (value) {
        final password = await _askPassword();
        if (password == null || password.isEmpty) return;
        final ok = await BiometricService().authenticate(
          'Confirmez avec votre visage ou votre empreinte',
        );
        if (!ok) {
          _snack('Vérification biométrique annulée');
          return;
        }
        await AuthService().enableBiometric(password);
        if (mounted) setState(() => _biometricEnabled = true);
        _snack('Connexion biométrique activée');
      } else {
        await AuthService().disableBiometric();
        if (mounted) setState(() => _biometricEnabled = false);
        _snack('Connexion biométrique désactivée');
      }
    } catch (e) {
      _snack(e is AuthException ? e.message : 'Une erreur est survenue');
    } finally {
      if (mounted) setState(() => _bioBusy = false);
    }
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

    final accountEmail = currentUser.value.email;
    final bytes = _photoBytes;
    if (bytes != null) {
      await ProfilePhotoStore.save(accountEmail, bytes);
    }

    currentUser.value = UserProfile(
      lastName: _lastNameCtrl.text.trim(),
      firstName: _firstNameCtrl.text.trim(),
      email: _emailCtrl.text.trim(),
      phone: _phoneCtrl.text.trim(),
      photoBytes: bytes,
    );

    if (!mounted) return;
    _snack('Profil mis à jour');
    Navigator.pop(context);
  }

  String? _required(String? v, String message) =>
      (v == null || v.trim().isEmpty) ? message : null;

  @override
  Widget build(BuildContext context) {
    // Aperçu de l'avatar avec la photo choisie avant l'enregistrement
    final preview = currentUser.value.copyWith(
      lastName: _lastNameCtrl.text,
      firstName: _firstNameCtrl.text,
      photoBytes: _photoBytes,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Mon profil')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              UserAvatar(user: preview, radius: 55),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickPhoto(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_outlined),
                      label: const Text('Importer'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickPhoto(ImageSource.camera),
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: const Text('Photo'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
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
                      decoration: const InputDecoration(labelText: 'Prénom'),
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
                  if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value)) {
                    return 'Email invalide';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(labelText: 'Téléphone'),
                validator: (v) => _required(v, 'Le téléphone est obligatoire'),
              ),
              const SizedBox(height: 16),
              PasswordField(
                controller: _pwdCtrl,
                label: 'Nouveau mot de passe',
                hint: 'Laisser vide pour ne pas changer',
                validator: (v) {
                  if (v == null || v.isEmpty) return null; // facultatif
                  return validateNewPassword(v);
                },
              ),
              const SizedBox(height: 20),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: _biometricAvailable
                    ? SwitchListTile(
                        value: _biometricEnabled,
                        onChanged: _bioBusy ? null : _toggleBiometric,
                        secondary: const Icon(Icons.fingerprint),
                        title: const Text('Connexion biométrique'),
                        subtitle: const Text(
                          'Visage ou empreinte, selon votre téléphone',
                        ),
                      )
                    : const ListTile(
                        leading: Icon(Icons.fingerprint, color: Colors.black38),
                        title: Text('Connexion biométrique'),
                        subtitle: Text(
                          'Disponible sur un téléphone avec visage ou empreinte enregistrés',
                        ),
                      ),
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _save,
                child: const Text('Enregistrer les modifications'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}