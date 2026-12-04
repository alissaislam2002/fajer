# فرسان الفجر – تطبيق مشرف مسجد البديوي

في تبويب الطلاب اختر «تسجيل طالب وإصدار بطاقة». أدخل الاسم الكامل ثم شارك صورة البطاقة أو اطبعها. تحمل البطاقة معرّف الطالب، ويستطيع أي مشرف مسحها حتى دون اتصال. اختر «مسح بطاقة طالب» وامنح التطبيق إذن الكاميرا. يظهر تأكيد محلي فور تسجيل المسح. يُحسب اليوم بتوقيت دمشق.

للربط، افتح لوحة إدارة المسجد واختر «ربط تطبيق المشرف». أنشئ رمزاً خاصاً بكل هاتف ثم أدخله في التطبيق عبر «إدخال رمز الجهاز». عند توفر الإنترنت، اضغط «مزامنة الآن». يصل سجل الطلاب إلى ورقة «الطلاب» والحضور إلى «الحضور» بوقت المسح الأصلي. تُحفظ العمليات المعلقة عند إغلاق التطبيق. مسح بيانات التطبيق أو حذفه قبل المزامنة يفقد السجلات المحلية. إذا أصدر مشرف بطاقة ومسحها مشرف آخر دون إنترنت، زامن هاتف الإصدار أولاً ثم هاتف المسح.

حضور المشرف يعتمد على مشاهدته للطالب في المسجد. لا يتطلب GPS ويقبل وقت المسح خارج نافذة التسجيل الذاتي.

## Building the Android app

Use Flutter 3.41.6, Java 17 and the Android SDK. From the extracted project directory:

    flutter pub get
    flutter analyze lib
    flutter build apk --release

The installer is build/app/outputs/flutter-apk/app-release.apk. The included GitHub Actions workflow can also build it on demand after the project is placed at the root of a repository. Download the Fajr-Admin-Android artifact from the completed build. The default Android template signs for internal testing. For upgrades across builds, configure a permanent signing key before distributing widely.

## إصدار البطاقات ومعرّفات الطلاب

لمشرف الجهاز، اضغط «مزامنة الآن» لتنزيل سجل الطلاب المركزي قبل إصدار بطاقات جديدة. من تبويب الحضور اختر «تسجيل بالاسم أو المعرّف» ثم اختر الطالب المطابق. يمكنك البحث بالاسم أو كتابة الرقم الظاهر على البطاقة. حُجزت الأرقام 101 إلى 174 للقائمة الأولية. يحصل الطالب الجديد على معرّف من أربعة أرقام. استخدم الاسم الظاهر بجانب الرقم للتأكد من الطالب.

