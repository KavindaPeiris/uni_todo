import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('uni_todo.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: 2,
      onCreate: _createDB,
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('ALTER TABLE tasks ADD COLUMN external_id TEXT');
        }
      },
    );
  }

  Future<void> _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE tasks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        category TEXT NOT NULL,
        due_date TEXT,
        is_completed INTEGER NOT NULL DEFAULT 0,
        external_id TEXT UNIQUE
      )
    ''');
  }

  Future<List<Map<String, dynamic>>> getTasks({String? category}) async {
    final db = await instance.database;
    if (category != null) {
      return db.query(
        'tasks',
        where: 'category = ?',
        whereArgs: [category],
        orderBy: 'is_completed ASC, due_date ASC, id DESC',
      );
    }
    return db.query('tasks', orderBy: 'is_completed ASC, due_date ASC, id DESC');
  }

  Future<int> insertTask({
    required String title,
    required String category,
    String? dueDate,
    String? externalId,
  }) async {
    final db = await instance.database;
    return db.insert(
      'tasks',
      {
        'title': title,
        'category': category,
        'due_date': dueDate,
        'is_completed': 0,
        'external_id': externalId,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  Future<bool> insertImportedTask({
    required String title,
    required String category,
    String? dueDate,
    required String externalId,
  }) async {
    final db = await instance.database;
    final existing = await db.query(
      'tasks',
      columns: ['id'],
      where: 'external_id = ?',
      whereArgs: [externalId],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      await db.update(
        'tasks',
        {
          'title': title,
          'due_date': dueDate,
          'category': category,
        },
        where: 'external_id = ?',
        whereArgs: [externalId],
      );
      return false;
    }

    final id = await db.insert(
      'tasks',
      {
        'title': title,
        'category': category,
        'due_date': dueDate,
        'is_completed': 0,
        'external_id': externalId,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    return id > 0;
  }

  Future<void> removeStaleUniversityTasks(Set<String> activeExternalIds) async {
    final db = await instance.database;
    final rows = await db.query(
      'tasks',
      columns: ['id', 'external_id'],
      where: 'category = ?',
      whereArgs: ['university'],
    );

    for (final row in rows) {
      final extId = row['external_id'] as String?;
      if (extId == null || !activeExternalIds.contains(extId)) {
        await db.delete('tasks', where: 'id = ?', whereArgs: [row['id']]);
      }
    }
  }

  Future<int> toggleTaskCompleted(int id, bool isCompleted) async {
    final db = await instance.database;
    return db.update(
      'tasks',
      {'is_completed': isCompleted ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteDailyTask(int id) async {
    final db = await instance.database;
    return db.delete(
      'tasks',
      where: 'id = ? AND category = ?',
      whereArgs: [id, 'daily'],
    );
  }

  Future<int> clearCompletedDailyTasks() async {
    final db = await instance.database;
    return db.delete(
      'tasks',
      where: 'is_completed = 1 AND category = ?',
      whereArgs: ['daily'],
    );
  }
}