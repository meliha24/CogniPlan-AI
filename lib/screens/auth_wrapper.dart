import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/task_provider.dart';
import 'login_screen.dart';
import 'dashboard_screen.dart';

class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        // ── Still connecting ──────────────────────────────────────────────
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(
              child: CircularProgressIndicator(color: Colors.deepPurple),
            ),
          );
        }

        final taskProvider = Provider.of<TaskProvider>(context, listen: false);

        if (snapshot.hasData && snapshot.data != null) {
          // ── User logged in — start Firestore listener for their tasks ──
          WidgetsBinding.instance.addPostFrameCallback((_) {
            taskProvider.listenToUserTasks(snapshot.data!.uid);
          });
          return const DashboardScreen();
        } else {
          // ── User logged out — stop listener and go to login ────────────
          WidgetsBinding.instance.addPostFrameCallback((_) {
            taskProvider.stopListening();
          });
          return const LoginScreen();
        }
      },
    );
  }
}