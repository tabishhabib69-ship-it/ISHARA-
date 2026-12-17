import '../l10n/app_lang.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart' hide Text;
import '../l10n/text.dart';
import 'home_screen.dart';

class OtpScreen extends StatefulWidget {
  final String verificationId;

  const OtpScreen({
    super.key,
    required this.verificationId,
  });

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  final TextEditingController otpController = TextEditingController();

  final FirebaseAuth auth = FirebaseAuth.instance;

  bool loading = false;

  // ================= VERIFY OTP =================
  Future<void> verifyOTP() async {
    String otp = otpController.text.trim();

    // Empty OTP check
    if (otp.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Please Enter OTP"),
        ),
      );
      return;
    }

    // OTP length validation
    if (otp.length != 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Enter Valid 6-Digit OTP"),
        ),
      );
      return;
    }

    setState(() {
      loading = true;
    });

    try {
      // Firebase officially verifies OTP here
      PhoneAuthCredential credential =
      PhoneAuthProvider.credential(
        verificationId: widget.verificationId,
        smsCode: otp,
      );

      // Sign in user with Firebase verified credential
      UserCredential userCredential =
      await auth.signInWithCredential(credential);

      // Check if Firebase authenticated successfully
      if (userCredential.user != null) {

        if (!mounted) return;

        setState(() {
          loading = false;
        });

        // Navigate to Home Page
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => const HomeScreen(),
          ),
        );
      }

    } on FirebaseAuthException catch (e) {

      if (!mounted) return;

      setState(() {
        loading = false;
      });

      String errorMessage = "OTP Verification Failed";

      if (e.code == "invalid-verification-code") {
        errorMessage = "Invalid OTP";
      } else if (e.code == "session-expired") {
        errorMessage = "OTP Expired";
      } else {
        errorMessage = e.message ?? "Authentication Failed";
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(errorMessage),
        ),
      );

    } catch (e) {

      if (!mounted) return;

      setState(() {
        loading = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString()),
        ),
      );
    }
  }

  @override
  void dispose() {
    otpController.dispose();
    super.dispose();
  }

  // ================= UI =================
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("OTP Verification"),
        centerTitle: true,
      ),

      body: Center(
        child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 25, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [

            const Text(
              "We have sent an OTP to your phone number",
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
              ),
            ),

            const SizedBox(height: 25),

            TextField(
              controller: otpController,
              keyboardType: TextInputType.number,
              maxLength: 6,

              decoration: InputDecoration(
                hintText: tl("Enter OTP"),
                counterText: "",
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
            ),

            const SizedBox(height: 25),

            SizedBox(
              width: double.infinity,
              height: 55,

              child: ElevatedButton(
                onPressed: loading ? null : verifyOTP,

                child: loading
                    ? const CircularProgressIndicator(
                  color: Colors.white,
                )
                    : const Text(
                  "Verify OTP",
                  style: TextStyle(
                    fontSize: 16,
                  ),
                ),
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }
}