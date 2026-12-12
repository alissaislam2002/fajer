import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:share_plus/share_plus.dart';
import 'design.dart';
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
    title: 'مشرف فرسان الفجر',
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: fajrTheme(),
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
    final register = reg!;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => Scanner(
          onScan: (raw) async {
            final message = await register.scan(raw);
            await refresh();
            return message;
          },
        ),
      ),
    );
  }

  Future<void> sync() async {
    if (syncing) return;
    setState(() {
      syncing = true;
      notice = 'جارٍ مزامنة سجلات الحضور…';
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
      try {
        await refresh();
      } finally {
        if (mounted) setState(() => syncing = false);
      }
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
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      toolbarHeight: 72,
      titleSpacing: 20,
      title: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.asset('assets/mosque.png', width: 42, height: 42),
          ),
          const SizedBox(width: 11),
          const Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'فرسان الفجر',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
                Text(
                  'مسجد البديوي',
                  style: TextStyle(fontSize: 12, color: muted),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: page,
      onDestinationSelected: (index) {
        FocusScope.of(context).unfocus();
        setState(() => page = index);
      },
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.fact_check_outlined),
          selectedIcon: Icon(Icons.fact_check),
          label: 'الحضور',
        ),
        NavigationDestination(
          icon: Icon(Icons.groups_outlined),
          selectedIcon: Icon(Icons.groups),
          label: 'الطلاب',
        ),
        NavigationDestination(
          icon: Icon(Icons.cloud_sync_outlined),
          selectedIcon: Icon(Icons.cloud_sync),
          label: 'المزامنة',
        ),
      ],
    ),
    body: SafeArea(
      top: false,
      child: reg == null
          ? Center(
              child: setupError.isEmpty
                  ? const CircularProgressIndicator()
                  : Text(setupError),
            )
          : Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: ListView(
                  key: PageStorageKey(page),
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
                  children: [
                    if (notice.isNotEmpty) ...[
                      Semantics(
                        liveRegion: true,
                        child: Surface(
                          Row(
                            children: [
                              const Icon(Icons.info_outline, color: pine),
                              const SizedBox(width: 10),
                              Expanded(child: Text(notice)),
                              IconButton(
                                tooltip: 'إغلاق الرسالة',
                                onPressed: () => say(''),
                                icon: const Icon(Icons.close, size: 19),
                              ),
                            ],
                          ),
                          padding: const EdgeInsetsDirectional.fromSTEB(
                            12,
                            4,
                            8,
                            4,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    ...switch (page) {
                      0 => attendanceView(context),
                      1 => studentsView(),
                      _ => syncView(),
                    },
                  ],
                ),
              ),
            ),
    ),
  );

  List<Widget> attendanceView(BuildContext context) {
    final date = DateTime.now().toUtc().add(const Duration(hours: 3));
    return [
      FajrHero(
        label: MaterialLocalizations.of(context).formatFullDate(date),
        title: 'حضور الفجر',
        caption: 'السجل المركزي بعد آخر مزامنة والحضور المحفوظ على الجهاز',
        child: Row(
          children: [
            Text(
              '${checks.length}',
              style: const TextStyle(
                color: gold,
                fontSize: 38,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(width: 10),
            const Flexible(
              child: Text(
                'تسجيل حضور اليوم',
                style: TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 18),
      FilledButton.icon(
        onPressed: scan,
        icon: const Icon(Icons.qr_code_scanner),
        label: const Text('مسح بطاقة طالب'),
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: manualAttendance,
        icon: const Icon(Icons.person_search_outlined),
        label: const Text('التسجيل بالاسم أو المعرّف'),
      ),
      const SizedBox(height: 16),
      const SectionTitle('سجلّ اليوم'),
      if (checks.isEmpty)
        const EmptyState(
          Icons.fact_check_outlined,
          'سجلّ اليوم فارغ',
          'امسح بطاقة أو اختر طالباً لتسجيل حضوره.',
        )
      else
        Surface(
          Column(
            children: [
              for (final (index, row) in checks.indexed) ...[
                if (index > 0) const Divider(height: 1, color: line),
                ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xffe6efe7),
                    foregroundColor: pine,
                    child: Icon(Icons.check, size: 20),
                  ),
                  title: Text(
                    (row['name'] ?? 'بطاقة بانتظار المطابقة').toString(),
                  ),
                  subtitle: Text(
                    row['sent'] == 1 ? 'تمت المزامنة' : 'محفوظ على الجهاز',
                  ),
                  trailing: row['at'] is String
                      ? Text(
                          DateTime.parse(row['at'] as String)
                              .toUtc()
                              .add(const Duration(hours: 3))
                              .toIso8601String()
                              .substring(11, 16),
                          textDirection: TextDirection.ltr,
                        )
                      : null,
                ),
              ],
            ],
          ),
          padding: EdgeInsets.zero,
        ),
    ];
  }

  List<Widget> studentsView() {
    final filtered = people
        .where((row) => matchesStudent(row, search))
        .toList();
    return [
      FajrHero(
        label: 'البطاقات',
        title: 'دليل الطلاب',
        caption: '${people.length} طالب في سجلّ هذا الجهاز',
      ),
      const SizedBox(height: 16),
      TextFormField(
        initialValue: search,
        onChanged: (value) => setState(() => search = value),
        decoration: const InputDecoration(
          labelText: 'بحث بالاسم أو المعرّف',
          prefixIcon: Icon(Icons.search),
        ),
      ),
      const SizedBox(height: 10),
      FilledButton.icon(
        onPressed: add,
        icon: const Icon(Icons.person_add_alt_1_outlined),
        label: const Text('تسجيل طالب وإصدار بطاقة'),
      ),
      const SizedBox(height: 16),
      SectionTitle(search.trim().isEmpty ? 'الطلاب' : 'نتائج البحث'),
      if (filtered.isEmpty)
        EmptyState(
          Icons.person_search_outlined,
          'لا توجد أسماء مطابقة',
          people.isEmpty
              ? 'زامن الجهاز لتنزيل السجلّ أو أضف طالباً.'
              : 'جرّب الاسم الكامل أو رقم البطاقة.',
        )
      else
        Surface(
          Column(
            children: [
              for (final (index, student) in filtered.indexed) ...[
                if (index > 0) const Divider(height: 1, color: line),
                ListTile(
                  onTap: () => card(student),
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xffe6efe7),
                    foregroundColor: pine,
                    child: Icon(Icons.qr_code_2),
                  ),
                  title: Text(student['name'] as String),
                  subtitle: Text(
                    'معرّف ${studentCode(student['id'] as String)}',
                  ),
                  trailing: const BackButtonIcon(),
                ),
              ],
            ],
          ),
          padding: EdgeInsets.zero,
        ),
    ];
  }

  List<Widget> syncView() => [
    FajrHero(
      label: 'السجل المركزي',
      title: 'مزامنة السجل',
      caption: pending == 0
          ? 'لا توجد سجلات معلّقة على هذا الجهاز.'
          : '$pending سجل بانتظار الإرسال',
    ),
    const SizedBox(height: 18),
    Surface(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionTitle('تبادل السجلات'),
          const Text(
            'تُرسل سجلات الحضور والطلاب من الجهاز، وتُنزّل الأسماء الجديدة من السجل المركزي.',
            style: TextStyle(color: muted),
          ),
          const SizedBox(height: 14),
          if (syncing) const LinearProgressIndicator(),
          if (syncing) const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: syncing ? null : sync,
            icon: const Icon(Icons.sync),
            label: Text(syncing ? 'جارٍ المزامنة…' : 'مزامنة الآن'),
          ),
        ],
      ),
    ),
    const SizedBox(height: 12),
    Surface(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionTitle('ربط جهاز المشرف'),
          const Text(
            'استخدم رمز الجهاز الصادر من لوحة إدارة المسجد.',
            style: TextStyle(color: muted),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: syncing ? null : pair,
            icon: const Icon(Icons.key),
            label: const Text('إدخال رمز الجهاز'),
          ),
        ],
      ),
    ),
  ];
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
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: ListView(
            padding: const EdgeInsets.all(18),
            children: [
              RepaintBoundary(
                key: key,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(26),
                  child: ColoredBox(
                    color: Colors.white,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        DecoratedBox(
                          decoration: const BoxDecoration(color: forest),
                          child: CustomPaint(
                            painter: const IslamicPattern(),
                            child: Padding(
                              padding: const EdgeInsets.all(22),
                              child: Column(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(13),
                                    child: Image.asset(
                                      'assets/mosque.png',
                                      width: 61,
                                      height: 61,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  const Text(
                                    'فرسان الفجر',
                                    style: TextStyle(
                                      color: gold,
                                      fontSize: 22,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const Text(
                                    'مسجد البديوي',
                                    style: TextStyle(color: Colors.white),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            children: [
                              Text(
                                widget.student['name'] as String,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 23,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 8),
                              AspectRatio(
                                aspectRatio: 1,
                                child: Center(
                                  child: QrImageView(
                                    data: '$qrPrefix${widget.student['id']}',
                                    backgroundColor: Colors.white,
                                    padding: const EdgeInsets.all(24),
                                  ),
                                ),
                              ),
                              const Text(
                                'معرّف الطالب',
                                style: TextStyle(color: muted),
                              ),
                              Text(
                                studentCode(widget.student['id'] as String),
                                style: const TextStyle(
                                  color: forest,
                                  fontSize: 28,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: share,
                icon: const Icon(Icons.share_outlined),
                label: const Text('مشاركة صورة البطاقة'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class Scanner extends StatefulWidget {
  const Scanner({required this.onScan, super.key});

  final Future<String> Function(String) onScan;
  @override
  State<Scanner> createState() => _ScannerState();
}

class _ScannerState extends State<Scanner> {
  final camera = MobileScannerController(
    formats: [BarcodeFormat.qrCode],
    detectionTimeoutMs: 200,
  );
  bool saving = false;
  bool scanError = false;
  String? lastCode;
  String feedback = '';

  Future<void> detect(BarcodeCapture capture) async {
    if (saving || !mounted) return;
    final codes = capture.barcodes
        .map((barcode) => barcode.rawValue)
        .whereType<String>();
    if (codes.isEmpty) return;
    final raw = codes.firstWhere(
      (code) => code.startsWith(qrPrefix),
      orElse: () => codes.first,
    );
    if (lastCode == raw) return;
    lastCode = raw;
    setState(() {
      saving = true;
      scanError = false;
      feedback = 'جارٍ حفظ الحضور…';
    });
    String message;
    bool failed = false;
    try {
      message = await widget.onScan(raw);
    } catch (error) {
      failed = true;
      message = error is FormatException
          ? error.message
          : 'تعذّر حفظ الحضور على الجهاز.';
    }
    if (!mounted) return;
    setState(() {
      saving = false;
      scanError = failed;
      feedback = message;
    });
  }

  @override
  void dispose() {
    camera.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: forest,
    appBar: AppBar(
      title: const Text('مسح بطاقة الحضور'),
      actions: [
        ValueListenableBuilder<MobileScannerState>(
          valueListenable: camera,
          builder: (context, state, _) => IconButton(
            tooltip: 'إضاءة الكاميرا',
            onPressed: state.torchState == TorchState.unavailable
                ? null
                : () => camera.toggleTorch(),
            icon: Icon(
              state.torchState == TorchState.on
                  ? Icons.flashlight_on
                  : Icons.flashlight_off,
            ),
          ),
        ),
      ],
    ),
    body: LayoutBuilder(
      builder: (context, constraints) {
        final side = (constraints.biggest.shortestSide * .67)
            .clamp(0.0, 300.0)
            .toDouble();
        final frame = Rect.fromCenter(
          center: constraints.biggest.center(Offset.zero),
          width: side,
          height: side,
        );
        return Stack(
          fit: StackFit.expand,
          children: [
            MobileScanner(
              controller: camera,
              scanWindow: frame,
              errorBuilder: (context, error) => const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'تعذّر تشغيل الكاميرا. تحقّق من إذن الكاميرا في إعدادات الجهاز.',
                    style: TextStyle(color: Colors.white),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
              onDetect: detect,
            ),
            ValueListenableBuilder<MobileScannerState>(
              valueListenable: camera,
              builder: (context, state, _) => state.isRunning
                  ? Positioned.fromRect(
                      rect: frame,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border.all(color: gold, width: 2),
                            borderRadius: BorderRadius.circular(22),
                          ),
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Card(
                    color: feedback.isEmpty || saving
                        ? null
                        : scanError
                        ? Theme.of(context).colorScheme.errorContainer
                        : const Color(0xffe6f4ea),
                    child: Semantics(
                      liveRegion: true,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                        child: Text(
                          feedback.isEmpty
                              ? 'ضع رمز البطاقة داخل الإطار'
                              : feedback,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}
