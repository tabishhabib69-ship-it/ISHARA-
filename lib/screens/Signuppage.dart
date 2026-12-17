import 'package:Signora/screens/uihelper.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart' hide Text;
import '../l10n/text.dart';

class SignupPage extends StatefulWidget {
  const SignupPage({super.key});

  @override
  State<SignupPage> createState() => _SignupPageState();
}

class _SignupPageState extends State<SignupPage> {
  final TextEditingController emailController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();
  final TextEditingController confirmPasswordController = TextEditingController();

  bool _isLoading = false;
  bool _isPasswordVisible = false;
  bool _isConfirmVisible = false;

  /// ✅ Strong password validation
  bool _isStrongPassword(String password) {
    final regex = RegExp(
      r'^(?=.*[a-z])(?=.*[A-Z])(?=.*\d)(?=.*[@$!%*?&])[A-Za-z\d@$!%*?&]{8,}$',
    );
    return regex.hasMatch(password);
  }

  Future<void> signUp(String email, String password) async {
    final confirmPassword = confirmPasswordController.text.trim();

    // Basic validation
    if (email.isEmpty || password.isEmpty || confirmPassword.isEmpty) {
      UiHelper.customAlertBox(context, "Enter all required fields");
      return;
    }

    if (password != confirmPassword) {
      UiHelper.customAlertBox(context, "Passwords do not match");
      return;
    }

    if (!_isStrongPassword(password)) {
      UiHelper.customAlertBox(
        context,
        "Password must be at least 8 characters and include uppercase, lowercase, number & special character",
      );
      return;
    }

    setState(() => _isLoading = true);

    // ── Step 1: create the account ──────────────────────────────────────────
    UserCredential cred;
    try {
      cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
    } on FirebaseAuthException catch (ex) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      UiHelper.customAlertBox(context, _friendlyAuthError(ex));
      return;
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      UiHelper.customAlertBox(context, "Sign up failed. Please try again.");
      return;
    }

    // ── Step 2: send verification email (non-fatal — account already exists) ─
    bool emailSent = true;
    try {
      await cred.user?.sendEmailVerification();
    } catch (_) {
      emailSent = false; // e.g. transient/reCAPTCHA issue — user can resend on login
    }

    try {
      await FirebaseAuth.instance.signOut();
    } catch (_) {}

    if (!mounted) return;
    setState(() => _isLoading = false);
    _showVerificationSentDialog(email, emailSent);
  }

  String _friendlyAuthError(FirebaseAuthException ex) {
    switch (ex.code) {
      case 'email-already-in-use':
        return "This email is already registered. Please sign in instead.";
      case 'invalid-email':
        return "That email address looks invalid.";
      case 'weak-password':
        return "Password is too weak.";
      case 'network-request-failed':
        return "No internet connection. Please check your network.";
      default:
        return ex.message ?? ex.code;
    }
  }

  void _showVerificationSentDialog(String email, bool emailSent) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        contentPadding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: (emailSent ? Colors.green : Colors.orange).withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                emailSent ? Icons.mark_email_read_rounded : Icons.mark_email_unread_rounded,
                color: emailSent ? Colors.green : Colors.orange,
                size: 34,
              ),
            ),
            const SizedBox(height: 16),
            Text(emailSent ? "Verify your email" : "Account created",
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            Text(
              emailSent
                  ? "We've sent a verification link to:\n$email\n\nOpen it to verify your account, then come back and sign in."
                  : "Your account ($email) was created, but we couldn't send the verification email right now. Tap \"Resend\" on the Sign In screen to try again.",
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, height: 1.5, color: Colors.black54),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                onPressed: () {
                  Navigator.pop(dialogCtx);   // close dialog
                  Navigator.pop(context);     // back to Sign In page
                },
                child: const Text("Go to Sign In",
                    style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF141B2E),

      appBar: AppBar(
        title: const Text("Create Account"),
        centerTitle: true,
        elevation: 0,
        backgroundColor: const Color(0xFF10172A),
        foregroundColor: Colors.white,
      ),

      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 40),

            const Text(
              "Sign Up",
              style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),

            const SizedBox(height: 40),

            UiHelper.customTextField(
              emailController,
              "Email",
              Icons.mail,
              false,
            ),

            const SizedBox(height: 20),

            /// PASSWORD
            UiHelper.customTextField(
              passwordController,
              "Password",
              Icons.lock,
              !_isPasswordVisible,
              suffixIcon: IconButton(
                icon: Icon(
                  _isPasswordVisible
                      ? Icons.visibility_off
                      : Icons.visibility,
                ),
                onPressed: () {
                  setState(() => _isPasswordVisible = !_isPasswordVisible);
                },
              ),
            ),

            const SizedBox(height: 20),

            /// CONFIRM PASSWORD
            UiHelper.customTextField(
              confirmPasswordController,
              "Confirm Password",
              Icons.verified_user,
              !_isConfirmVisible,
              suffixIcon: IconButton(
                icon: Icon(
                  _isConfirmVisible
                      ? Icons.visibility_off
                      : Icons.visibility,
                ),
                onPressed: () {
                  setState(() => _isConfirmVisible = !_isConfirmVisible);
                },
              ),
            ),

            const SizedBox(height: 40),

            UiHelper.CustomButton(
                  () {
                signUp(
                  emailController.text.trim(),
                  passwordController.text.trim(),
                );
              },
              "GET STARTED",
              isLoading: _isLoading,
            ),
          ],
        ),
      ),
    );
  }
}