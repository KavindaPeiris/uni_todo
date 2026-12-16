import 'package:flutter/material.dart';

class DeadlineUrgency {
  final int daysRemaining;
  final String label;
  final Color color;
  final Color badgeBg;
  final Color borderColor;
  final bool isUrgent;

  const DeadlineUrgency({
    required this.daysRemaining,
    required this.label,
    required this.color,
    required this.badgeBg,
    required this.borderColor,
    required this.isUrgent,
  });

  static int? parseDaysRemaining(String? dueDateStr) {
    if (dueDateStr == null || dueDateStr.trim().isEmpty) return null;
    final parsed = DateTime.tryParse(dueDateStr.trim());
    if (parsed == null) return null;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dueDay = DateTime(parsed.year, parsed.month, parsed.day);
    return dueDay.difference(today).inDays;
  }

  static DeadlineUrgency evaluate(String? dueDateStr, {required bool isDark}) {
    final days = parseDaysRemaining(dueDateStr);
    if (days == null) {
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

    if (days <= 0) {
      final text = days == 0 ? 'Due today (1d left)' : 'Overdue (${days.abs()}d ago)';
      return DeadlineUrgency(
        daysRemaining: days,
        label: text,
        color: const Color(0xFFEF4444),
        badgeBg: const Color(0xFFEF4444).withValues(alpha: isDark ? 0.22 : 0.14),
        borderColor: const Color(0xFFEF4444).withValues(alpha: 0.65),
        isUrgent: true,
      );
    }

    if (days == 1) {
      return DeadlineUrgency(
        daysRemaining: days,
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
}