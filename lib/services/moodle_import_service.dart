import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../db/database_helper.dart';

class MoodleImportService {
  static const String _moodleUrlKey = 'moodle_feed_url_v1';

  static Future<String?> getSavedUrl() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_moodleUrlKey);
  }

  static Future<void> saveUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_moodleUrlKey, url.trim());
  }

  static Future<int> importFromUrl(String rawUrl) async {
    final url = rawUrl.trim();
    if (url.isEmpty) {
      throw Exception('Moodle link is empty');
    }

    final uri = Uri.tryParse(url);
    if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https')) {
      throw Exception('Enter a valid http/https Moodle link');
    }

    await saveUrl(url);

    final response = await http.get(
      uri,
      headers: {'User-Agent': 'UniTodoApp/1.0'},
    );

    if (response.statusCode != 200) {
      throw Exception('Failed to fetch Moodle link (HTTP ${response.statusCode})');
    }

    final body = response.body;
    final parsedItems = body.contains('BEGIN:VCALENDAR') || url.toLowerCase().endsWith('.ics')
        ? _parseIcsEvents(body)
        : _parseHtmlOrTextTasks(body);

    final activeExternalIds = <String>{};
    int addedCount = 0;

    for (final item in parsedItems) {
      activeExternalIds.add(item.externalId);
      final inserted = await DatabaseHelper.instance.insertImportedTask(
        title: item.title,
        dueDate: item.dueDate,
        category: 'university',
        externalId: item.externalId,
      );
      if (inserted) {
        addedCount++;
      }
    }

    await DatabaseHelper.instance.removeStaleUniversityTasks(activeExternalIds);

    return addedCount;
  }

  static Future<int> syncSavedUrlIfExists() async {
    final saved = await getSavedUrl();
    if (saved == null || saved.trim().isEmpty) return 0;
    return importFromUrl(saved);
  }

  static List<_ImportedTaskItem> _parseIcsEvents(String icsContent) {
    final normalized = icsContent.replaceAll('\r\n ', '').replaceAll('\n ', '');
    final lines = normalized.split(RegExp(r'\r?\n'));

    final List<_ImportedTaskItem> result = [];
    bool inEvent = false;
    String? summary;
    String? dtStart;
    String? uid;

    for (final line in lines) {
      if (line.startsWith('BEGIN:VEVENT')) {
        inEvent = true;
        summary = null;
        dtStart = null;
        uid = null;
      } else if (line.startsWith('END:VEVENT') && inEvent) {
        final cleanTitle = _unescapeIcs(summary ?? '').trim();
        if (cleanTitle.isNotEmpty) {
          final formattedDate = _formatIcsDate(dtStart);
          final extId = (uid != null && uid.isNotEmpty)
              ? 'ics_$uid'
              : 'ics_${cleanTitle.toLowerCase()}_${formattedDate ?? ''}';
          result.add(
            _ImportedTaskItem(
              title: cleanTitle,
              dueDate: formattedDate,
              externalId: extId,
            ),
          );
        }
        inEvent = false;
      } else if (inEvent) {
        if (line.startsWith('SUMMARY')) {
          final idx = line.indexOf(':');
          if (idx != -1) summary = line.substring(idx + 1);
        } else if (line.startsWith('DTSTART')) {
          final idx = line.indexOf(':');
          if (idx != -1) dtStart = line.substring(idx + 1).trim();
        } else if (line.startsWith('UID')) {
          final idx = line.indexOf(':');
          if (idx != -1) uid = line.substring(idx + 1).trim();
        }
      }
    }
    return result;
  }

  static List<_ImportedTaskItem> _parseHtmlOrTextTasks(String html) {
    final withoutScripts = html
        .replaceAll(RegExp(r'<script[\s\S]*?</script>', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'<style[\s\S]*?</style>', caseSensitive: false), ' ');

    final text = withoutScripts
        .replaceAll(RegExp(r'<[^>]+>'), '\n')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'");

    final keywords = RegExp(
      r'(assignment|quiz|exam|lab|deadline|submission|due|lecture|tutorial|project)',
      caseSensitive: false,
    );

    final seen = <String>{};
    final items = <_ImportedTaskItem>[];

    for (final rawLine in text.split('\n')) {
      final line = rawLine.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (line.length < 6 || line.length > 120) continue;
      if (!keywords.hasMatch(line)) continue;

      final key = line.toLowerCase();
      if (seen.add(key)) {
        items.add(
          _ImportedTaskItem(
            title: line,
            dueDate: null,
            externalId: 'web_${base64Url.encode(utf8.encode(key))}',
          ),
        );
      }
      if (items.length >= 25) break;
    }
    return items;
  }

  static String _unescapeIcs(String val) {
    return val
        .replaceAll(r'\n', ' ')
        .replaceAll(r'\,', ',')
        .replaceAll(r'\;', ';')
        .replaceAll(r'\\', '\\');
  }

  static String? _formatIcsDate(String? raw) {
    if (raw == null || raw.length < 8) return null;
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 8) return null;
    final y = digits.substring(0, 4);
    final m = digits.substring(4, 6);
    final d = digits.substring(6, 8);
    return '$y-$m-$d';
  }
}

class _ImportedTaskItem {
  final String title;
  final String? dueDate;
  final String externalId;

  _ImportedTaskItem({
    required this.title,
    required this.dueDate,
    required this.externalId,
  });
}