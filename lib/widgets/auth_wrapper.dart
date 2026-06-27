import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:Signora/screens/loginpage.dart';

import '../screens/main_navigation.dart';

class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        // If the connection is active, we can check the user state
        if (snapshot.connectionState == ConnectionState.active) {
          final User? user = snapshot.data;

          if (user == null) {
            // Not logged in → show Login
            return const loginpage();
          }

          // Email/password accounts MUST be verified before entering the app.
          // Google accounts are auto-verified; phone accounts use a synthetic
          // "@signora.app" email and are exempt.
          final email = user.email ?? '';
          final isPhoneAccount = email.endsWith('@signora.app');
          final isPasswordAccount =
              user.providerData.any((p) => p.providerId == 'password');

          if (isPasswordAccount && !isPhoneAccount && !user.emailVerified) {
            // Block unverified account and sign it out (no lingering session).
            WidgetsBinding.instance.addPostFrameCallback((_) {
              FirebaseAuth.instance.signOut();
            });
            return const loginpage();
          }

          return const MainNavigation();
        }

        // Show a loading indicator while checking auth state
        return const Scaffold(
          body: Center(
            child: CircularProgressIndicator(),
          ),
        );
      },
    );
  }
}
