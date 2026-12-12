import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

typedef DbRow = Map<String, Object?>;
String nameKey(String name) => name
    .trim()
    .replaceAll(RegExp(r'\s+'), ' ')
    .replaceAll(RegExp(r'[\u0640\u064b-\u065f\u0670]'), '')
    .replaceAll(RegExp('[أإآٱ]'), 'ا')
    .replaceAll('ى', 'ي');
String studentCode(String id) {
  final prefix = id.substring(0, 8);
  if (id.substring(8, 14) == '-fa17-' &&
      RegExp(r'^00000[0-9]{3}$').hasMatch(prefix)) {
    return int.parse(prefix).toString();
  }
  return (1000 + int.parse(prefix, radix: 16) % 9000).toString();
}

bool matchesStudent(DbRow row, String query) {
  final id = row['id'] as String;
  final search = nameKey(query).toLowerCase().replaceAllMapped(
    RegExp('[٠-٩۰-۹]'),
    (match) {
      final digit = match[0]!.codeUnitAt(0);
      return (digit - (digit >= 0x6f0 ? 0x6f0 : 0x660)).toString();
    },
  );
  return nameKey(row['name'] as String).toLowerCase().contains(search) ||
      studentCode(id).contains(search) ||
      id.startsWith(search);
}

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
  Future<List<DbRow>> today() async {
    final day = attendanceDay(DateTime.now());
    final local = await db.rawQuery(
      'SELECT c.*,s.name FROM checks c LEFT JOIN students s ON c.student=s.id WHERE c.day=?',
      [day],
    );
    final snapshot = await centralAttendance(db, day);
    final central = snapshot ?? [];
    final ids = central
        .map((row) => row['student'])
        .whereType<String>()
        .toSet();
    final unlinkedNames = central
        .where((row) => row['student'] == null)
        .map((row) => nameKey(row['name'] as String))
        .toSet();
    return [
      ...central,
      ...local.where((row) {
        if (snapshot != null && row['sent'] == 1) return false;
        final name = row['name'] as String?;
        return !ids.contains(row['student']) &&
            (name == null || !unlinkedNames.contains(nameKey(name)));
      }),
    ]..sort(
      (a, b) =>
          ((b['at'] as String?) ?? '').compareTo((a['at'] as String?) ?? ''),
    );
  }

  Future<List<DbRow>?> centralAttendance(
    DatabaseExecutor source,
    String day,
  ) async {
    final result = await source.query(
      'settings',
      where: 'key=?',
      whereArgs: ['centralAttendance'],
    );
    if (result.isEmpty) return null;
    final snapshot = jsonDecode(result.single['value'] as String) as Map;
    if (snapshot['day'] != day) return null;
    return (snapshot['people'] as List).map<DbRow>((person) {
      return {
        'student': person[0],
        'name': person[1],
        'at': person[2],
        'sent': 1,
      };
    }).toList();
  }

  Future<void> saveCentralAttendance(Transaction tx, Object? snapshot) async {
    if (snapshot is! Map ||
        snapshot['day'] is! String ||
        snapshot['people'] is! List)
      return;
    final people = (snapshot['people'] as List).where((person) {
      return person is List &&
          person.length == 3 &&
          (person[0] == null || person[0] is String) &&
          person[1] is String &&
          (person[1] as String).trim().isNotEmpty &&
          (person[2] == null ||
              (person[2] is String &&
                  DateTime.tryParse(person[2] as String) != null));
    }).toList();
    await tx.insert('settings', {
      'key': 'centralAttendance',
      'value': jsonEncode({'day': snapshot['day'], 'people': people}),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<int> pending() async => Sqflite.firstIntValue(
    await db.rawQuery(
      'SELECT (SELECT count(*) FROM students WHERE sent=0)+(SELECT count(*) FROM checks WHERE sent=0)',
    ),
  )!;
  Future<DbRow> register(String input) async {
    final name = input.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (name.split(' ').length < 2 ||
        name.length > 100 ||
        RegExp(r'[=+@<>\x00-\x1f]').hasMatch(name) ||
        name.startsWith('-'))
      throw const FormatException('اكتب الاسم الكامل للطالب.');
    return db.transaction((tx) async {
      final existing = await tx.query('students');
      for (final student in existing) {
        if (nameKey(student['name'] as String) == nameKey(name)) return student;
      }
      final usedCodes = existing
          .map((row) => studentCode(row['id'] as String))
          .toSet();
      var id = const Uuid().v4();
      while (usedCodes.contains(studentCode(id))) {
        id = const Uuid().v4();
      }
      final row = {
        'id': id,
        'name': name,
        'created': DateTime.now().toUtc().toIso8601String(),
      };
      await tx.insert('students', row);
      return row;
    });
  }

  Future<String> scan(String raw) async {
    if (!raw.startsWith(qrPrefix))
      throw const FormatException('هذه ليست بطاقة فرسان الفجر.');
    final id = raw.substring(qrPrefix.length);
    if (!idPattern.hasMatch(id))
      throw const FormatException('رمز البطاقة غير صالح.');
    return record(id);
  }

  Future<String> record(String id) async {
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
      final name = who.isEmpty ? null : who.first['name'] as String?;
      final central = await centralAttendance(tx, day) ?? [];
      if (central.any(
        (row) =>
            row['student'] == id ||
            (row['student'] == null &&
                name != null &&
                nameKey(row['name'] as String) == nameKey(name)),
      )) {
        return 'حضور هذه البطاقة مسجّل اليوم.';
      }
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
          'today': true,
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
    final initial = await send(key, [], []);
    final roster = initial['roster'] as List;
    await db.transaction((tx) async {
      await saveRoster(tx, roster);
      await saveCentralAttendance(tx, initial['attendance']);
    });
    final byName = <String, Set<String>>{};
    for (final entry in roster) {
      byName
          .putIfAbsent(nameKey(entry[1] as String), () => {})
          .add(entry[0] as String);
    }
    final queued = await db.query('students', where: 'sent=0');
    final conflicts = queued
        .where((row) {
          final ids = byName[nameKey(row['name'] as String)];
          return ids != null && !ids.contains(row['id']);
        })
        .map((row) => row['id'])
        .toSet();
    final allStudents = queued
        .where((row) => !conflicts.contains(row['id']))
        .toList();
    final events = (await db.query(
      'checks',
      where: 'sent=0',
      orderBy: 'at',
    )).where((row) => !conflicts.contains(row['student'])).toList();
    int confirmed = 0;
    for (int i = 0, j = 0; ;) {
      final batchS = allStudents.skip(i).take(30).toList();
      final batchE = i + batchS.length == allStudents.length
          ? events.skip(j).take(30).toList()
          : <DbRow>[];
      if (batchS.isEmpty && batchE.isEmpty) break;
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
        await saveRoster(tx, reply['roster'] as List);
        await saveCentralAttendance(tx, reply['attendance']);
      });
      i += batchS.length;
      j += batchE.length;
      if (i >= allStudents.length && j >= events.length) break;
    }
    final left = await pending();
    if (conflicts.isNotEmpty) {
      return 'تم تأكيد $confirmed. يوجد ${conflicts.length} طالب بمعرّف مختلف في السجل المركزي. احتُفظ بسجلاتهم على الجهاز للمراجعة.';
    }
    return left == 0
        ? 'تمت المزامنة. السجلات المؤكدة: $confirmed.'
        : 'تم تأكيد $confirmed. المتبقي: $left. زامن جهاز تسجيل الطالب أولاً ثم حاول مجدداً.';
  }

  Future<void> saveRoster(Transaction tx, List roster) async {
    for (final entry in roster) {
      await tx.update(
        'students',
        {'name': entry[1]},
        where: 'id=? AND sent=1 AND name<>?',
        whereArgs: [entry[0], entry[1]],
      );
      await tx.insert('students', {
        'id': entry[0],
        'name': entry[1],
        'created': entry[2],
        'sent': 1,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    }
  }
}
