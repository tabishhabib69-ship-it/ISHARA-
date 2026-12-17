import '../l10n/app_lang.dart';
import 'package:flutter/material.dart' hide Text;
import '../l10n/text.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../theme/app_colors.dart';
import '../widgets/glass.dart';

class TranslationHistoryScreen extends StatefulWidget {
  const TranslationHistoryScreen({super.key});

  @override
  State<TranslationHistoryScreen> createState() => _TranslationHistoryScreenState();
}

class _TranslationHistoryScreenState extends State<TranslationHistoryScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  DateTime? _filterFrom;
  DateTime? _filterTo;

  Stream<QuerySnapshot<Map<String, dynamic>>>? get _historyStream {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;
    return FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('history')
        .orderBy('createdAt', descending: true)
        .snapshots();
  }

  _HistoryEntry _entryFromDoc(QueryDocumentSnapshot<Map<String, dynamic>> d) {
    final data = d.data();
    final ts = data['createdAt'];
    final date = ts is Timestamp ? ts.toDate() : DateTime.now();
    return _HistoryEntry(
      id: d.id,
      lang: (data['language'] as String?) ?? 'English',
      text: (data['text'] as String?) ?? '',
      confidence: (data['confidence'] as num?)?.toInt() ?? 0,
      timeLabel: _formatTime(date),
      date: date,
    );
  }

  Future<void> _deleteEntry(String id) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('history')
          .doc(id)
          .delete();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Translation deleted'),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 1),
        ));
      }
    } catch (_) {/* ignore */}
  }

  Future<void> _clearAll() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF293044) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Clear all history?',
            style: TextStyle(
                fontFamily: 'Poppins', fontWeight: FontWeight.bold)),
        content: const Text(
            'This permanently deletes all your saved translations. This can\'t be undone.',
            style: TextStyle(fontFamily: 'Poppins', fontSize: 13)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel',
                  style: TextStyle(fontFamily: 'Poppins'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.error, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear all',
                style: TextStyle(
                    fontFamily: 'Poppins', fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      final col = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('history');
      final snap = await col.get();
      final batch = FirebaseFirestore.instance.batch();
      for (final d in snap.docs) {
        batch.delete(d.reference);
      }
      await batch.commit();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('History cleared'),
          behavior: SnackBarBehavior.floating,
        ));
      }
    } catch (_) {/* ignore */}
  }

  String _formatTime(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final that = DateTime(d.year, d.month, d.day);
    final hm = '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    if (that == today) return 'Today · $hm';
    if (that == today.subtract(const Duration(days: 1))) return 'Yesterday · $hm';
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${months[d.month - 1]} ${d.day} · $hm';
  }

  List<_HistoryEntry> _applyFilters(List<_HistoryEntry> all) {
    return all.where((e) {
      if (_query.isNotEmpty) {
        final q = _query.toLowerCase();
        if (!e.text.toLowerCase().contains(q) && !e.lang.toLowerCase().contains(q)) return false;
      }
      if (_filterFrom != null) {
        final from = DateTime(_filterFrom!.year, _filterFrom!.month, _filterFrom!.day);
        if (e.date.isBefore(from)) return false;
      }
      if (_filterTo != null) {
        final to = DateTime(_filterTo!.year, _filterTo!.month, _filterTo!.day, 23, 59, 59);
        if (e.date.isAfter(to)) return false;
      }
      return true;
    }).toList();
  }

  bool get _hasActiveFilter => _filterFrom != null || _filterTo != null;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const bg = Colors.transparent;
    final textColor = isDark ? Colors.white : AppColors.darkBlue;

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(isDark, textColor),
            _buildSearchBar(isDark),
            if (_hasActiveFilter) _buildActiveFilterBar(isDark),
            const SizedBox(height: 4),
            Expanded(child: _buildList(isDark)),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(bool isDark, Color textColor) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 16, 4),
      child: Row(
        children: [
          Text(
            "Translation History",
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w900,
              color: textColor,
              fontFamily: 'Poppins',
            ),
          ),
          const Spacer(),
          _headerIcon(
            isDark: isDark,
            icon: Icons.delete_sweep_rounded,
            onTap: _clearAll,
            tint: false,
          ),
          const SizedBox(width: 10),
          _headerIcon(
            isDark: isDark,
            icon: Icons.tune_rounded,
            onTap: () => _openFilterSheet(context, isDark),
            tint: _hasActiveFilter,
          ),
        ],
      ),
    );
  }

  Widget _headerIcon({
    required bool isDark,
    required IconData icon,
    required VoidCallback onTap,
    required bool tint,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: tint
              ? AppColors.primary.withValues(alpha: 0.12)
              : (glassFill(isDark)),
          borderRadius: BorderRadius.circular(12),
          border: tint
              ? Border.all(color: AppColors.primary.withValues(alpha: 0.4))
              : null,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05),
              blurRadius: 8,
            ),
          ],
        ),
        child: Icon(
          icon,
          size: 20,
          color: tint
              ? AppColors.primary
              : (isDark ? Colors.white70 : AppColors.darkBlue),
        ),
      ),
    );
  }

  Widget _buildActiveFilterBar(bool isDark) {
    String label = '';
    if (_filterFrom != null && _filterTo != null) {
      label = '${_fmt(_filterFrom!)} → ${_fmt(_filterTo!)}';
    } else if (_filterFrom != null) {
      label = 'From ${_fmt(_filterFrom!)}';
    } else if (_filterTo != null) {
      label = 'Until ${_fmt(_filterTo!)}';
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
      child: Row(
        children: [
          const Icon(Icons.filter_alt_rounded, size: 14, color: AppColors.primary),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.primary,
              fontWeight: FontWeight.w600,
              fontFamily: 'Poppins',
            ),
          ),
          const Spacer(),
          GestureDetector(
            onTap: () => setState(() { _filterFrom = null; _filterTo = null; }),
            child: const Text(
              'Clear',
              style: TextStyle(
                fontSize: 12,
                color: AppColors.primary,
                fontWeight: FontWeight.bold,
                fontFamily: 'Poppins',
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _fmt(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}';

  Widget _buildSearchBar(bool isDark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
      child: Container(
        decoration: BoxDecoration(
          color: glassFill(isDark),
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.15 : 0.04),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: TextField(
          controller: _searchController,
          onChanged: (v) => setState(() => _query = v),
          style: TextStyle(
            color: isDark ? Colors.white : AppColors.darkBlue,
            fontFamily: 'Poppins',
            fontSize: 14,
          ),
          decoration: InputDecoration(
            hintText: tl('Search translations...'),
            hintStyle: TextStyle(
              color: isDark ? Colors.white38 : Colors.grey.shade400,
              fontFamily: 'Poppins',
              fontSize: 14,
            ),
            prefixIcon: Icon(Icons.search_rounded,
                color: isDark ? Colors.white38 : Colors.grey.shade400, size: 20),
            suffixIcon: _query.isNotEmpty
                ? GestureDetector(
                    onTap: () {
                      _searchController.clear();
                      setState(() => _query = '');
                    },
                    child: Icon(Icons.close_rounded,
                        color: isDark ? Colors.white38 : Colors.grey.shade400, size: 18),
                  )
                : null,
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(vertical: 14),
          ),
        ),
      ),
    );
  }

  Widget _buildList(bool isDark) {
    final stream = _historyStream;
    if (stream == null) {
      return _emptyState(isDark, 'Sign in to see your translation history');
    }
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: stream,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return _emptyState(isDark, 'Could not load history. Check your connection.');
        }
        final docs = snap.data?.docs ?? [];
        final all = docs.map(_entryFromDoc).toList();
        final entries = _applyFilters(all);
        if (entries.isEmpty) {
          final msg = all.isEmpty
              ? 'No translations yet.\nStart translating and tap Save!'
              : (_hasActiveFilter ? 'No results for this filter' : 'No results found');
          return _emptyState(isDark, msg, showClear: _hasActiveFilter && all.isNotEmpty);
        }
        return ListView.builder(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 120),
          itemCount: entries.length,
          itemBuilder: (context, index) {
            final e = entries[index];
            return Dismissible(
              key: ValueKey(e.id),
              direction: DismissDirection.endToStart,
              onDismissed: (_) => _deleteEntry(e.id),
              background: Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.only(right: 24),
                alignment: Alignment.centerRight,
                decoration: BoxDecoration(
                  color: AppColors.error,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Icon(Icons.delete_rounded, color: Colors.white),
              ),
              child: _HistoryCard(
                entry: e,
                isDark: isDark,
                onDelete: () => _deleteEntry(e.id),
              ),
            );
          },
        );
      },
    );
  }

  Widget _emptyState(bool isDark, String msg, {bool showClear = false}) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.history_rounded, size: 56, color: isDark ? Colors.white24 : Colors.grey.shade300),
          const SizedBox(height: 12),
          Text(
            msg,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: isDark ? Colors.white54 : AppColors.textLight,
              fontFamily: 'Poppins',
              fontSize: 15,
              height: 1.5,
            ),
          ),
          if (showClear) ...[
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => setState(() { _filterFrom = null; _filterTo = null; }),
              child: const Text('Clear filter',
                  style: TextStyle(color: AppColors.primary, fontFamily: 'Poppins')),
            ),
          ],
        ],
      ),
    );
  }

  void _openFilterSheet(BuildContext context, bool isDark) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _FilterSheet(
        isDark: isDark,
        initialFrom: _filterFrom,
        initialTo: _filterTo,
        onApply: (from, to) {
          setState(() {
            _filterFrom = from;
            _filterTo = to;
          });
        },
      ),
    );
  }
}

class _HistoryEntry {
  final String id;
  final String lang;
  final String text;
  final int confidence;
  final String timeLabel;
  final DateTime date;

  const _HistoryEntry({
    required this.id,
    required this.lang,
    required this.text,
    required this.confidence,
    required this.timeLabel,
    required this.date,
  });
}

class _HistoryCard extends StatelessWidget {
  final _HistoryEntry entry;
  final bool isDark;
  final VoidCallback onDelete;

  const _HistoryCard({
    required this.entry,
    required this.isDark,
    required this.onDelete,
  });

  Color get _langColor =>
      entry.lang == 'English' ? const Color(0xFF75DCEB) : const Color(0xFF75DCEB);

  Color get _confidenceColor {
    if (entry.confidence >= 90) return Colors.green.shade600;
    if (entry.confidence >= 75) return Colors.orange.shade600;
    return Colors.red.shade600;
  }

  void _openDetail(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _DetailSheet(
        entry: entry,
        isDark: isDark,
        langColor: _langColor,
        confidenceColor: _confidenceColor,
        onDelete: onDelete,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => _openDetail(context),
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: glassFill(isDark),
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.18 : 0.05),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _langColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  entry.lang,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: _langColor,
                    fontFamily: 'Poppins',
                    letterSpacing: 0.3,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                entry.timeLabel,
                style: TextStyle(
                  fontSize: 11,
                  color: isDark ? Colors.white38 : Colors.grey.shade500,
                  fontFamily: 'Poppins',
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            entry.text,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white : AppColors.darkBlue,
              fontFamily: 'Poppins',
              height: 1.4,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: _confidenceColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7, height: 7,
                      decoration: BoxDecoration(color: _confidenceColor, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      '${entry.confidence}% CONFIDENCE',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: _confidenceColor,
                        fontFamily: 'Poppins',
                        letterSpacing: 0.3,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: () => _openDetail(context),
                child: const Text(
                  'VIEW',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                    fontFamily: 'Poppins',
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ],
          ),
        ],
        ),
      ),
    );
  }
}

// ─── Translation Detail Sheet ────────────────────────────────────────────────

class _DetailSheet extends StatelessWidget {
  final _HistoryEntry entry;
  final bool isDark;
  final Color langColor;
  final Color confidenceColor;
  final VoidCallback onDelete;

  const _DetailSheet({
    required this.entry,
    required this.isDark,
    required this.langColor,
    required this.confidenceColor,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final bg = glassFill(isDark);
    final textColor = isDark ? Colors.white : AppColors.darkBlue;

    return Container(
      padding: EdgeInsets.fromLTRB(
          20, 12, 20, MediaQuery.of(context).viewInsets.bottom + 28),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40, height: 4,
              decoration: BoxDecoration(
                color: isDark ? Colors.white24 : Colors.grey.shade300,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: langColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  entry.lang,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: langColor,
                    fontFamily: 'Poppins',
                  ),
                ),
              ),
              const Spacer(),
              Text(
                entry.timeLabel,
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.white54 : Colors.grey.shade500,
                  fontFamily: 'Poppins',
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            'Translation',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white54 : AppColors.textLight,
              fontFamily: 'Poppins',
            ),
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            constraints: const BoxConstraints(maxHeight: 260),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF10172A) : const Color(0xFF141B2E),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                  color: isDark ? Colors.white12 : Colors.grey.shade200),
            ),
            child: SingleChildScrollView(
              child: SelectableText(
                entry.text.isEmpty ? '(empty)' : entry.text,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: textColor,
                  fontFamily: 'Poppins',
                  height: 1.5,
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: confidenceColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8, height: 8,
                      decoration: BoxDecoration(
                          color: confidenceColor, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${entry.confidence}% confidence',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: confidenceColor,
                        fontFamily: 'Poppins',
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Text(
                '${entry.text.length} chars',
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.white38 : Colors.grey.shade500,
                  fontFamily: 'Poppins',
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: AppColors.primary),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  icon: const Icon(Icons.copy_rounded,
                      size: 18, color: AppColors.primary),
                  label: const Text('Copy',
                      style: TextStyle(
                          color: AppColors.primary,
                          fontFamily: 'Poppins',
                          fontWeight: FontWeight.bold)),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: entry.text));
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Copied to clipboard'),
                      behavior: SnackBarBehavior.floating,
                      duration: Duration(seconds: 1),
                    ));
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.error,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: const Text('Delete',
                      style: TextStyle(
                          fontFamily: 'Poppins', fontWeight: FontWeight.bold)),
                  onPressed: () {
                    Navigator.pop(context);
                    onDelete();
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Filter Sheet ────────────────────────────────────────────────────────────

class _FilterSheet extends StatefulWidget {
  final bool isDark;
  final DateTime? initialFrom;
  final DateTime? initialTo;
  final void Function(DateTime? from, DateTime? to) onApply;

  const _FilterSheet({
    required this.isDark,
    required this.initialFrom,
    required this.initialTo,
    required this.onApply,
  });

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late DateTime? fromDate;
  late DateTime? toDate;
  String? selectedQuickFilter;

  @override
  void initState() {
    super.initState();
    fromDate = widget.initialFrom;
    toDate = widget.initialTo;
  }

  Future<void> _pickDate(bool isFrom) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: (isFrom ? fromDate : toDate) ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: ColorScheme.light(
            primary: AppColors.primary,
            onPrimary: Colors.white,
            surface: (widget.isDark ? const Color(0xFF293044) : Colors.white),
            onSurface: widget.isDark ? Colors.white : AppColors.darkBlue,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() {
        if (isFrom) {
          fromDate = picked;
          // Auto-adjust toDate if it's before fromDate
          if (toDate != null && toDate!.isBefore(picked)) toDate = picked;
        } else {
          toDate = picked;
          // Auto-adjust fromDate if it's after toDate
          if (fromDate != null && fromDate!.isAfter(picked)) fromDate = picked;
        }
        selectedQuickFilter = null;
      });
    }
  }

  void _selectQuickFilter(String value) {
    final now = DateTime.now();
    setState(() {
      selectedQuickFilter = value;
      if (value == 'Today') {
        fromDate = DateTime(now.year, now.month, now.day);
        toDate = DateTime(now.year, now.month, now.day);
      } else if (value == 'This Week') {
        fromDate = now.subtract(Duration(days: now.weekday - 1));
        toDate = now;
      } else if (value == 'This Month') {
        fromDate = DateTime(now.year, now.month, 1);
        toDate = DateTime(now.year, now.month + 1, 0);
      }
    });
  }

  String _format(DateTime? d) {
    if (d == null) return '-- -- ----';
    return '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final bg = (widget.isDark ? const Color(0xFF293044) : Colors.white);
    final textColor = widget.isDark ? Colors.white : AppColors.darkBlue;

    return Container(
      padding: EdgeInsets.fromLTRB(20, 12, 20, MediaQuery.of(context).viewInsets.bottom + 24),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40, height: 4,
              decoration: BoxDecoration(
                color: widget.isDark ? Colors.white24 : Colors.grey.shade300,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(child: Text('Filter History',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold,
                      color: textColor, fontFamily: 'Poppins'), overflow: TextOverflow.ellipsis, maxLines: 2)),
              GestureDetector(
                onTap: () => setState(() {
                  fromDate = null;
                  toDate = null;
                  selectedQuickFilter = null;
                }),
                child: const Text('Reset',
                    style: TextStyle(fontWeight: FontWeight.w600,
                        color: AppColors.primary, fontFamily: 'Poppins')),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text('Date Range',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600,
                  color: textColor, fontFamily: 'Poppins')),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _dateField('From', _format(fromDate), () => _pickDate(true))),
              const SizedBox(width: 12),
              Expanded(child: _dateField('To', _format(toDate), () => _pickDate(false))),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _quickChip('Today'),
              const SizedBox(width: 8),
              _quickChip('This Week'),
              const SizedBox(width: 8),
              _quickChip('This Month'),
            ],
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: AppColors.primary),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel',
                      style: TextStyle(color: AppColors.primary,
                          fontFamily: 'Poppins', fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () {
                    widget.onApply(fromDate, toDate);
                    Navigator.pop(context);
                  },
                  child: const Text('Apply',
                      style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _dateField(String label, String value, VoidCallback onTap) {
    final textColor = widget.isDark ? Colors.white : AppColors.darkBlue;
    return GestureDetector(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(fontSize: 12,
                  color: widget.isDark ? Colors.white54 : AppColors.textLight,
                  fontFamily: 'Poppins')),
          const SizedBox(height: 6),
          Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color: widget.isDark ? Colors.white24 : Colors.grey.shade200),
              color: widget.isDark ? const Color(0xFF10172A) : const Color(0xFF141B2E),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(child: Text(value,
                    style: TextStyle(fontSize: 13, color: textColor, fontFamily: 'Poppins'), overflow: TextOverflow.ellipsis, maxLines: 2)),
                Icon(Icons.calendar_today_outlined, size: 16,
                    color: widget.isDark ? Colors.white38 : Colors.grey),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _quickChip(String text) {
    final isSelected = selectedQuickFilter == text;
    return Expanded(
      child: GestureDetector(
        onTap: () => _selectQuickFilter(text),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected
                ? AppColors.primary
                : (widget.isDark ? const Color(0xFF10172A) : const Color(0xFF141B2E)),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected
                  ? AppColors.primary
                  : (widget.isDark ? Colors.white24 : Colors.grey.shade200),
            ),
          ),
          child: Text(
            text,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: isSelected
                  ? Colors.white
                  : (widget.isDark ? Colors.white60 : AppColors.textMedium),
              fontFamily: 'Poppins',
            ),
          ),
        ),
      ),
    );
  }
}
