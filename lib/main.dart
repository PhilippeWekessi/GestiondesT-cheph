import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'screens/login_screen.dart';
import 'screens/task_list_screen.dart';
import 'services/app_lock.dart';
import 'services/auth_service.dart';
import 'services/secure_hive.dart';

const Color kPrimary = Color(0xFF3F51B5);
const Color kBackground = Color(0xFFF4F6FB);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('fr_FR');
  await SecureHive.init();
  final hasSession = await AuthService().restoreSession();

  final appLock = AppLock()..start();
  WidgetsBinding.instance.addPostFrameCallback((_) => appLock.lockOnLaunch());

  runApp(GestionTachesApp(hasSession: hasSession));
}

class GestionTachesApp extends StatelessWidget {
  const GestionTachesApp({super.key, this.hasSession = false});

  final bool hasSession;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Gestion des Tâches',
      debugShowCheckedModeBanner: false,
      navigatorKey: rootNavigatorKey,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: kPrimary),
        scaffoldBackgroundColor: kBackground,
        appBarTheme: const AppBarTheme(
          backgroundColor: kPrimary,
          foregroundColor: Colors.white,
          centerTitle: false,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: kPrimary,
            minimumSize: const Size.fromHeight(48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: kPrimary,
            minimumSize: const Size.fromHeight(48),
            side: const BorderSide(color: kPrimary),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),
      ),
      home: hasSession ? const TaskListScreen() : const LoginScreen(),
    );
  }
}