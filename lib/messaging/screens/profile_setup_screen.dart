import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart' hide Text;
import '../../l10n/text.dart';

import '../../theme/app_colors.dart';
import '../../widgets/custom_error_ui.dart';
import '../../widgets/glass.dart';
import '../models.dart';
import '../social_repository.dart';
import '../widgets/common.dart';

/// Create (first visit) or edit my public messaging profile: name, unique
/// username and bio. Nothing is discoverable until the user saves this.
class ProfileSetupScreen extends StatefulWidget {
  final bool editing;
  const ProfileSetupScreen({super.key, this.editing = false});

  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  final _social = SocialRepository.instance;
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _bio = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  Object? _loadError;
  String? _originalUsername;
  // null = not checked yet / checking
  bool? _available;
  bool _checking = false;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final existing = await _social.myProfile();
      if (existing != null) {
        _name.text = existing.name;
        _username.text = existing.username;
        _bio.text = existing.bio;
        _originalUsername = existing.username;
        _available = true;
      } else {
        final user = FirebaseAuth.instance.currentUser!;
        var name = user.displayName ?? '';
        try {
          final d = await FirebaseFirestore.instance
              .collection('users')
              .doc(user.uid)
              .get();
          name = (d.data()?['name'] as String?)?.trim().isNotEmpty == true
              ? d.data()!['name'] as String
              : name;
        } catch (_) {}
        _name.text = name;
        _username.text = await _social.suggestUsername(
            name.isEmpty ? (user.email?.split('@').first ?? '') : name);
        _available = true;
      }
    } catch (e) {
      _loadError = e;
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _name.dispose();
    _username.dispose();
    _bio.dispose();
    super.dispose();
  }

  void _onUsername(String v) {
    final lower = v.toLowerCase();
    if (lower != v) {
      _username.value = _username.value.copyWith(text: lower);
    }
    _debounce?.cancel();
    if (!SocialRepository.usernamePattern.hasMatch(lower)) {
      setState(() {
        _available = null;
        _checking = false;
      });
      return;
    }
    if (lower == _originalUsername) {
      setState(() => _available = true);
      return;
    }
    setState(() {
      _checking = true;
      _available = null;
    });
    _debounce = Timer(const Duration(milliseconds: 450), () async {
      try {
        final ok = await _social.isUsernameAvailable(lower);
        if (mounted && _username.text == lower) {
          setState(() {
            _available = ok;
            _checking = false;
          });
        }
      } catch (_) {
        if (mounted) setState(() => _checking = false);
      }
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await _social.saveMyProfile(
          name: _name.text, username: _username.text, bio: _bio.text);
      if (!mounted) return;
      CustomErrorUI.showSnackBar(
          context, widget.editing ? 'Profile updated' : 'You are all set!',
          isError: false);
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        CustomErrorUI.showSnackBar(context, friendlyError(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return MessagingScaffold(
      title: widget.editing ? 'Edit messaging profile' : 'Set up messaging',
      body: _loading
          ? const LoadingState()
          : _loadError != null
              ? StateMessage.error(_loadError, onRetry: _load)
              : _form(isDark),
    );
  }

  Widget _form(bool isDark) {
    final unameValid =
        SocialRepository.usernamePattern.hasMatch(_username.text);
    final canSave = !_saving &&
        _name.text.trim().isNotEmpty &&
        unameValid &&
        _available == true;
    final preview = SocialProfile(
      uid: FirebaseAuth.instance.currentUser!.uid,
      name: _name.text.trim().isEmpty ? '?' : _name.text.trim(),
      username: _username.text,
      photoUrl: FirebaseAuth.instance.currentUser?.photoURL,
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        if (!widget.editing)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: GlassCard(
              child: Row(children: [
                const Icon(Icons.forum_rounded,
                    color: AppColors.secondary, size: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Choose how people find you. Others can search your '
                    'name or username, follow you and send a connection '
                    'request. Only accepted connections can message you.',
                    style: poppins(13,
                        color: titleColor(isDark), height: 1.5),
                  ),
                ),
              ]),
            ),
          ),
        Center(child: UserAvatar(profile: preview, size: 92)),
        const SizedBox(height: 20),
        _label('Name', isDark),
        _field(_name, 'Your name', isDark,
            maxLength: 50, onChanged: (_) => setState(() {})),
        const SizedBox(height: 14),
        _label('Username', isDark),
        _field(_username, 'username', isDark,
            maxLength: 20,
            prefix: '@',
            onChanged: _onUsername,
            suffix: _checking
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2)))
                : _available == true && unameValid
                    ? const Icon(Icons.check_circle_rounded,
                        color: AppColors.success)
                    : _available == false
                        ? const Icon(Icons.cancel_rounded,
                            color: AppColors.error)
                        : null),
        Padding(
          padding: const EdgeInsets.only(left: 6, top: 4),
          child: Text(
            !unameValid
                ? '3–20 characters: letters, numbers, "_" or "."'
                : _available == false
                    ? 'That username is taken'
                    : 'People can find you as @${_username.text}',
            style: poppins(12,
                color: !unameValid || _available == false
                    ? AppColors.error
                    : subColor(isDark)),
          ),
        ),
        const SizedBox(height: 14),
        _label('Bio (optional)', isDark),
        _field(_bio, 'e.g. Learning PSL · Karachi', isDark,
            maxLength: 160, maxLines: 3, onChanged: (_) => setState(() {})),
        const SizedBox(height: 24),
        PrimaryButton(
          label: widget.editing ? 'Save changes' : 'Continue',
          icon: Icons.check_rounded,
          busy: _saving,
          onPressed: canSave ? _save : null,
        ),
      ],
    );
  }

  Widget _label(String t, bool isDark) => Padding(
        padding: const EdgeInsets.only(left: 6, bottom: 6),
        child: Text(t,
            style: poppins(13,
                weight: FontWeight.w700, color: titleColor(isDark))),
      );

  Widget _field(TextEditingController c, String hint, bool isDark,
      {int? maxLength,
      int maxLines = 1,
      String? prefix,
      Widget? suffix,
      ValueChanged<String>? onChanged}) {
    return Container(
      decoration: BoxDecoration(
        color: glassFill(isDark),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: glassRim(isDark)),
      ),
      child: TextField(
        controller: c,
        maxLength: maxLength,
        maxLines: maxLines,
        onChanged: onChanged,
        style: poppins(15, color: titleColor(isDark)),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: poppins(14, color: subColor(isDark)),
          prefixText: prefix,
          prefixStyle: poppins(15,
              weight: FontWeight.w700, color: AppColors.primary),
          suffixIcon: suffix,
          counterText: '',
          border: InputBorder.none,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        ),
      ),
    );
  }
}
