import 'package:Signora/screens/uihelper.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart' hide Text;
import '../l10n/text.dart';
import '../theme/app_colors.dart';
import '../widgets/custom_error_ui.dart';

class ForgotPassword extends StatefulWidget {
  const ForgotPassword({super.key});

  @override
  State<ForgotPassword> createState() => _ForgotpasswordState();
}

class _ForgotpasswordState extends State<ForgotPassword> {
  TextEditingController emailController = TextEditingController();

  bool _isLoading = false;

  // 🔥 YOUR ORIGINAL BACKEND LOGIC (UNCHANGED)
  forgotpassword(String email) async {
    if (email.isEmpty) {
      CustomErrorUI.showSnackBar(context, "Please enter your email");
      return;
    }

    setState(() => _isLoading = true);

    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);

      if (!mounted) return;
      setState(() => _isLoading = false);

      if (!mounted) return;
      await showDialog(
        context: context,
        builder: (_) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          backgroundColor: const Color(0xFF293044),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: Colors.green.withValues(alpha: 0.1), shape: BoxShape.circle),
                child: const Icon(Icons.mark_email_read_outlined, color: Colors.green, size: 36),
              ),
              const SizedBox(height: 16),
              Text("Reset Email Sent", style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w800, fontSize: 18, color: AppColors.darkBlue)),
              const SizedBox(height: 10),
              Text(
                "We've sent a password reset link to your email address.",
                style: TextStyle(fontFamily: 'Poppins', fontSize: 13, color: AppColors.textLight, height: 1.5),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Colors.amber.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline_rounded, color: Colors.amber, size: 16),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        "Don't see it? Check your Spam or Junk folder. Open the email and tap \"Report not spam\" so future emails arrive in your inbox.",
                        style: TextStyle(fontFamily: 'Poppins', fontSize: 11, color: AppColors.textMedium, height: 1.5),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white, elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                onPressed: () => Navigator.pop(context),
                child: const Text("Got it", style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      );
      if (mounted) Navigator.pop(context);
    } on FirebaseAuthException catch (e) {
      setState(() => _isLoading = false);
      CustomErrorUI.showSnackBar(context, e.message ?? "Something went wrong");
    } catch (e) {
      setState(() => _isLoading = false);
      CustomErrorUI.showSnackBar(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,

      // 🔥 TEAM MEMBER STYLE APPBAR
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: AppColors.darkBlue,
            size: 20,
          ),
          onPressed: () => Navigator.pop(context),
        ),
      ),

      body: Stack(
        children: [
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 40),

                  // 🔥 TITLE (TEAM STYLE)
                  Text(
                    "Forgot Password?",
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w900,
                      color: AppColors.darkBlue,
                      fontFamily: 'Poppins',
                    ),
                  ),

                  const SizedBox(height: 12),

                  Text(
                    "Don't worry! It happens. Please enter the email associated with your account.",
                    style: TextStyle(
                      fontSize: 15,
                      color: AppColors.textLight,
                      fontFamily: 'Poppins',
                      height: 1.6,
                    ),
                  ),

                  const SizedBox(height: 48),

                  // 🔥 TEAM STYLE INPUT FIELD (BUT USING YOUR HELPER)
                  UiHelper.customTextField(
                    emailController,
                    "Email Address",
                    Icons.email_outlined,
                    false,
                  ),

                  const SizedBox(height: 32),

                  // 🔥 TEAM STYLE BUTTON (WITH LOADING)
                  UiHelper.CustomButton(
                        () => forgotpassword(emailController.text.trim()),
                    "SEND RESET LINK",
                    isLoading: _isLoading,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

}