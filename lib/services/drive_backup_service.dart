import 'dart:io';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../db/todo_db.dart';

class _GoogleAuthClient extends http.BaseClient {
  final Map<String, String> _headers;
  final http.Client _client = http.Client();

  _GoogleAuthClient(this._headers);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    return _client.send(request..headers.addAll(_headers));
  }
}

class DriveBackupService {
  static final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: [drive.DriveApi.driveFileScope],
  );

  static const String _backupFileName = 'uni_todo.db';
  static const String _lastBackupKey = 'last_drive_backup_iso';

  static Future<String?> getLastBackupTimestamp() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_lastBackupKey);
  }

  static Future<bool> uploadDatabaseToDrive({bool interactive = true}) async {
    try {
      GoogleSignInAccount? account = await _googleSignIn.signInSilently();
      if (account == null && interactive) {
        account = await _googleSignIn.signIn();
      }
      if (account == null) return false;

      final authHeaders = await account.authHeaders;
      final client = _GoogleAuthClient(authHeaders);
      final driveApi = drive.DriveApi(client);

      // Ensure SQLite database exists and is open before reading file
      await TodoDatabase.instance.database;
      final dbPath = await TodoDatabase.instance.getDatabaseFilePath();
      final dbFile = File(dbPath);
      if (!await dbFile.exists()) return false;

      final existing = await driveApi.files.list(
        q: "name = '$_backupFileName' and trashed = false",
        spaces: 'drive',
        $fields: 'files(id, name)',
      );

      final media = drive.Media(dbFile.openRead(), await dbFile.length());

      if (existing.files != null && existing.files!.isNotEmpty) {
        final existingId = existing.files!.first.id!;
        await driveApi.files.update(
          drive.File(),
          existingId,
          uploadMedia: media,
        );
      } else {
        final newFile = drive.File()..name = _backupFileName;
        await driveApi.files.create(
          newFile,
          uploadMedia: media,
        );
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_lastBackupKey, DateTime.now().toIso8601String());
      return true;
    } catch (_) {
      return false;
    }
  }
}
