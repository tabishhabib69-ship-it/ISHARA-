import 'package:flutter/cupertino.dart' hide Text;
import 'package:flutter/material.dart' hide Text;
import '../l10n/text.dart';
import '../theme/app_colors.dart';

class UiHelper {

  // ✅ UPDATED TEXT FIELD
  static Widget customTextField(
      TextEditingController controller,
      String text,
      IconData iconData,
      bool toHide, {
        Widget? suffixIcon,
        String? Function(String?)? validator,
        TextInputType? keyboardType,
      }) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF293044),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: TextFormField(
        controller: controller,
        obscureText: toHide,
        validator: validator,
        keyboardType: keyboardType,
        style: TextStyle(
          fontFamily: 'Poppins',
          fontSize: 15,
          fontWeight: FontWeight.w500,
          color: AppColors.textDark,
        ),
        decoration: InputDecoration(
          hintText: text,
          hintStyle: TextStyle(
            color: AppColors.textLight,
            fontSize: 14,
            fontFamily: 'Poppins',
          ),

          // ✅ PREFIX ICON
          prefixIcon: Icon(
            iconData,
            color: AppColors.primary,
            size: 22,
          ),

          // ✅ OPTIONAL SUFFIX ICON
          suffixIcon: suffixIcon,

          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),

          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(
              color: AppColors.primary,
              width: 1.5,
            ),
          ),

          filled: true,
          fillColor: const Color(0xFF293044),

          contentPadding: const EdgeInsets.symmetric(
            vertical: 18,
            horizontal: 20,
          ),
        ),
      ),
    );
  }

  // ✅ UPDATED BUTTON
  static Widget CustomButton(
      VoidCallback onPressed,
      String text, {
        bool isLoading = false,
      }) {
    return Container(
      height: 58,
      width: double.infinity,

      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),

        gradient: const LinearGradient(
          colors: [
            AppColors.primary,
            AppColors.secondary,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),

        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.3),
            blurRadius: 15,
            offset: const Offset(0, 8),
          ),
        ],
      ),

      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,

          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),

        onPressed: isLoading ? null : onPressed,

        child: isLoading
            ? const SizedBox(
          height: 24,
          width: 24,
          child: CircularProgressIndicator(
            color: Colors.white,
            strokeWidth: 2.5,
          ),
        )
            : Text(
          text,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.2,
            color: Colors.white,
            fontFamily: 'Poppins',
          ),
        ),
      ),
    );
  }

  // ✅ ALERT BOX (UNCHANGED)
  static void customAlertBox(BuildContext context, String text) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text("Error"),
          content: Text(text),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context);
              },
              child: const Text("OK"),
            ),
          ],
        );
      },
    );
  }

  // ✅ EXTRA FUNCTIONALITY ADDED FROM TEAM MEMBER
  static Widget glassContainer({
    required Widget child,
    double? width,
    double? height,
  }) {
    return Container(
      width: width,
      height: height,

      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),

        borderRadius: BorderRadius.circular(24),

        border: Border.all(
          color: Colors.white.withValues(alpha: 0.2),
          width: 1.5,
        ),
      ),

      child: child,
    );
  }
}