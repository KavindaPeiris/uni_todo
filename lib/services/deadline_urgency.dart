import 'package:flutter/material.dart';

class DeadlineUrgency {
  final int daysRemaining;
  final String label;
  final Color color;
  final Color badgeBg;
  final Color borderColor;
  final bool isUrgent;
  final bool isPastOrDue;

  const DeadlineUrgency({
    required this.daysRemaining,
    required this.label,
    required this.color,
    required this.badgeBg,
    required this.borderColor,
    required this.isUrgent,
    this.isPastOrDue = false,
  });

  static DateTime? parseDateTime(String? dateStr) {
    if (dateStr == null || dateStr.trim().isEmpty) return null;
    final raw = dateStr.trim();

    final iso = DateTime.tryParse(raw);
    if (iso != null) {
      // If string has no time component, treat as end of that day (23:59:59)
      if (!raw.contains('T') && !raw.contains(':')) {
        return DateTime(iso.year, iso.month, iso.day, 23, 59, 59);
      }
      return iso;
    }

    // Support YYYY-MM-DD HH:mm format
    final normalized = raw.replaceFirst(' ', 'T');
    return DateTime.tryParse(normalized);
  }

  static int? parseDaysRemaining(String? dueDateStr) {
    final target = parseDateTime(dueDateStr);
    if (target == null) return null;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dueDay = DateTime(target.year, target.month, target.day);
    return dueDay.difference(today).inDays;
  }

  /// Evaluates University task urgency.
  /// If [isPastOrDue] is true (e.g. deadline passed / due date reached), turns Grey.
  static DeadlineUrgency evaluate(String? dueDateStr, {required bool isDark}) {
    final target = parseDateTime(dueDateStr);
    if (target == null) {
      return DeadlineUrgency(
        daysRemaining: 999,
        label: 'No due date',
        color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
        badgeBg: isDark
            ? const Color(0xFF334155).withValues(alpha: 0.45)
            : const Color(0xFFE2E8F0),
        borderColor: isDark
            ? const Color(0xFF475569).withValues(alpha: 0.4)
            : const Color(0xFFCBD5E1),
        isUrgent: false,
      );
    }

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dueDay = DateTime(target.year, target.month, target.day);

    // If due date has passed (dueDay before today) or exact deadline timestamp passed -> Grey
    if (dueDay.isBefore(today) || target.isBefore(now)) {
      return DeadlineUrgency(
        daysRemaining: 0,
        label: 'Due date passed',
        color: isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280),
        badgeBg: isDark
            ? const Color(0xFF374151).withValues(alpha: 0.55)
            : const Color(0xFFE5E7EB),
        borderColor: isDark
            ? const Color(0xFF6B7280).withValues(alpha: 0.45)
            : const Color(0xFF9CA3AF).withValues(alpha: 0.65),
        isUrgent: false,
        isPastOrDue: true,
      );
    }

    final days = dueDay.difference(today).inDays;

    if (days <= 1) {
      return DeadlineUrgency(
        daysRemaining: days <= 0 ? 1 : days,
        label: '1 day left',
        color: const Color(0xFFEF4444),
        badgeBg: const Color(0xFFEF4444).withValues(alpha: isDark ? 0.22 : 0.14),
        borderColor: const Color(0xFFEF4444).withValues(alpha: 0.65),
        isUrgent: true,
      );
    }

    if (days >= 2 && days <= 7) {
      return DeadlineUrgency(
        daysRemaining: days,
        label: '$days days left',
        color: const Color(0xFFF97316),
        badgeBg: const Color(0xFFF97316).withValues(alpha: isDark ? 0.22 : 0.14),
        borderColor: const Color(0xFFF97316).withValues(alpha: 0.6),
        isUrgent: true,
      );
    }

    if (days >= 8 && days <= 20) {
      return DeadlineUrgency(
        daysRemaining: days,
        label: '$days days left',
        color: isDark ? const Color(0xFFEAB308) : const Color(0xFFB45309),
        badgeBg: const Color(0xFFEAB308).withValues(alpha: isDark ? 0.20 : 0.16),
        borderColor: const Color(0xFFD97706).withValues(alpha: 0.55),
        isUrgent: false,
      );
    }

    if (days >= 21 && days <= 28) {
      return DeadlineUrgency(
        daysRemaining: days,
        label: '$days days left',
        color: isDark ? const Color(0xFFFDE047) : const Color(0xFFA16207),
        badgeBg: const Color(0xFFFEF08A).withValues(alpha: isDark ? 0.18 : 0.55),
        borderColor: const Color(0xFFFACC15).withValues(alpha: 0.6),
        isUrgent: false,
      );
    }

    return DeadlineUrgency(
      daysRemaining: days,
      label: '$days days left',
      color: isDark ? const Color(0xFF4ADE80) : const Color(0xFF15803D),
      badgeBg: const Color(0xFF86EFAC).withValues(alpha: isDark ? 0.18 : 0.45),
      borderColor: const Color(0xFF22C55E).withValues(alpha: 0.55),
      isUrgent: false,
    );
  }

  /// Evaluates Daily Custom task urgency based on remaining hours/minutes until [dueDateStr].
  /// Color rules:
  /// - > 12h: Light Green
  /// - 8h to 12h: Light Yellow
  /// - 4h to < 8h: Dark Yellow
  /// - 2h to < 4h: Orange
  /// - 0h to < 2h: Red
  /// - Time passed / expired: Grey
  static DeadlineUrgency evaluateDailyCountdown(String? dueDateStr, {required bool isDark}) {
    final target = parseDateTime(dueDateStr);
    if (target == null) {
      return DeadlineUrgency(
        daysRemaining: 999,
        label: 'No schedule',
        color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
        badgeBg: isDark
            ? const Color(0xFF334155).withValues(alpha: 0.45)
            : const Color(0xFFE2E8F0),
        borderColor: isDark
            ? const Color(0xFF475569).withValues(alpha: 0.4)
            : const Color(0xFFCBD5E1),
        isUrgent: false,
      );
    }

    final now = DateTime.now();
    final diff = target.difference(now);

    if (diff.inSeconds <= 0) {
      return DeadlineUrgency(
        daysRemaining: 0,
        label: 'Time up',
        color: isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280),
        badgeBg: isDark
            ? const Color(0xFF374151).withValues(alpha: 0.60)
            : const Color(0xFFE5E7EB),
        borderColor: isDark
            ? const Color(0xFF6B7280).withValues(alpha: 0.5)
            : const Color(0xFF9CA3AF).withValues(alpha: 0.7),
        isUrgent: false,
        isPastOrDue: true,
      );
    }

    final totalMinutes = diff.inMinutes;
    final hours = diff.inHours;
    final mins = diff.inMinutes.remainder(60);
    final secs = diff.inSeconds.remainder(60);

    final countdownText = hours > 0
        ? '${hours}h ${mins}m ${secs}s left'
        : '${mins}m ${secs}s left';

    // 0h to < 2h -> Red
    if (totalMinutes < 120) {
      return DeadlineUrgency(
        daysRemaining: 0,
        label: countdownText,
        color: const Color(0xFFEF4444),
        badgeBg: const Color(0xFFEF4444).withValues(alpha: isDark ? 0.22 : 0.14),
        borderColor: const Color(0xFFEF4444).withValues(alpha: 0.65),
        isUrgent: true,
      );
    }

    // 2h to < 4h -> Orange
    if (totalMinutes < 240) {
      return DeadlineUrgency(
        daysRemaining: 0,
        label: countdownText,
        color: const Color(0xFFF97316),
        badgeBg: const Color(0xFFF97316).withValues(alpha: isDark ? 0.22 : 0.14),
        borderColor: const Color(0xFFF97316).withValues(alpha: 0.6),
        isUrgent: true,
      );
    }

    // 4h to < 8h -> Dark Yellow
    if (totalMinutes < 480) {
      return DeadlineUrgency(
        daysRemaining: 0,
        label: countdownText,
        color: isDark ? const Color(0xFFEAB308) : const Color(0xFFB45309),
        badgeBg: const Color(0xFFEAB308).withValues(alpha: isDark ? 0.20 : 0.16),
        borderColor: const Color(0xFFD97706).withValues(alpha: 0.55),
        isUrgent: false,
      );
    }

    // 8h to 12h -> Light Yellow
    if (totalMinutes <= 720) {
      return DeadlineUrgency(
        daysRemaining: 0,
        label: countdownText,
        color: isDark ? const Color(0xFFFDE047) : const Color(0xFFA16207),
        badgeBg: const Color(0xFFFEF08A).withValues(alpha: isDark ? 0.18 : 0.55),
        borderColor: const Color(0xFFFACC15).withValues(alpha: 0.6),
        isUrgent: false,
      );
    }

    // > 12h -> Light Green
    return DeadlineUrgency(
      daysRemaining: diff.inDays,
      label: countdownText,
      color: isDark ? const Color(0xFF4ADE80) : const Color(0xFF15803D),
      badgeBg: const Color(0xFF86EFAC).withValues(alpha: isDark ? 0.18 : 0.45),
      borderColor: const Color(0xFF22C55E).withValues(alpha: 0.55),
      isUrgent: false,
    );
  }
}
