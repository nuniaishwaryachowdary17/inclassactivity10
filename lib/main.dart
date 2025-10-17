import 'dart:io';
import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// ---------------------------------------------------------------------------
///  MAIN ENTRY POINT
/// ---------------------------------------------------------------------------
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize SQLite for desktop platforms
  if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  // Initialize database (not supported on web)
  if (!kIsWeb) {
    await DatabaseHelper.instance.init();
  }

  runApp(const StudentApp());
}

/// ---------------------------------------------------------------------------
///  MAIN APP
/// ---------------------------------------------------------------------------
class StudentApp extends StatelessWidget {
  const StudentApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Student Records Manager',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(primarySwatch: Colors.indigo, useMaterial3: true),
      home: kIsWeb ? const UnsupportedWebPage() : const StudentDatabasePage(),
    );
  }
}

/// ---------------------------------------------------------------------------
///  DATABASE HELPER CLASS
/// ---------------------------------------------------------------------------
/// Handles database creation, connection, and CRUD operations
class DatabaseHelper {
  DatabaseHelper._privateConstructor();
  static final DatabaseHelper instance = DatabaseHelper._privateConstructor();

  static const _databaseName = "StudentRecords.db";
  static const _databaseVersion = 1;
  static const table = 'students';

  static const columnId = 'id';
  static const columnName = 'name';
  static const columnAge = 'age';
  static const columnDepartment = 'department';
  static const columnImagePath = 'image_path';

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    await init();
    return _db!;
  }

  Future<void> init() async {
    if (_db != null) return;
    Directory dir = await getApplicationDocumentsDirectory();
    String path = p.join(dir.path, _databaseName);

    _db = await openDatabase(
      path,
      version: _databaseVersion,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE $table (
            $columnId INTEGER PRIMARY KEY AUTOINCREMENT,
            $columnName TEXT NOT NULL,
            $columnAge INTEGER NOT NULL,
            $columnDepartment TEXT,
            $columnImagePath TEXT
          )
        ''');
      },
    );
  }

  Future<int> insert(Map<String, dynamic> row) async {
    final db = await database;
    return await db.insert(table, row);
  }

  Future<List<Map<String, dynamic>>> queryAllRows() async {
    final db = await database;
    return await db.query(table, orderBy: '$columnId DESC');
  }

  Future<int> update(int id, Map<String, dynamic> row) async {
    final db = await database;
    return await db.update(table, row, where: '$columnId = ?', whereArgs: [id]);
  }

  Future<int> delete(int id) async {
    final db = await database;
    return await db.delete(table, where: '$columnId = ?', whereArgs: [id]);
  }

  Future<void> close() async {
    if (_db != null) {
      await _db!.close();
      _db = null;
    }
  }
}

/// ---------------------------------------------------------------------------
///  UNSUPPORTED WEB PAGE
/// ---------------------------------------------------------------------------
class UnsupportedWebPage extends StatelessWidget {
  const UnsupportedWebPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Unsupported Platform')),
      body: const Center(
        child: Padding(
          padding: EdgeInsets.all(20),
          child: Text(
            'SQLite is not supported on web browsers.\n'
            'Please run this app on Android, Windows, macOS, or Linux.',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}

/// ---------------------------------------------------------------------------
///  STUDENT DATABASE UI
/// ---------------------------------------------------------------------------
class StudentDatabasePage extends StatefulWidget {
  const StudentDatabasePage({super.key});

  @override
  State<StudentDatabasePage> createState() => _StudentDatabasePageState();
}

class _StudentDatabasePageState extends State<StudentDatabasePage> {
  final _nameController = TextEditingController();
  final _ageController = TextEditingController();
  final _deptController = TextEditingController();
  final _imagePathController = TextEditingController();

  List<Map<String, dynamic>> _records = [];
  int? _selectedId;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _refreshRecords();
  }

  Future<void> _refreshRecords() async {
    setState(() => _loading = true);
    final rows = await DatabaseHelper.instance.queryAllRows();
    setState(() {
      _records = rows;
      _loading = false;
    });
  }

  void _clearForm() {
    _nameController.clear();
    _ageController.clear();
    _deptController.clear();
    _imagePathController.clear();
    _selectedId = null;
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _addRecord() async {
    final name = _nameController.text.trim();
    final age = int.tryParse(_ageController.text.trim());
    final dept = _deptController.text.trim();
    final image = _imagePathController.text.trim();

    if (name.isEmpty || age == null) {
      _showSnack('Please provide valid name and age.');
      return;
    }

    await DatabaseHelper.instance.insert({
      DatabaseHelper.columnName: name,
      DatabaseHelper.columnAge: age,
      DatabaseHelper.columnDepartment: dept.isNotEmpty ? dept : 'Unknown',
      DatabaseHelper.columnImagePath: image.isNotEmpty ? image : null,
    });

    _clearForm();
    await _refreshRecords();
  }

  Future<void> _updateRecord() async {
    if (_selectedId == null) {
      _showSnack('Select a record to update.');
      return;
    }

    final name = _nameController.text.trim();
    final age = int.tryParse(_ageController.text.trim());
    final dept = _deptController.text.trim();
    final image = _imagePathController.text.trim();

    if (name.isEmpty || age == null) {
      _showSnack('Please provide valid name and age.');
      return;
    }

    await DatabaseHelper.instance.update(_selectedId!, {
      DatabaseHelper.columnName: name,
      DatabaseHelper.columnAge: age,
      DatabaseHelper.columnDepartment: dept,
      DatabaseHelper.columnImagePath: image,
    });

    _clearForm();
    await _refreshRecords();
  }

  Future<void> _deleteRecord(int id) async {
    await DatabaseHelper.instance.delete(id);
    if (_selectedId == id) _clearForm();
    await _refreshRecords();
  }

  void _onSelect(Map<String, dynamic> row) {
    setState(() {
      _selectedId = row[DatabaseHelper.columnId] as int?;
      _nameController.text = row[DatabaseHelper.columnName] ?? '';
      _ageController.text = (row[DatabaseHelper.columnAge]?.toString()) ?? '';
      _deptController.text = row[DatabaseHelper.columnDepartment] ?? '';
      _imagePathController.text = row[DatabaseHelper.columnImagePath] ?? '';
    });
  }

  void _confirmDelete(int id) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Confirm Delete'),
        content: const Text('Do you want to delete this student record?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _deleteRecord(id);
            },
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  Widget _buildForm() {
    return Container(
      margin: const EdgeInsets.all(10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Colors.indigo.shade100),
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 5)],
      ),
      child: Column(
        children: [
          TextField(
            controller: _nameController,
            decoration: const InputDecoration(
              labelText: 'Student Name',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _ageController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Age',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _deptController,
            decoration: const InputDecoration(
              labelText: 'Department (optional)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _imagePathController,
            decoration: const InputDecoration(
              labelText: 'Image file path (optional)',
              hintText: '/storage/emulated/0/Download/pic.jpg',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.add_circle_outline),
                  label: const Text('Add'),
                  onPressed: _addRecord,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.update),
                  label: const Text('Update'),
                  onPressed: _updateRecord,
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: () {
                  _clearForm();
                  _refreshRecords();
                },
                style: ElevatedButton.styleFrom(
                  shape: const CircleBorder(),
                  padding: const EdgeInsets.all(14),
                ),
                child: const Icon(Icons.refresh),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCard(Map<String, dynamic> row) {
    final id = row[DatabaseHelper.columnId];
    final name = row[DatabaseHelper.columnName] ?? '';
    final age = row[DatabaseHelper.columnAge]?.toString() ?? '';
    final dept = row[DatabaseHelper.columnDepartment] ?? '';
    final imagePath = row[DatabaseHelper.columnImagePath];

    final image =
        (imagePath != null &&
            imagePath.isNotEmpty &&
            File(imagePath).existsSync())
        ? ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.file(
              File(imagePath),
              width: 60,
              height: 60,
              fit: BoxFit.cover,
            ),
          )
        : CircleAvatar(
            radius: 30,
            backgroundColor: Colors.indigo.shade100,
            child: Text(
              name.isNotEmpty ? name[0].toUpperCase() : '?',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
          );

    return Card(
      elevation: 3,
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ListTile(
        leading: image,
        title: Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text('Age: $age | Dept: $dept'),
        trailing: IconButton(
          icon: const Icon(Icons.delete, color: Colors.redAccent),
          onPressed: () => _confirmDelete(id),
        ),
        onTap: () => _onSelect(row),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final content = _loading
        ? const Center(child: CircularProgressIndicator())
        : _records.isEmpty
        ? const Center(child: Text('No student records found. Add one!'))
        : ListView.builder(
            itemCount: _records.length,
            itemBuilder: (_, i) => _buildCard(_records[i]),
          );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Student Records Manager'),
        centerTitle: true,
        backgroundColor: Colors.indigo,
        foregroundColor: Colors.white,
      ),
      body: Column(
        children: [
          _buildForm(),
          Expanded(child: content),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _refreshRecords,
        tooltip: 'Refresh Records',
        child: const Icon(Icons.sync),
      ),
    );
  }
}
