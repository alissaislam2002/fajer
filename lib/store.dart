import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

typedef DbRow = Map<String, Object?>;
const qrPrefix = 'badawi:fajr:student:1:';
final idPattern = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
);
String attendanceDay(DateTime utc) => utc
    .toUtc()
    .add(const Duration(hours: 3))
    .toIso8601String()
    .substring(0, 10);

class Register {
  final Database db;
  Register(this.db);
  static Future<Register> open() async {
    final db = await openDatabase(
      '${await getDatabasesPath()}/fajr.db',
      version: 1,
      onCreate: (db, _) async {
        await db.execute(
          'CREATE TABLE students (id TEXT PRIMARY KEY, name TEXT NOT NULL, created TEXT NOT NULL, sent INTEGER NOT NULL DEFAULT 0)',
        );
        await db.execute(
          'CREATE TABLE checks (id TEXT PRIMARY KEY, student TEXT NOT NULL, at TEXT NOT NULL, day TEXT NOT NULL, sent INTEGER NOT NULL DEFAULT 0, UNIQUE(student,day))',
        );
        await db.execute(
          'CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
        );
      },
    );
    return Register(db);
  }

  Future<List<DbRow>> students() => db.query('students', orderBy: 'name');
  Future<List<DbRow>> today() => db.rawQuery(
    'SELECT c.*,s.name FROM checks c LEFT JOIN students s ON c.student=s.id WHERE c.day=? ORDER BY at DESC',
    [attendanceDay(DateTime.now())],
  );
  Future<int> pending() async => Sqflite.firstIntValue(
    await db.rawQuery(
      'SELECT (SELECT count(*) FROM students WHERE sent=0)+(SELECT count(*) FROM checks WHERE sent=0)',
    ),
  )!;
  Future<DbRow> register(String input) async {
    final name = input.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (name.split(' ').length < 3 ||
        name.length > 100 ||
        RegExp(r'[=+@<>\x00-\x1f]').hasMatch(name) ||
        name.startsWith('-'))
      throw const FormatException('اكتب الاسم الثلاثي كاملاً.');
    final row = {
      'id': const Uuid().v4(),
      'name': name,
      'created': DateTime.now().toUtc().toIso8601String(),
    };
    await db.insert('students', row);
    return row;
  }

  Future<String> scan(String raw) async {
    if (!raw.startsWith(qrPrefix))
      throw const FormatException('هذه ليست بطاقة رجال الفجر.');
    final id = raw.substring(qrPrefix.length);
    if (!idPattern.hasMatch(id))
      throw const FormatException('رمز البطاقة غير صالح.');
    final now = DateTime.now().toUtc();
    final day = attendanceDay(now);
    return db.transaction((tx) async {
      final who = await tx.query(
        'students',
        columns: ['name'],
        where: 'id=?',
        whereArgs: [id],
      );
      final previous = await tx.query(
        'checks',
        columns: ['id'],
        where: 'student=? AND day=?',
        whereArgs: [id, day],
      );
      if (previous.isNotEmpty) return 'حضور هذه البطاقة مسجّل اليوم.';
      await tx.insert('checks', {
        'id': const Uuid().v4(),
        'student': id,
        'day': day,
        'at': now.toIso8601String(),
      });
      return who.isEmpty
          ? 'حُفظ المسح محلياً. سيُطابق الطالب عند المزامنة.'
          : 'تم تسجيل حضور ${who.first['name']}.';
    });
  }

  Future<String> token() async {
    final rows = await db.query(
      'settings',
      where: 'key=?',
      whereArgs: ['token'],
    );
    return rows.isEmpty ? '' : rows.first['value'] as String;
  }

  Future<void> setToken(String text) => db.transaction((tx) async {
    await tx.insert('settings', {
      'key': 'token',
      'value': text.trim(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  });
  static final endpoint = Uri.parse(
    'https://script.google.com/macros/s/AKfycbw0RM8Q9BYwqss2Ly6Fn932iwY_BRytb3IqugFzFkgIcOHCQuoBe75-3cupFtMD65c/exec',
  );
  Future<Map<String, dynamic>> send(
    String key,
    List<DbRow> students,
    List<DbRow> checks,
  ) async {
    final client = http.Client();
    try {
      final req = http.Request('POST', endpoint)
        ..followRedirects = false
        ..headers['Content-Type'] = 'application/json'
        ..body = jsonEncode({
          'v': 1,
          'token': key,
          'students': students,
          'checks': checks,
        });
      var response = await http.Response.fromStream(
        await client.send(req).timeout(const Duration(seconds: 70)),
      ).timeout(const Duration(seconds: 70));
      if ([302, 303].contains(response.statusCode)) {
        final url = Uri.parse(response.headers['location'] ?? '');
        if (url.scheme != 'https' || url.host != 'script.googleusercontent.com')
          throw const FormatException('تعذّر فتح خدمة المزامنة.');
        response = await client.get(url).timeout(const Duration(seconds: 35));
      }
      if (response.statusCode != 200)
        throw const FormatException('تعذّر الاتصال بخدمة المزامنة.');
      final result = jsonDecode(utf8.decode(response.bodyBytes));
      if (result is! Map<String, dynamic> || result['ok'] != true)
        throw FormatException(
          result is Map
              ? '${result['message'] ?? 'لم يتم تأكيد الإرسال.'}'
              : 'لم يتم تأكيد الإرسال.',
        );
      return result;
    } finally {
      client.close();
    }
  }

  Future<String> sync() async {
    final key = await token();
    if (key.isEmpty)
      throw const FormatException('أدخل رمز الجهاز من لوحة المشرف أولاً.');
    // Send the directory before events, including when a batch is retried.
    final allStudents = await db.query('students', where: 'sent=0');
    final events = await db.query('checks', where: 'sent=0', orderBy: 'at');
    int confirmed = 0;
    for (int i = 0, j = 0; ;) {
      final batchS = allStudents.skip(i).take(30).toList();
      final batchE = i + batchS.length == allStudents.length
          ? events.skip(j).take(30).toList()
          : <DbRow>[];
      final reply = await send(key, batchS, batchE);
      final studentIds = (reply['students'] as List).cast<String>().toSet();
      final checkIds = (reply['checks'] as List).cast<String>().toSet();
      await db.transaction((tx) async {
        for (final s in batchS.where((s) => studentIds.contains(s['id']))) {
          await tx.update(
            'students',
            {'sent': 1},
            where: 'id=?',
            whereArgs: [s['id']],
          );
          confirmed++;
        }
        for (final e in batchE.where((e) => checkIds.contains(e['id']))) {
          await tx.update(
            'checks',
            {'sent': 1},
            where: 'id=?',
            whereArgs: [e['id']],
          );
          confirmed++;
        }
        for (final entry in reply['roster'] as List) {
          await tx.insert('students', {
            'id': entry[0],
            'name': entry[1],
            'created': entry[2],
            'sent': 1,
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        }
      });
      i += batchS.length;
      j += batchE.length;
      if (i >= allStudents.length && j >= events.length) break;
    }
    final left = await pending();
    return left == 0
        ? 'تمت المزامنة. السجلات المؤكدة: $confirmed.'
        : 'تم تأكيد $confirmed. المتبقي: $left. زامن جهاز تسجيل الطالب أولاً ثم حاول مجدداً.';
  }
}

