import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';

import 'firebase_options.dart';
import 'login.dart';
import 'sign_up.dart';
import 'services/auth_service.dart';
import 'dashboard.dart'; // <-- NUEVO: pantalla de BT

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Log opcional para verificar options en Web
  debugPrint('INIT -> apiKey: ${DefaultFirebaseOptions.web.apiKey}');

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      routes: {
        '/': (_) => Gate(),
        '/login': (_) => const Login(),
        '/signup': (_) => const SignUp(),
        '/dashboard': (_) => const Dashboard(), // <-- NUEVA RUTA
      },
    );
  }
}

class Gate extends StatelessWidget {
  Gate({super.key});
  final _auth = AuthService();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: _auth.onAuthStateChanged,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        if (snap.hasData) return const _Home();
        return const Login();
      },
    );
  }
}

// Home con botón para ir al Dashboard BT y Logout
class _Home extends StatelessWidget {
  const _Home();

  @override
  Widget build(BuildContext context) {
    final auth = AuthService();
    return Scaffold(
      appBar: AppBar(title: const Text('Home')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.pushNamed(context, '/dashboard'),
                child: const Text('Ir al Dashboard Bluetooth'),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () => auth.signOut(),
                child: const Text('Cerrar sesión'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
