import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:share_plus/share_plus.dart';
import 'store.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const Fajr());
}

class Fajr extends StatelessWidget {
  const Fajr({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'مشرف رجال الفجر',
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff175645)),
      useMaterial3: true,
      scaffoldBackgroundColor: const Color(0xfff3f6f2),
    ),
    home: const Home(),
  );
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _Home();
}

class _Home extends State<Home> {
  Register? reg;
  List<DbRow> people = [], checks = [];
  int page = 0, pending = 0;
  String search = '', notice = '', setupError = '';
  bool syncing = false;
  @override
  void initState() {
    super.initState();
    start();
  }

  Future<void> start() async {
    try {
      reg = await Register.open();
      await refresh();
    } catch (e) {
      if (mounted) setState(() => setupError = 'تعذّر فتح سجل الجهاز: $e');
    }
  }

  Future<void> refresh() async {
    final r = reg!;
    final p = await r.students(), c = await r.today();
    final n = await r.pending();
    if (mounted)
      setState(() {
        people = p;
        checks = c;
        pending = n;
      });
  }

  Future<String?> input(
    String title,
    String label, {
    bool secret = false,
  }) async {
    String value = '';
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          autofocus: true,
          obscureText: secret,
          autocorrect: !secret,
          enableSuggestions: !secret,
          onChanged: (s) => value = s,
          decoration: InputDecoration(labelText: label),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, value),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }

  void say(String text) {
    if (mounted) setState(() => notice = text);
  }

  Future<void> add() async {
    final name = await input('تسجيل طالب', 'الاسم الكامل');
    if (name == null || !mounted) return;
    try {
      final row = await reg!.register(name);
      await refresh();
      await card(row);
    } catch (e) {
      say(e is FormatException ? e.message : 'تعذّر حفظ الطالب على الجهاز.');
    }
  }

  Future<void> manualAttendance() async {
    final student = await Navigator.push<DbRow>(
      context,
      MaterialPageRoute(builder: (_) => StudentLookup(people)),
    );
    if (student == null) return;
    try {
      say(await reg!.record(student['id'] as String));
      await refresh();
    } catch (_) {
      say('تعذّر حفظ الحضور على الجهاز.');
    }
  }

  Future<void> card(DbRow student) async {
    if (mounted)
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => StudentCard(student)),
      );
  }

  Future<void> scan() async {
    final raw = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const Scanner()),
    );
    if (raw == null) return;
    try {
      say(await reg!.scan(raw));
      await refresh();
    } catch (e) {
      say(e is FormatException ? e.message : 'تعذّر حفظ الحضور على الجهاز.');
    }
  }

  Future<void> sync() async {
    if (syncing) return;
    setState(() {
      syncing = true;
      notice = 'جارٍ إرسال السجلات…';
    });
    try {
      say(await reg!.sync());
    } catch (e) {
      say(
        e is FormatException && e.message.contains(RegExp('[ء-ي]'))
            ? e.message
            : 'تعذّرت المزامنة. السجلات محفوظة على الجهاز؛ حاول عند توفر الإنترنت.',
      );
    } finally {
      await refresh();
      if (mounted) setState(() => syncing = false);
    }
  }

  Future<void> pair() async {
    final value = await input(
      'ربط جهاز المشرف',
      'رمز الجهاز من لوحة الإدارة',
      secret: true,
    );
    if (value == null || value.trim().isEmpty) return;
    await reg!.setToken(value);
    say('حُفظ الرمز. اضغط مزامنة للتحقق منه.');
  }

  @override
  Widget build(BuildContext context) {
    final filtered = people.where((s) => matchesStudent(s, search)).toList();
    return Scaffold(
      appBar: AppBar(
        leading: Padding(
          padding: const EdgeInsets.all(8),
          child: Image.asset('assets/mosque.png'),
        ),
        title: const Text('مسجد البديوي · رجال الفجر'),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: page,
        onDestinationSelected: (i) => setState(() => page = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.how_to_reg), label: 'الحضور'),
          NavigationDestination(icon: Icon(Icons.groups), label: 'الطلاب'),
          NavigationDestination(icon: Icon(Icons.sync), label: 'المزامنة'),
        ],
      ),
      body: SafeArea(
        child: reg == null
            ? Center(
                child: Text(
                  setupError.isEmpty ? 'جارٍ فتح السجل…' : setupError,
                ),
              )
            : ListView(
                padding: const EdgeInsets.all(18),
                children: [
                  if (notice.isNotEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(notice, semanticsLabel: notice),
                      ),
                    ),
                  if (page == 0) ...[
                    Text(
                      'حضور اليوم',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    Text('عدد الحضور المسجّل: ${checks.length}'),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: scan,
                      icon: const Icon(Icons.qr_code_scanner),
                      label: const Text('مسح بطاقة طالب'),
                    ),
                    OutlinedButton.icon(
                      onPressed: manualAttendance,
                      icon: const Icon(Icons.person_search),
                      label: const Text('تسجيل بالاسم أو المعرّف'),
                    ),
                    if (checks.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Text('لا توجد تسجيلات اليوم على هذا الجهاز.'),
                      ),
                    for (final c in checks)
                      ListTile(
                        title: Text(
                          (c['name'] ?? 'بطاقة بانتظار مطابقة الطالب')
                              .toString(),
                        ),
                        subtitle: Text(
                          c['sent'] == 1 ? 'تمت المزامنة' : 'محفوظ على الجهاز',
                        ),
                        trailing: Text(
                          DateTime.parse(c['at'] as String)
                              .toUtc()
                              .add(const Duration(hours: 3))
                              .toIso8601String()
                              .substring(11, 16),
                        ),
                      ),
                  ],
                  if (page == 1) ...[
                    FilledButton.icon(
                      onPressed: add,
                      icon: const Icon(Icons.person_add),
                      label: const Text('تسجيل طالب وإصدار بطاقة'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      decoration: const InputDecoration(
                        labelText: 'بحث بالاسم أو المعرّف',
                        prefixIcon: Icon(Icons.search),
                      ),
                      onChanged: (s) => setState(() => search = s),
                    ),
                    for (final s in filtered)
                      ListTile(
                        onTap: () => card(s),
                        leading: const Icon(Icons.qr_code),
                        title: Text(s['name'] as String),
                        subtitle: Text(studentCode(s['id'] as String)),
                      ),
                  ],
                  if (page == 2) ...[
                    Text(
                      'مزامنة السجل',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    Text('سجلات بانتظار الإرسال: $pending'),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: syncing ? null : sync,
                      icon: const Icon(Icons.cloud_upload),
                      label: const Text('مزامنة الآن'),
                    ),
                    TextButton(
                      onPressed: syncing ? null : pair,
                      child: const Text('إدخال رمز الجهاز'),
                    ),
                    const Text(
                      'أنشئ رمز الجهاز من لوحة إدارة المسجد. عند المزامنة تُرسل التسجيلات المحفوظة وتُحدَّث قائمة الطلاب.',
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}

class StudentLookup extends StatefulWidget {
  final List<DbRow> students;
  const StudentLookup(this.students, {super.key});

  @override
  State<StudentLookup> createState() => _StudentLookupState();
}

class _StudentLookupState extends State<StudentLookup> {
  String query = '';

  @override
  Widget build(BuildContext context) {
    final results = widget.students
        .where((row) => matchesStudent(row, query))
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('تسجيل الحضور يدوياً')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'اسم الطالب أو معرّفه',
              ),
              onChanged: (value) => setState(() => query = value),
            ),
          ),
          Expanded(
            child: results.isEmpty
                ? const Center(child: Text('لا توجد أسماء مطابقة على الجهاز.'))
                : ListView.builder(
                    itemCount: results.length,
                    itemBuilder: (context, index) {
                      final student = results[index];
                      return ListTile(
                        title: Text(student['name'] as String),
                        subtitle: Text(studentCode(student['id'] as String)),
                        trailing: const Icon(Icons.how_to_reg),
                        onTap: () => Navigator.pop(context, student),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class StudentCard extends StatefulWidget {
  final DbRow student;
  const StudentCard(this.student, {super.key});
  @override
  State<StudentCard> createState() => _CardState();
}

class _CardState extends State<StudentCard> {
  final key = GlobalKey();
  Future<void> share() async {
    try {
      final boundary =
          key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (bytes == null) return;
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(bytes.buffer.asUint8List(), mimeType: 'image/png'),
          ],
          fileNameOverrides: ['fajr-card.png'],
        ),
      );
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تعذّرت مشاركة البطاقة. يمكنك التقاط صورة للشاشة.'),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('بطاقة الطالب')),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        RepaintBoundary(
          key: key,
          child: Container(
            color: Colors.white,
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Image.asset('assets/mosque.png', height: 94),
                const Text('مسجد البديوي · تحدي رجال الفجر'),
                const SizedBox(height: 8),
                Text(
                  widget.student['name'] as String,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                QrImageView(
                  data: '$qrPrefix${widget.student['id']}',
                  size: 240,
                  backgroundColor: Colors.white,
                  padding: const EdgeInsets.all(16),
                ),
                Text(
                  'معرّف الطالب ${studentCode(widget.student['id'] as String)}',
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: share,
          icon: const Icon(Icons.share),
          label: const Text('مشاركة صورة البطاقة'),
        ),
      ],
    ),
  );
}

class Scanner extends StatefulWidget {
  const Scanner({super.key});
  @override
  State<Scanner> createState() => _ScannerState();
}

class _ScannerState extends State<Scanner> {
  bool done = false;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('مسح بطاقة الحضور')),
    body: MobileScanner(
      errorBuilder: (ctx, error) => Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Text(
            'تعذّر تشغيل الكاميرا. تحقّق من إذن الكاميرا في إعدادات الجهاز.\n${error.errorCode.name}',
          ),
        ),
      ),
      onDetect: (capture) {
        for (final barcode in capture.barcodes) {
          final raw = barcode.rawValue;
          if (raw != null && !done) {
            done = true;
            Navigator.pop(context, raw);
            break;
          }
        }
      },
    ),
  );
}
