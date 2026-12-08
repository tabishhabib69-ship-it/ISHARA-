import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:Signora/screens/uihelper.dart';
import 'package:Signora/screens/Signuppage.dart';
import 'package:Signora/screens/forgotpassword.dart';
import 'package:Signora/screens/main_navigation.dart';
import 'package:Signora/screens/PhoneAuth.dart';
import '../theme/app_colors.dart';
import '../widgets/custom_error_ui.dart';
import '../core/repositories/auth_repository.dart';
import '../core/repositories/auth_repository_impl.dart';

// ---------------------------------------------------------------------------
// Official Google G logo SVG — same paths used in Google's own sign-in button
// ---------------------------------------------------------------------------
const _kGoogleGSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48">
  <path fill="#EA4335" d="M24 9.5c3.54 0 6.71 1.22 9.21 3.6l6.85-6.85C35.9 2.38 30.47 0 24 0 14.62 0 6.51 5.38 2.56 13.22l7.98 6.19C12.43 13.72 17.74 9.5 24 9.5z"/>
  <path fill="#4285F4" d="M46.98 24.55c0-1.57-.15-3.09-.38-4.55H24v9.02h12.94c-.58 2.96-2.26 5.48-4.78 7.18l7.73 6c4.51-4.18 7.09-10.36 7.09-17.65z"/>
  <path fill="#FBBC05" d="M10.53 28.59c-.48-1.45-.76-2.99-.76-4.59s.27-3.14.76-4.59l-7.98-6.19C.92 16.46 0 20.12 0 24c0 3.88.92 7.54 2.56 10.78l7.97-6.19z"/>
  <path fill="#34A853" d="M24 48c6.48 0 11.93-2.13 15.89-5.81l-7.73-6c-2.15 1.45-4.92 2.3-8.16 2.3-6.26 0-11.57-4.22-13.47-9.91l-7.98 6.19C6.51 42.62 14.62 48 24 48z"/>
</svg>
''';

class loginpage extends StatefulWidget {
  const loginpage({super.key});

  @override
  State<loginpage> createState() => _loginpageState();
}

class _loginpageState extends State<loginpage> {
  final TextEditingController emailController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();
  final AuthRepository _authRepo = AuthRepositoryImpl();
  bool _isLoading = false;
  bool _isGoogleLoading = false;
  bool _isGuestLoading = false;
  bool _isPasswordVisible = false;

  Future<void> signInAsGuest() async {
    setState(() => _isGuestLoading = true);
    try {
      await FirebaseAuth.instance.signInAnonymously();
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const MainNavigation()),
      );
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() => _isGuestLoading = false);
      // Firebase reports a disabled Anonymous provider as either code.
      final msg = (e.code == 'operation-not-allowed' ||
              e.code == 'admin-restricted-operation')
          ? 'Guest mode isn\'t enabled yet. Enable Anonymous sign-in in Firebase Console.'
          : (e.message ?? 'Could not continue as guest');
      CustomErrorUI.showSnackBar(context, msg);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isGuestLoading = false);
      CustomErrorUI.showSnackBar(context, 'Could not continue as guest');
    }
  }

  Future<void> login(String email, String password) async {
    if (email.isEmpty || password.isEmpty) {
      CustomErrorUI.showSnackBar(context, "Please enter email and password");
      return;
    }
    setState(() => _isLoading = true);
    final result = await _authRepo.signInWithEmail(email, password);
    if (!mounted) return;
    setState(() => _isLoading = false);
    result.fold(
      (failure) => CustomErrorUI.showSnackBar(context, failure.message),
      (user) {
        // Block entry until the email is verified (Google/Phone are unaffected).
        final fbUser = FirebaseAuth.instance.currentUser;
        if (fbUser != null &&
            fbUser.providerData.any((p) => p.providerId == 'password') &&
            !fbUser.emailVerified) {
          _handleUnverified(fbUser);
        } else {
          Navigator.pushReplacement(context,
              MaterialPageRoute(builder: (_) => const MainNavigation()));
        }
      },
    );
  }

  Future<void> _handleUnverified(User user) async {
    await showDialog(
      context: context,
      builder: (dialogCtx) {
        bool sending = false;
        return StatefulBuilder(
          builder: (ctx, setSt) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            contentPadding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.orange.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.mark_email_unread_rounded,
                      color: Colors.orange, size: 34),
                ),
                const SizedBox(height: 16),
                const Text("Email not verified",
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                Text(
                  "Please verify ${user.email ?? 'your email'} before signing in. Check your inbox for the verification link.",
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, height: 1.5, color: Colors.black54),
                ),
              ],
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        onPressed: sending
                            ? null
                            : () async {
                                setSt(() => sending = true);
                                try {
                                  await user.sendEmailVerification();
                                  if (ctx.mounted) {
                                    CustomErrorUI.showSnackBar(ctx,
                                        'Verification email sent — check inbox & spam',
                                        isError: false);
                                  }
                                } catch (e) {
                                  final msg = e is FirebaseAuthException
                                      ? (e.message ?? e.code)
                                      : e.toString();
                                  if (ctx.mounted) {
                                    CustomErrorUI.showSnackBar(ctx, 'Could not send: $msg');
                                  }
                                }
                                setSt(() => sending = false);
                              },
                        child: sending
                            ? const SizedBox(
                                height: 16, width: 16,
                                child: CircularProgressIndicator(strokeWidth: 2))
                            : const Text("Resend"),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        onPressed: () => Navigator.pop(dialogCtx),
                        child: const Text("OK", style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
    // Ensure no unverified session lingers.
    await FirebaseAuth.instance.signOut();
  }

  Future<void> signInWithGoogle() async {
    setState(() => _isGoogleLoading = true);
    final result = await _authRepo.signInWithGoogle();
    if (!mounted) return;
    setState(() => _isGoogleLoading = false);
    result.fold(
      (failure) => CustomErrorUI.showSnackBar(context, failure.message),
      (user) => Navigator.pushReplacement(
          context, MaterialPageRoute(builder: (_) => const MainNavigation())),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 28),

              const Text(
                "Sign In",
                style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textDark),
              ),
              const SizedBox(height: 5),
              const Text(
                "Enter your credentials to access your account",
                style: TextStyle(color: AppColors.textLight, fontSize: 13),
              ),
              const SizedBox(height: 22),

              UiHelper.customTextField(
                  emailController, "Email Address", Icons.email_outlined, false),
              const SizedBox(height: 12),

              UiHelper.customTextField(
                passwordController,
                "Password",
                Icons.lock_outline_rounded,
                !_isPasswordVisible,
                suffixIcon: IconButton(
                  icon: Icon(_isPasswordVisible
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined),
                  onPressed: () =>
                      setState(() => _isPasswordVisible = !_isPasswordVisible),
                ),
              ),

              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => const ForgotPassword())),
                  style: TextButton.styleFrom(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 0, vertical: 8)),
                  child: const Text("Forgot Password?",
                      style:
                          TextStyle(color: AppColors.primary, fontSize: 13)),
                ),
              ),

              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                    elevation: 0,
                  ),
                  onPressed: _isLoading
                      ? null
                      : () => login(emailController.text.trim(),
                          passwordController.text.trim()),
                  child: _isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2))
                      : const Text("SIGN IN",
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1)),
                ),
              ),

              const SizedBox(height: 14),

              Row(
                children: [
                  const Expanded(child: Divider()),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Text("or continue with",
                        style:
                            TextStyle(color: Colors.grey.shade400, fontSize: 12)),
                  ),
                  const Expanded(child: Divider()),
                ],
              ),

              const SizedBox(height: 14),

              // ── Google Sign In — real official Google G logo ──
              SizedBox(
                width: double.infinity,
                height: 50,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: Colors.grey.shade300),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                    backgroundColor: Colors.white,
                  ),
                  onPressed: _isGoogleLoading ? null : signInWithGoogle,
                  child: _isGoogleLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            SvgPicture.string(_kGoogleGSvg,
                                width: 22, height: 22),
                            const SizedBox(width: 10),
                            const Text(
                              "Continue with Google",
                              style: TextStyle(
                                  color: AppColors.textDark,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14),
                            ),
                          ],
                        ),
                ),
              ),

              const SizedBox(height: 12),

              // ── Continue with Phone ──
              SizedBox(
                width: double.infinity,
                height: 50,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: Colors.grey.shade300),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                    backgroundColor: Colors.white,
                  ),
                  onPressed: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => const PhoneAuth())),
                  icon: const Icon(Icons.phone_rounded,
                      size: 20, color: AppColors.primary),
                  label: const Text(
                    "Continue with Phone",
                    style: TextStyle(
                        color: AppColors.textDark,
                        fontWeight: FontWeight.w600,
                        fontSize: 14),
                  ),
                ),
              ),

              const SizedBox(height: 12),

              // ── Continue as Guest (anonymous) ──
              SizedBox(
                width: double.infinity,
                height: 50,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: Colors.grey.shade300),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                    backgroundColor: Colors.white,
                  ),
                  onPressed: _isGuestLoading ? null : signInAsGuest,
                  icon: _isGuestLoading
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.person_outline_rounded,
                          size: 20, color: AppColors.textMedium),
                  label: const Text(
                    "Continue as Guest",
                    style: TextStyle(
                        color: AppColors.textDark,
                        fontWeight: FontWeight.w600,
                        fontSize: 14),
                  ),
                ),
              ),

              const Spacer(),

              Center(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text("Don't have an account? ",
                        style: TextStyle(color: AppColors.textLight)),
                    GestureDetector(
                      onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const SignupPage())),
                      child: const Text(
                        "Sign Up",
                        style: TextStyle(
                            color: AppColors.primary,
                            fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

}
