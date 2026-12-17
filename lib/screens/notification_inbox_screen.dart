import 'package:flutter/material.dart' hide Text;
import '../l10n/text.dart';
import 'package:flutter/services.dart';
import '../theme/app_colors.dart';
import '../services/notification_service.dart';

class NotificationInboxScreen extends StatefulWidget {
  const NotificationInboxScreen({super.key});

  @override
  State<NotificationInboxScreen> createState() =>
      _NotificationInboxScreenState();
}

class _NotificationInboxScreenState extends State<NotificationInboxScreen> {
  List<AppNotification> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
    // Real-time: refresh the list whenever a notification arrives (FCM push,
    // local reminder, test) while this screen is open.
    NotificationService.instance.inboxVersion.addListener(_load);
  }

  @override
  void dispose() {
    NotificationService.instance.inboxVersion.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final items = await NotificationService.instance.getInbox();
    if (!mounted) return;
    setState(() {
      _items = items;
      _loading = false;
    });
  }

  Future<void> _sendTest() async {
    await NotificationService.instance.show(
      'Hello from Ishara 🔔',
      'This is a live notification — pull down your status bar to see it.',
      type: 'general',
    );
    await _load();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Notification sent — check your status bar'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _clear() async {
    await NotificationService.instance.clearInbox();
    await _load();
  }

  Future<void> _copyToken() async {
    final token = await NotificationService.instance.getFcmToken();
    if (!mounted) return;
    if (token == null || token.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Push token not ready yet — try again in a moment'),
        behavior: SnackBarBehavior.floating,
      ));
      return;
    }
    await Clipboard.setData(ClipboardData(text: token));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('Push token copied — paste it in Firebase Console'),
      behavior: SnackBarBehavior.floating,
    ));
  }

  ({IconData icon, Color color}) _styleFor(String type) {
    switch (type) {
      case 'welcome':
        return (icon: Icons.celebration_rounded, color: AppColors.primary);
      case 'update':
        return (icon: Icons.auto_awesome_rounded, color: AppColors.secondary);
      case 'reminder':
        return (icon: Icons.notifications_active_rounded, color: AppColors.accentBlue);
      case 'streak':
        return (icon: Icons.local_fire_department_rounded, color: const Color(0xFFFF6D00));
      default:
        return (icon: Icons.notifications_rounded, color: AppColors.primary);
    }
  }

  String _relativeTime(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'Just now';
    if (d.inMinutes < 60) return '${d.inMinutes}m ago';
    if (d.inHours < 24) return '${d.inHours}h ago';
    if (d.inDays < 7) return '${d.inDays}d ago';
    return '${t.day}/${t.month}/${t.year}';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF10172A) : const Color(0xFF10172A);
    final titleColor = isDark ? Colors.white : AppColors.darkBlue;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        elevation: 0,
        centerTitle: true,
        leading: Padding(
          padding: const EdgeInsets.only(left: 12),
          child: GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF141B2E) : Colors.white,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.05),
                    blurRadius: 10,
                  ),
                ],
              ),
              child: Icon(Icons.arrow_back_rounded, color: titleColor, size: 22),
            ),
          ),
        ),
        title: Text(
          'Notifications',
          style: TextStyle(
            color: titleColor,
            fontWeight: FontWeight.w800,
            fontSize: 19,
            fontFamily: 'Poppins',
          ),
        ),
        actions: [
          PopupMenuButton<String>(
            icon: Icon(Icons.more_vert_rounded, color: titleColor),
            onSelected: (v) {
              if (v == 'token') _copyToken();
              if (v == 'clear') _clear();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                  value: 'token',
                  child: Text('Copy push token (FCM)',
                      style: TextStyle(fontFamily: 'Poppins'))),
              PopupMenuItem(
                  value: 'clear',
                  child: Text('Clear all',
                      style: TextStyle(fontFamily: 'Poppins'))),
            ],
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? _emptyState(isDark, titleColor)
              : ListView.separated(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  itemCount: _items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) => _tile(_items[i], isDark, titleColor),
                ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _sendTest,
        backgroundColor: AppColors.primary,
        icon: const Icon(Icons.notifications_active_rounded, color: Colors.white),
        label: const Text('Test notification',
            style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontFamily: 'Poppins')),
      ),
    );
  }

  Widget _tile(AppNotification n, bool isDark, Color titleColor) {
    final s = _styleFor(n.type);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF141B2E) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: s.color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(s.icon, color: s.color, size: 20),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        n.title,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                          color: titleColor,
                          fontFamily: 'Poppins',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _relativeTime(n.time),
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? Colors.white38 : AppColors.textLight,
                        fontFamily: 'Poppins',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  n.body,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.4,
                    color: isDark ? Colors.white70 : AppColors.textMedium,
                    fontFamily: 'Poppins',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyState(bool isDark, Color titleColor) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.notifications_none_rounded,
                color: AppColors.primary, size: 44),
          ),
          const SizedBox(height: 18),
          Text('No notifications yet',
              style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                  color: titleColor,
                  fontFamily: 'Poppins')),
          const SizedBox(height: 6),
          Text('We\'ll let you know about reminders and updates here.',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 13,
                  color: isDark ? Colors.white54 : AppColors.textLight,
                  fontFamily: 'Poppins')),
        ],
      ),
    );
  }
}
