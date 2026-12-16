import 'dart:io';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../db/database_helper.dart';

class _GoogleAuthClient extends http.BaseClient {
  final Map<String, String> _headers;
  final http.Client _client = http.Client();

  _GoogleAuthClient(this._headers);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers.addAll(_headers);
    return _client.send(request);
  }
}

class DriveBackupService {
  static const String _backupFileName = 'smart_uni_planner_backup.db';
  static final List<String> _scopes = <String>[
    drive.DriveApi.driveFileScope,
  ];

  static Future<drive.DriveApi?> _getDriveApi({bool interactive = true}) async {
    final GoogleSignIn googleSignIn = GoogleSignIn(scopes: _scopes);
    GoogleSignInAccount? account = await googleSignIn.signInSilently();
    if (account == null && interactive) {
      account = await googleSignIn.signIn();
    }
    if (account == null) return null;

    final authHeaders = await account.authHeaders;
    final client = _GoogleAuthClient(authHeaders);
    return drive.DriveApi(client);
  }

  static Future<String> _getLocalDbPath() async {
    final dbPath = await getDatabasesPath();
    return p.join(dbPath, 'smart_uni_planner.db');
  }

  static Future<String?> _findBackupFileId(drive.DriveApi driveApi) async {
    final safeName = _backupFileName.replaceAll("'", "\'");
    final res = await driveApi.files.list(
      q: "name = '$safeName' and trashed = false",
      spaces: 'drive',
      orderBy: 'modifiedTime desc',
      pageSize: 5,
      $fields: 'files(id, name, modifiedTime)',
    );
    final files = res.files;
    if (files == null || files.isEmpty) return null;
    return files.first.id;
  }

  static Future<void> uploadDatabaseToDrive({bool interactive = true}) async {
    final driveApi = await _getDriveApi(interactive: interactive);
    if (driveApi == null) {
      throw Exception('Google Sign-In cancelled or unavailable.');
    }

    final dbFilePath = await _getLocalDbPath();
    final dbFile = File(dbFilePath);
    if (!await dbFile.exists()) {
      await DatabaseHelper.instance.database;
    }
    if (!await dbFile.exists()) {
      throw Exception('Local SQLite database not found.');
    }

    final existingId = await _findBackupFileId(driveApi);
    final media = drive.Media(dbFile.openRead(), await dbFile.length());
    final metadata = drive.File()..name = _backupFileName;

    if (existingId != null) {
      await driveApi.files.update(
        metadata,
        existingId,
        uploadMedia: media,
      );
    } else {
      await driveApi.files.create(
        metadata,
        uploadMedia: media,
      );
    }
  }

  /// Restores/imports the saved SQLite database backup from Google Drive
  /// into the local app database and reopens it cleanly.
  static Future<void> restoreDatabaseFromDrive({bool interactive = true}) async {
    final driveApi = await _getDriveApi(interactive: interactive);
    if (driveApi == null) {
      throw Exception('Google Sign-In cancelled or unavailable.');
    }

    final backupFileId = await _findBackupFileId(driveApi);
    if (backupFileId == null) {
      throw Exception('No backup file ($_backupFileName) found on Google Drive.');
    }

    final media = await driveApi.files.get(
      backupFileId,
      downloadOptions: drive.DownloadOptions.fullMedia,
    ) as drive.Media;

    final bytesBuilder = BytesBuilder(copy: false);
    await for (final chunk in media.stream) {
      bytesBuilder.add(chunk);
    }
    final bytes = bytesBuilder.takeBytes();
    if (bytes.isEmpty) {
      throw Exception('Downloaded backup file is empty.');
    }

    // Close existing database connection before overwriting the file
    final db = await DatabaseHelper.instance.database; await db.close();

    final dbFilePath = await _getLocalDbPath();
    final targetFile = File(dbFilePath);
    await targetFile.parent.create(recursive: true);
    await targetFile.writeAsBytes(bytes, flush: true);

    // Re-open database so fresh restored data is immediately active
    await DatabaseHelper.instance.database;
  }
}
