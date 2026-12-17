import '../l10n/app_lang.dart';
import 'package:flutter/material.dart' hide Text;
import '../l10n/text.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../theme/app_colors.dart';
import '../widgets/custom_error_ui.dart';
import 'main_navigation.dart';

class _Country {
  final String name;
  final String flag;
  final String code;
  const _Country(this.name, this.flag, this.code);
}

const _countries = [
  _Country('Pakistan', '🇵🇰', '+92'),
  _Country('United States', '🇺🇸', '+1'),
  _Country('United Kingdom', '🇬🇧', '+44'),
  _Country('United Arab Emirates', '🇦🇪', '+971'),
  _Country('Saudi Arabia', '🇸🇦', '+966'),
  _Country('India', '🇮🇳', '+91'),
  _Country('Bangladesh', '🇧🇩', '+880'),
  _Country('Afghanistan', '🇦🇫', '+93'),
  _Country('Turkey', '🇹🇷', '+90'),
  _Country('Qatar', '🇶🇦', '+974'),
  _Country('Kuwait', '🇰🇼', '+965'),
  _Country('Bahrain', '🇧🇭', '+973'),
  _Country('Oman', '🇴🇲', '+968'),
  _Country('Malaysia', '🇲🇾', '+60'),
  _Country('Singapore', '🇸🇬', '+65'),
  _Country('Indonesia', '🇮🇩', '+62'),
  _Country('China', '🇨🇳', '+86'),
  _Country('Japan', '🇯🇵', '+81'),
  _Country('South Korea', '🇰🇷', '+82'),
  _Country('Australia', '🇦🇺', '+61'),
  _Country('Canada', '🇨🇦', '+1'),
  _Country('Germany', '🇩🇪', '+49'),
  _Country('France', '🇫🇷', '+33'),
  _Country('Italy', '🇮🇹', '+39'),
  _Country('Spain', '🇪🇸', '+34'),
  _Country('Netherlands', '🇳🇱', '+31'),
  _Country('Egypt', '🇪🇬', '+20'),
  _Country('Nigeria', '🇳🇬', '+234'),
  _Country('South Africa', '🇿🇦', '+27'),
  _Country('Brazil', '🇧🇷', '+55'),
];

class PhoneAuth extends StatefulWidget {
  const PhoneAuth({super.key});

  @override
  State<PhoneAuth> createState() => _PhoneAuthPageState();
}

class _PhoneAuthPageState extends State<PhoneAuth> {
  final _phoneCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  final _searchCtrl = TextEditingController();

  _Country _selectedCountry = _countries[0]; // Default: Pakistan
  bool _isCodeSent = false;
  bool _isLoading = false;
  String? _verificationId;
  int? _resendToken;

  String get _fullPhone => '${_selectedCountry.code}${_phoneCtrl.text.trim()}';

  Future<void> _pickCountry() async {
    _searchCtrl.clear();
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CountryPickerSheet(
        searchCtrl: _searchCtrl,
        selected: _selectedCountry,
        onSelect: (c) {
          setState(() => _selectedCountry = c);
          Navigator.pop(context);
        },
      ),
    );
  }

  Future<void> _handleSendOtp() async {
    final number = _phoneCtrl.text.trim();
    if (number.isEmpty || number.length < 7) {
      CustomErrorUI.showSnackBar(context, 'Enter a valid phone number');
      return;
    }
    setState(() => _isLoading = true);

    await FirebaseAuth.instance.verifyPhoneNumber(
      phoneNumber: _fullPhone,
      timeout: const Duration(seconds: 60),
      forceResendingToken: _resendToken,
      // Android can auto-read the SMS and sign in without manual entry
      verificationCompleted: (PhoneAuthCredential credential) async {
        try {
          await _signInWithPhoneCredential(credential);
        } catch (_) {}
      },
      verificationFailed: (FirebaseAuthException e) {
        if (!mounted) return;
        setState(() => _isLoading = false);
        CustomErrorUI.showSnackBar(context, _phoneError(e));
      },
      codeSent: (String verificationId, int? resendToken) {
        if (!mounted) return;
        setState(() {
          _verificationId = verificationId;
          _resendToken = resendToken;
          _isLoading = false;
          _isCodeSent = true;
        });
        CustomErrorUI.showSnackBar(context, 'Code sent to $_fullPhone', isError: false);
      },
      codeAutoRetrievalTimeout: (String verificationId) {
        _verificationId = verificationId;
      },
    );
  }

  Future<void> _handleVerifyOtp() async {
    final otp = _otpCtrl.text.trim();
    if (otp.length != 6) {
      CustomErrorUI.showSnackBar(context, 'Please enter the 6-digit code');
      return;
    }
    if (_verificationId == null) {
      CustomErrorUI.showSnackBar(context, 'Please request a code first');
      return;
    }
    setState(() => _isLoading = true);
    try {
      final credential = PhoneAuthProvider.credential(
        verificationId: _verificationId!,
        smsCode: otp,
      );
      await _signInWithPhoneCredential(credential);
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      CustomErrorUI.showSnackBar(context, _phoneError(e));
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      CustomErrorUI.showSnackBar(context, 'Verification failed. Please try again.');
    }
  }

  Future<void> _signInWithPhoneCredential(PhoneAuthCredential credential) async {
    final cred = await FirebaseAuth.instance.signInWithCredential(credential);
    final user = cred.user;
    if (user == null) throw Exception('Sign in returned null user');
    // Best-effort: store the phone number
    try {
      await FirebaseFirestore.instance.collection('users').doc(user.uid)
          .set({'phone': _fullPhone, 'uid': user.uid}, SetOptions(merge: true));
    } catch (_) {}
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(context,
        MaterialPageRoute(builder: (_) => const MainNavigation()), (r) => false);
  }

  String _phoneError(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-phone-number':
        return 'That phone number looks invalid.';
      case 'invalid-verification-code':
        return 'Incorrect code. Please check and try again.';
      case 'session-expired':
        return 'The code expired. Please request a new one.';
      case 'too-many-requests':
        return 'Too many attempts. Please try again later.';
      case 'quota-exceeded':
        return 'Daily SMS limit reached. Try later or use a Firebase test number.';
      case 'missing-client-identifier':
      case 'app-not-authorized':
        return 'App verification failed — check the SHA fingerprints in Firebase.';
      default:
        return e.message ?? 'Phone sign-in failed (${e.code}).';
    }
  }

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _otpCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF10172A) : AppColors.background;
    final cardBg = isDark ? const Color(0xFF293044) : Colors.white;
    final textColor = isDark ? Colors.white : AppColors.darkBlue;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: Icon(Icons.arrow_back_ios_new_rounded,
              color: isDark ? Colors.white : AppColors.darkBlue, size: 20),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 20),

              // Icon
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF7567F8), Color(0xFF5646D8)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Icon(Icons.phone_android_rounded, color: Colors.white, size: 30),
              ),
              const SizedBox(height: 24),

              Text(
                _isCodeSent ? 'Verify OTP' : 'Enter your number',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  color: textColor,
                  fontFamily: 'Poppins',
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _isCodeSent
                    ? "Enter the 6-digit code sent to\n$_fullPhone"
                    : "We'll send you a verification code via SMS.",
                style: TextStyle(
                  fontSize: 14,
                  color: isDark ? Colors.white54 : AppColors.textLight,
                  fontFamily: 'Poppins',
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 36),

              if (!_isCodeSent) ...[
                // Label
                Text(
                  'Phone number',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white70 : AppColors.darkBlue,
                    fontFamily: 'Poppins',
                  ),
                ),
                const SizedBox(height: 10),

                // Phone input row
                Container(
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isDark ? Colors.white12 : Colors.grey.shade200,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: isDark ? 0.15 : 0.04),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      // Country code picker button
                      GestureDetector(
                        onTap: _pickCountry,
                        child: Container(
                          height: 58,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            border: Border(
                              right: BorderSide(
                                color: isDark ? Colors.white12 : Colors.grey.shade200,
                              ),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(_selectedCountry.flag,
                                  style: const TextStyle(fontSize: 22)),
                              const SizedBox(width: 8),
                              Text(
                                _selectedCountry.code,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? Colors.white : AppColors.darkBlue,
                                  fontFamily: 'Poppins',
                                )),
                              const SizedBox(width: 4),
                              Icon(Icons.keyboard_arrow_down_rounded,
                                  size: 18,
                                  color: isDark ? Colors.white54 : Colors.grey.shade500),
                            ],
                          ),
                        ),
                      ),

                      // Number field
                      Expanded(
                        child: TextField(
                          controller: _phoneCtrl,
                          keyboardType: TextInputType.phone,
                          maxLength: 13,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(13),
                          ],
                          style: TextStyle(
                            fontSize: 16,
                            fontFamily: 'Poppins',
                            color: isDark ? Colors.white : AppColors.darkBlue,
                          ),
                          decoration: InputDecoration(
                            counterText: '',
                            border: InputBorder.none,
                            hintText: tl('3XX XXXXXXX'),
                            hintStyle: TextStyle(
                              fontSize: 15,
                              color: isDark ? Colors.white30 : Colors.grey.shade400,
                              fontFamily: 'Poppins',
                            ),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(Icons.shield_outlined, size: 14,
                        color: isDark ? Colors.white38 : Colors.grey.shade400),
                    const SizedBox(width: 6),
                    Flexible(child: Text(
                      'Your number stays private. Used only for sign in.',
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? Colors.white38 : Colors.grey.shade500,
                        fontFamily: 'Poppins',
                      ), overflow: TextOverflow.ellipsis, maxLines: 2)),
                  ],
                ),
              ] else ...[
                // OTP input
                Container(
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.primary, width: 1.5),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.1),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: TextField(
                    controller: _otpCtrl,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 12,
                      color: isDark ? Colors.white : AppColors.darkBlue,
                      fontFamily: 'Poppins',
                    ),
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      counterText: '',
                      hintText: tl('• • • • • •'),
                      hintStyle: TextStyle(
                        fontSize: 20,
                        letterSpacing: 8,
                        color: isDark ? Colors.white24 : Colors.grey.shade300,
                      ),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 20),
                    ),
                    onChanged: (val) {
                      if (val.length == 6) FocusScope.of(context).unfocus();
                    },
                  ),
                ),
              ],

              const SizedBox(height: 32),

              // Main CTA
              SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  onPressed: _isLoading
                      ? null
                      : (_isCodeSent ? _handleVerifyOtp : _handleSendOtp),
                  child: _isLoading
                      ? const SizedBox(
                          width: 22, height: 22,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                        )
                      : Text(
                          _isCodeSent ? 'Verify & Sign In' : 'Send Code',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            fontFamily: 'Poppins',
                          ),
                        ),
                ),
              ),

              if (_isCodeSent) ...[
                const SizedBox(height: 16),
                Center(
                  child: TextButton(
                    onPressed: () => setState(() {
                      _isCodeSent = false;
                      _otpCtrl.clear();
                    }),
                    child: const Text(
                      'Change Phone Number',
                      style: TextStyle(
                        color: AppColors.primary,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'Poppins',
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Country Picker Sheet ────────────────────────────────────────────────────

class _CountryPickerSheet extends StatefulWidget {
  final TextEditingController searchCtrl;
  final _Country selected;
  final void Function(_Country) onSelect;

  const _CountryPickerSheet({
    required this.searchCtrl,
    required this.selected,
    required this.onSelect,
  });

  @override
  State<_CountryPickerSheet> createState() => _CountryPickerSheetState();
}

class _CountryPickerSheetState extends State<_CountryPickerSheet> {
  String _query = '';

  List<_Country> get _filtered {
    if (_query.isEmpty) return _countries;
    final q = _query.toLowerCase();
    return _countries
        .where((c) => c.name.toLowerCase().contains(q) || c.code.contains(q))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF293044) : Colors.white;
    final textColor = isDark ? Colors.white : AppColors.darkBlue;

    return Container(
      height: MediaQuery.of(context).size.height * 0.75,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          // Handle
          const SizedBox(height: 12),
          Center(
            child: Container(
              width: 40, height: 4,
              decoration: BoxDecoration(
                color: isDark ? Colors.white24 : Colors.grey.shade300,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Title
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              'Select Country',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: textColor,
                fontFamily: 'Poppins',
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Search
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF10172A) : const Color(0xFF141B2E),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isDark ? Colors.white12 : Colors.grey.shade200,
                ),
              ),
              child: TextField(
                controller: widget.searchCtrl,
                onChanged: (v) => setState(() => _query = v),
                style: TextStyle(
                  color: textColor,
                  fontFamily: 'Poppins',
                  fontSize: 14,
                ),
                decoration: InputDecoration(
                  hintText: tl('Search country or code...'),
                  hintStyle: TextStyle(
                    color: isDark ? Colors.white30 : Colors.grey.shade400,
                    fontFamily: 'Poppins',
                    fontSize: 13,
                  ),
                  prefixIcon: Icon(Icons.search_rounded,
                      color: isDark ? Colors.white30 : Colors.grey.shade400, size: 20),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 13),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),

          // List
          Expanded(
            child: ListView.builder(
              physics: const BouncingScrollPhysics(),
              itemCount: _filtered.length,
              itemBuilder: (ctx, i) {
                final c = _filtered[i];
                final isSelected = c.code == widget.selected.code && c.name == widget.selected.name;
                return InkWell(
                  onTap: () => widget.onSelect(c),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppColors.primary.withValues(alpha: 0.08)
                          : Colors.transparent,
                    ),
                    child: Row(
                      children: [
                        Text(c.flag, style: const TextStyle(fontSize: 24)),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            c.name,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                              color: isSelected ? AppColors.primary : textColor,
                              fontFamily: 'Poppins',
                            ),
                          ),
                        ),
                        Text(
                          c.code,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: isSelected
                                ? AppColors.primary
                                : (isDark ? Colors.white54 : Colors.grey.shade500),
                            fontFamily: 'Poppins',
                          ),
                        ),
                        if (isSelected) ...[
                          const SizedBox(width: 8),
                          const Icon(Icons.check_circle_rounded,
                              color: AppColors.primary, size: 18),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
