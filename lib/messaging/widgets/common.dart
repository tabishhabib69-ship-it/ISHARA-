import '../../l10n/app_lang.dart';
import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart' hide Text;
import '../../l10n/text.dart';

import '../../theme/app_colors.dart';
import '../../widgets/glass.dart';
import '../models.dart';

// ─── Text helpers ───────────────────────────────────────────────────────────

String _two(int n) => n.toString().padLeft(2, '0');

String clockTime(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  return '$h:${_two(t.minute)} ${t.hour < 12 ? 'AM' : 'PM'}';
}

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
];

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Conversation-list stamp: time today, "Yesterday", weekday, or date.
String listStamp(DateTime? t) {
  if (t == null) return '';
  final now = DateTime.now();
  if (_sameDay(t, now)) return clockTime(t);
  if (_sameDay(t, now.subtract(const Duration(days: 1)))) return 'Yesterday';
  if (now.difference(t).inDays < 7) {
    return const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][t.weekday - 1];
  }
  return '${t.day} ${_months[t.month - 1]}${t.year != now.year ? ' ${t.year}' : ''}';
}

/// Day separator label inside a chat.
String dayLabel(DateTime t) {
  final now = DateTime.now();
  if (_sameDay(t, now)) return 'Today';
  if (_sameDay(t, now.subtract(const Duration(days: 1)))) return 'Yesterday';
  return '${t.day} ${_months[t.month - 1]} ${t.year}';
}

String presenceLabel(SocialProfile p) {
  if (p.isOnlineNow) return 'Online';
  final t = p.lastSeen;
  if (t == null) return 'Offline';
  final now = DateTime.now();
  final diff = now.difference(t);
  if (diff.inMinutes < 1) return 'Last seen just now';
  if (diff.inMinutes < 60) return 'Last seen ${diff.inMinutes} min ago';
  if (_sameDay(t, now)) return 'Last seen today at ${clockTime(t)}';
  if (_sameDay(t, now.subtract(const Duration(days: 1)))) {
    return 'Last seen yesterday at ${clockTime(t)}';
  }
  return 'Last seen ${t.day} ${_months[t.month - 1]}';
}

TextStyle poppins(double size,
        {FontWeight weight = FontWeight.w500, Color? color, double? height}) =>
    TextStyle(
        fontFamily: 'Poppins',
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: height);

Color titleColor(bool isDark) => isDark ? Colors.white : AppColors.darkBlue;
Color subColor(bool isDark) => isDark ? Colors.white60 : AppColors.textLight;

// ─── Avatar ─────────────────────────────────────────────────────────────────

const _avatarColors = [
  Color(0xFF7567F8),
  Color(0xFF3FA9BA),
  Color(0xFFE07A5F),
  Color(0xFF5646D8),
  Color(0xFF2A9D8F),
  Color(0xFFB565A7),
];

class UserAvatar extends StatelessWidget {
  final SocialProfile? profile;
  final double size;
  final bool showPresence;

  const UserAvatar(
      {super.key, this.profile, this.size = 48, this.showPresence = false});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final p = profile;
    final color = p == null
        ? AppColors.sand
        : _avatarColors[p.uid.hashCode.abs() % _avatarColors.length];
    Widget fallback() => Center(
          child: Text(p?.initial ?? '',
              style: poppins(size * 0.4,
                  weight: FontWeight.w700, color: Colors.white)),
        );
    final circle = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      clipBehavior: Clip.antiAlias,
      child: p?.photoUrl != null
          ? Image.network(p!.photoUrl!,
              fit: BoxFit.cover, errorBuilder: (_, __, ___) => fallback())
          : fallback(),
    );
    final online = showPresence && (p?.isOnlineNow ?? false);
    return Semantics(
      label: p == null
          ? null
          : '${p.name}${online ? ', online' : ''}',
      image: true,
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(children: [
          circle,
          if (online)
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: size * 0.3,
                height: size * 0.3,
                decoration: BoxDecoration(
                  color: const Color(0xFF2ECC71),
                  shape: BoxShape.circle,
                  border: Border.all(
                      color: isDark ? AppColors.midnight : Colors.white,
                      width: 2),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

// ─── Page scaffold ─────────────────────────────────────────────────────────

/// Back button + title header on the app's warm backdrop, with an offline
/// banner. Matches the existing Conversation Mode screen.
class MessagingScaffold extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final Widget body;
  final Widget? bottom;
  final Widget? titleWidget;
  final Widget? floatingActionButton;

  const MessagingScaffold({
    super.key,
    required this.title,
    required this.body,
    this.subtitle,
    this.actions = const [],
    this.bottom,
    this.titleWidget,
    this.floatingActionButton,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tc = titleColor(isDark);
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: floatingActionButton,
      body: WarmBackdrop(
        child: SafeArea(
          bottom: bottom == null,
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 8, 6),
              child: Row(children: [
                IconButton(
                  tooltip: tl('Back'),
                  icon: Icon(Icons.arrow_back_ios_new_rounded,
                      color: tc, size: 20),
                  onPressed: () => Navigator.maybePop(context),
                ),
                Expanded(
                  child: titleWidget ??
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: poppins(20,
                                  weight: FontWeight.w700, color: tc)),
                          if (subtitle != null)
                            Text(subtitle!,
                                style: poppins(12, color: subColor(isDark))),
                        ],
                      ),
                ),
                ...actions,
              ]),
            ),
            const OfflineBanner(),
            Expanded(child: body),
            if (bottom != null) bottom!,
          ]),
        ),
      ),
    );
  }
}

/// Shown while the phone has no network. Firestore keeps working from its
/// cache and queues sends, so we explain that instead of blocking.
class OfflineBanner extends StatefulWidget {
  const OfflineBanner({super.key});
  @override
  State<OfflineBanner> createState() => _OfflineBannerState();
}

class _OfflineBannerState extends State<OfflineBanner> {
  bool _offline = false;
  StreamSubscription<List<ConnectivityResult>>? _sub;

  @override
  void initState() {
    super.initState();
    Connectivity().checkConnectivity().then(_set).catchError((_) {});
    _sub = Connectivity().onConnectivityChanged.listen(_set, onError: (_) {});
  }

  void _set(List<ConnectivityResult> r) {
    final off = r.isEmpty || r.every((c) => c == ConnectivityResult.none);
    if (mounted && off != _offline) setState(() => _offline = off);
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      child: !_offline
          ? const SizedBox(width: double.infinity)
          : Semantics(
              liveRegion: true,
              child: Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF4A261).withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                      color: const Color(0xFFF4A261).withValues(alpha: 0.6)),
                ),
                child: Row(children: [
                  const Icon(Icons.wifi_off_rounded,
                      color: Color(0xFFF4A261), size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      "You're offline. Messages will send when you reconnect.",
                      style: poppins(12.5,
                          weight: FontWeight.w600,
                          color: const Color(0xFFF4A261)),
                    ),
                  ),
                ]),
              ),
            ),
    );
  }
}

// ─── States ────────────────────────────────────────────────────────────────

class StateMessage extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Color? color;

  const StateMessage({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
    this.color,
  });

  factory StateMessage.error(Object? error, {VoidCallback? onRetry}) =>
      StateMessage(
        icon: Icons.cloud_off_rounded,
        title: 'Something went wrong',
        message: friendlyError(error),
        actionLabel: onRetry == null ? null : 'Try again',
        onAction: onRetry,
        color: AppColors.error,
      );

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final c = color ?? AppColors.primary;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(
                color: c.withValues(alpha: 0.14), shape: BoxShape.circle),
            child: Icon(icon, size: 40, color: c),
          ),
          const SizedBox(height: 16),
          Text(title,
              textAlign: TextAlign.center,
              style: poppins(17,
                  weight: FontWeight.w700, color: titleColor(isDark))),
          if (message != null) ...[
            const SizedBox(height: 6),
            Text(message!,
                textAlign: TextAlign.center,
                style: poppins(13, color: subColor(isDark), height: 1.5)),
          ],
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 18),
            PrimaryButton(label: actionLabel!, onPressed: onAction),
          ],
        ]),
      ),
    );
  }
}

class LoadingState extends StatelessWidget {
  const LoadingState({super.key});
  @override
  Widget build(BuildContext context) => const Center(
      child: CircularProgressIndicator(color: AppColors.primary));
}

String friendlyError(Object? e) {
  final s = e?.toString() ?? '';
  if (s.contains('permission-denied')) {
    return "You don't have access to this. The other person may have "
        'removed the connection or blocked you.';
  }
  if (s.contains('unavailable') || s.contains('network')) {
    return 'Network problem. Check your connection and try again.';
  }
  if (s.contains('failed-precondition') && s.contains('index')) {
    return 'The server is still preparing this list. Try again in a minute.';
  }
  return s.isEmpty ? 'Please try again.' : s.replaceAll(RegExp(r'^\[.*?\]\s*'), '');
}

class PrimaryButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool busy;
  final Color? color;
  final bool outlined;

  const PrimaryButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.busy = false,
    this.color,
    this.outlined = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppColors.button;
    final child = busy
        ? const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
        : Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[Icon(icon, size: 18), const SizedBox(width: 6)],
            Flexible(
              child: Text(label,
                  overflow: TextOverflow.ellipsis,
                  style: poppins(14, weight: FontWeight.w700)),
            ),
          ]);
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
    const pad = EdgeInsets.symmetric(horizontal: 18, vertical: 12);
    if (outlined) {
      return OutlinedButton(
        onPressed: busy ? null : onPressed,
        style: OutlinedButton.styleFrom(
            foregroundColor: c,
            side: BorderSide(color: c.withValues(alpha: 0.7), width: 1.4),
            shape: shape,
            padding: pad),
        child: child,
      );
    }
    return ElevatedButton(
      onPressed: busy ? null : onPressed,
      style: ElevatedButton.styleFrom(
          backgroundColor: c,
          foregroundColor: Colors.white,
          disabledBackgroundColor: c.withValues(alpha: 0.5),
          disabledForegroundColor: Colors.white70,
          elevation: 0,
          shape: shape,
          padding: pad),
      child: child,
    );
  }
}

/// Search box in the app's glass style.
class SearchField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String>? onChanged;
  final bool autofocus;

  const SearchField({
    super.key,
    required this.controller,
    required this.hint,
    this.onChanged,
    this.autofocus = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: glassFill(isDark),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: glassRim(isDark)),
      ),
      child: TextField(
        controller: controller,
        autofocus: autofocus,
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        style: poppins(14, color: titleColor(isDark)),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: poppins(13.5, color: subColor(isDark)),
          prefixIcon: Icon(Icons.search_rounded, color: subColor(isDark)),
          suffixIcon: ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (_, v, __) => v.text.isEmpty
                ? const SizedBox.shrink()
                : IconButton(
                    tooltip: tl('Clear search'),
                    icon: Icon(Icons.close_rounded, color: subColor(isDark)),
                    onPressed: () {
                      controller.clear();
                      onChanged?.call('');
                    },
                  ),
          ),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 14),
        ),
      ),
    );
  }
}

/// Count badge (unread messages / pending requests).
class CountBadge extends StatelessWidget {
  final int count;
  final Color color;
  const CountBadge(
      {super.key, required this.count, this.color = AppColors.secondary});

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return const SizedBox.shrink();
    return Container(
      constraints: const BoxConstraints(minWidth: 22),
      height: 22,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration:
          BoxDecoration(color: color, borderRadius: BorderRadius.circular(11)),
      alignment: Alignment.center,
      child: Text(count > 99 ? '99+' : '$count',
          style: poppins(11.5,
              weight: FontWeight.w800, color: AppColors.midnight)),
    );
  }
}

/// A list row in a glass card.
class GlassTile extends StatelessWidget {
  final Widget leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Widget? subtitleWidget;

  const GlassTile({
    super.key,
    required this.leading,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.onLongPress,
    this.subtitleWidget,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      child: Material(
        color: glassFill(isDark),
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          onLongPress: onLongPress,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: glassRim(isDark)),
            ),
            child: Row(children: [
              leading,
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: poppins(15,
                            weight: FontWeight.w700,
                            color: titleColor(isDark))),
                    if (subtitleWidget != null)
                      subtitleWidget!
                    else if (subtitle != null && subtitle!.isNotEmpty)
                      Text(subtitle!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: poppins(12.5, color: subColor(isDark))),
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 8), trailing!],
            ]),
          ),
        ),
      ),
    );
  }
}

/// Profile row used by Discover / Followers / Connections lists.
class ProfileTile extends StatelessWidget {
  final SocialProfile profile;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool showBio;

  const ProfileTile({
    super.key,
    required this.profile,
    this.trailing,
    this.onTap,
    this.showBio = true,
  });

  @override
  Widget build(BuildContext context) {
    final p = profile;
    return GlassTile(
      leading: UserAvatar(profile: p, size: 50, showPresence: true),
      title: p.name,
      subtitle: [
        '@${p.username}',
        if (showBio && p.bio.isNotEmpty) p.bio,
      ].join(' · '),
      trailing: trailing,
      onTap: onTap,
    );
  }
}

/// Segmented tabs (e.g. Followers / Following).
class PillTabs extends StatelessWidget {
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  final List<int>? counts;

  const PillTabs({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
    this.counts,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: glassFill(isDark),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: glassRim(isDark)),
      ),
      child: Row(children: [
        for (var i = 0; i < labels.length; i++)
          Expanded(
            child: Semantics(
              selected: i == index,
              button: true,
              child: GestureDetector(
                onTap: () => onChanged(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: i == index ? AppColors.button : Colors.transparent,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    counts == null ? labels[i] : '${labels[i]} (${counts![i]})',
                    style: poppins(13,
                        weight: FontWeight.w700,
                        color: i == index ? Colors.white : subColor(isDark)),
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}
