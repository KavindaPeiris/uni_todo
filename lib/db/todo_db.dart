import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

class TodoDatabase {
  static final TodoDatabase instance = TodoDatabase._init();
  static Database? _database;

  TodoDatabase._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'uni_todo.db');
    _database = await openDatabase(
      path,
      version: 1,
      onCreate: _createDB,
    );
    return _database!;
  }

  Future<void> _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE tasks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        category TEXT NOT NULL,
        course_code TEXT NOT NULL DEFAULT '',
        due_date TEXT NOT NULL DEFAULT '',
        is_completed INTEGER NOT NULL DEFAULT 0,
        completed_date TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
      )
    ''');
  }

  Future<String> getDatabaseFilePath() async {
    final dbPath = await getDatabasesPath();
    return join(dbPath, 'uni_todo.db');
  }

  Future<int> insertTask({
    required String title,
    required String category,
    String courseCode = '',
    String dueDate = '',
  }) async {
    final db = await instance.database;
    return await db.insert('tasks', {
      'title': title.trim(),
      'category': category,
      'course_code': courseCode.trim(),
      'due_date': dueDate.trim(),
      'is_completed': 0,
      'completed_date': '',
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  Future<List<Map<String, dynamic>>> getTasksByCategory(String category) async {
    final db = await instance.database;
    return await db.query(
      'tasks',
      where: 'category = ?',
      whereArgs: [category],
      orderBy: 'is_completed ASC, id DESC',
    );
  }

  Future<void> toggleTaskCompletion(int id, bool completed, String todayISO) async {
    final db = await instance.database;
    await db.update(
      'tasks',
      {
        'is_completed': completed ? 1 : 0,
        'completed_date': completed ? todayISO : '',
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deleteTask(int id) async {
    final db = await instance.database;
    await db.delete('tasks', where: 'id = ?', whereArgs: [id]);
  }
}
