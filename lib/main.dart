import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'db/todo_db.dart';
import 'services/daily_scheduler.dart';
import 'screens/home_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Automatically initialize local SQLite database on launch
  await TodoDatabase.instance.database;

  // Schedule end-of-day (11:55 PM) background Google Drive backup
  await DailyScheduler.initAndScheduleEndOfDay();

  final prefs = await SharedPreferences.getInstance();
  final isDark = prefs.getBool('is_dark_mode') ?? false;

  runApp(UniTodoApp(initialDark: isDark));
}

class UniTodoApp extends StatefulWidget {
  final bool initialDark;
  const UniTodoApp({super.key, required this.initialDark});

  @override
  State<UniTodoApp> createState() => _UniTodoAppState();
}

class _UniTodoAppState extends State<UniTodoApp> {
  late bool _isDark;

  @override
  void initState() {
    super.initState();
    _isDark = widget.initialDark;
  }

  Future<void> _toggleTheme() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _isDark = !_isDark;
    });
    await prefs.setBool('is_dark_mode', _isDark);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Uni & Daily Smart TO-DO',
      debugShowCheckedModeBanner: false,
      themeMode: _isDark ? ThemeMode.dark : ThemeMode.light,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: Colors.indigo,
        brightness: Brightness.light,
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: Colors.indigo,
        brightness: Brightness.dark,
      ),
      home: HomeScreen(
        isDark: _isDark,
        onToggleTheme: _toggleTheme,
      ),
    );
  }
}
