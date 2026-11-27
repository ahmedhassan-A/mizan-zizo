// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppStringsAr extends AppStrings {
  AppStringsAr([String locale = 'ar']) : super(locale);

  @override
  String get tabHome => 'الرئيسية';

  @override
  String get tabPrices => 'الأسعار';

  @override
  String get tabWallet => 'المحفظة';

  @override
  String get tabAlerts => 'التنبيهات';

  @override
  String get tabMore => 'المزيد';

  @override
  String get drawerBrand => 'ميزان';

  @override
  String get drawerNav => 'التنقل';

  @override
  String get drawerTools => 'الأدوات';

  @override
  String get drawerApp => 'التطبيق';

  @override
  String get convTitle => 'محوّل العملات';

  @override
  String get zakatCalc => 'حاسبة الزكاة';

  @override
  String get jewelryCalc => 'حاسبة المشغولات';

  @override
  String get compareDates => 'قارن بين تاريخين';

  @override
  String get settings => 'الإعدادات';

  @override
  String get ownerPanel => 'لوحة المالك';

  @override
  String get privacyPolicy => 'سياسة الخصوصية';

  @override
  String get terms => 'شروط الاستخدام';

  @override
  String get openMenu => 'فتح القائمة';

  @override
  String get convAmount => 'المبلغ';

  @override
  String get convFrom => 'من';

  @override
  String get convTo => 'إلى';

  @override
  String get convSwap => 'اعكس العملتين';

  @override
  String get convResult => 'النتيجة';

  @override
  String get convEnterNumber => 'اكتب رقم صحيح';

  @override
  String get convUnavailable => 'سعر العملة مش متاح دلوقتي';

  @override
  String get convStale => 'سعر الصرف قديم، النتيجة تقريبية وممكن تكون اختلفت.';

  @override
  String get convNote =>
      'التحويل بسعر الصرف المرجعي المعروض في تبويب الأسعار، مش سعر شراء أو بيع الصرافة أو البنك. السعر الفعلي عند التنفيذ بيختلف.';

  @override
  String get currencyEgp => 'جنيه مصري';

  @override
  String get langSection => 'اللغة';

  @override
  String get langArabic => 'العربية';

  @override
  String get langEnglish => 'English';

  @override
  String get langSystem => 'تابع النظام';

  @override
  String get retry => 'حاول تاني';

  @override
  String get priceLoadError => 'حصلت مشكلة في تحميل الأسعار';

  @override
  String get homeGreeting => 'صباح الفل، ده سعر الذهب دلوقتي';

  @override
  String get heroLabel => 'ذهب عيار 21 : بيع الكسر';

  @override
  String tradeLines(String buy, String sell) {
    return '$buy لو هتشتري · $sell لو هتبيع كسر';
  }

  @override
  String ifYouBuy(String v) {
    return '$v لو هتشتري';
  }

  @override
  String ifYouSellScrap(String v) {
    return '$v لو هتبيع كسر';
  }

  @override
  String get qaAddGold => 'أضف ذهب';

  @override
  String get qaAlert => 'تنبيه';

  @override
  String get qaZakat => 'الزكاة';

  @override
  String get qaCompare => 'قارن';

  @override
  String newAlerts(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: 'عندك $n تنبيهات جديدة',
      one: 'عندك تنبيه واحد جديد',
    );
    return '$_temp0';
  }

  @override
  String get stampGlobal => 'السوق العالمي';

  @override
  String get stampLocal => 'سوق محلي';

  @override
  String get stampDemo => 'بيانات تجريبية';

  @override
  String get staleOutdated => 'غير محدّث';

  @override
  String get staleLate => 'متأخر';

  @override
  String fxDaily(String date) {
    return '· سعر الصرف مرجعي يومي بتاريخ $date';
  }

  @override
  String get estimatedTag => 'تقديري';

  @override
  String get loadingLabel => 'بيحمّل';

  @override
  String get priceSource => 'مصدر السعر';

  @override
  String get whatGlobal =>
      'السعر مشتق من سعر الذهب والفضة العالمي بالدولار للأوقية مضروبًا في سعر الدولار/الجنيه المرجعي. ده مش سعر محل بعينه، وأسعار الصاغة المحلية ممكن تختلف، فكل أرقام البيع والشراء تقديرية.';

  @override
  String get whatLocal =>
      'سعر سوق محلي تقديري، ومش مأخوذ من مصدر مرخص رسميًّا.';

  @override
  String get whatDemo =>
      'بيانات تجريبية للتجربة بس، مش أسعار حقيقية ولا تصلح لقرار شراء أو بيع.';

  @override
  String lastUpdate(String age) {
    return 'آخر تحديث: $age.';
  }

  @override
  String get staleOutdatedLine =>
      'السعر قديم ومش محدّث، فالأرقام المبنية عليه مخفية أو معطلة لحد ما يتحدث.';

  @override
  String get staleLateLine => 'السعر متأخر عن آخر تحديث، خد بالك.';

  @override
  String get fxDailyLine => 'سعر الصرف مرجعي يومي، مش لحظي.';

  @override
  String get pricesSegGold => 'ذهب';

  @override
  String get pricesSegSilver => 'فضة';

  @override
  String get pricesSegCurrencies => 'عملات';

  @override
  String get searchByName => 'ابحث بالاسم...';

  @override
  String get shareAsImage => 'شارك السعر كصورة';

  @override
  String get errorShort => 'خطأ';

  @override
  String get assetNotFound => 'الأصل ده مش موجود';

  @override
  String globalUsdLine(String v) {
    return '\\\$$v عالميًّا';
  }

  @override
  String equivGram(String v) {
    return 'سعر الجرام المعادل: $v';
  }

  @override
  String get makeAlert => 'اعمل تنبيه';

  @override
  String get alertsMetalsOnly => 'التنبيهات متاحة للذهب والفضة بس.';

  @override
  String get offlineBanner => 'انت مش متصل — بنعرض آخر قيم محفوظة';

  @override
  String get yourWallet => 'محفظتك';

  @override
  String get basisDemo => 'بيانات تجريبية';

  @override
  String get basisLocal => 'مبني على سعر محلي مغذّى';

  @override
  String get basisGlobal => 'مبني على السعر العالمي المشتق، مش عرض صايغ';

  @override
  String get pcSemNoPrice =>
      'محفظتك، لا يوجد سعر صالح لقطعك الآن، افتح المحفظة';

  @override
  String pcSemValue(String v, String basis) {
    return 'محفظتك، القيمة التقديرية $v، افتح المحفظة. $basis';
  }

  @override
  String pcHint(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: 'مبيعات',
      one: 'بيع',
    );
    return 'تنبيه: فيه $n $_temp0 مش محسوبة في الدفتر، فأوزان الأكياس والإجماليات ممكن تكون مش دقيقة';
  }

  @override
  String get pcSomeStale => 'بعض الأسعار متأخرة، القيمة قد تكون قديمة';

  @override
  String get pcNoValidPrice => 'مفيش سعر صالح لقطعك دلوقتي، فمفيش إجمالي';

  @override
  String get pcUnresolvedOne =>
      'فيه بيع مش محسوب في الدفتر، فأوزان الأكياس والإجماليات هنا ممكن تكون مش دقيقة. راجعه من المحفظة.';

  @override
  String pcUnresolvedMany(int n) {
    return 'فيه $n مبيعات مش محسوبة في الدفتر، فأوزان الأكياس والإجماليات هنا ممكن تكون مش دقيقة. راجعها من المحفظة.';
  }

  @override
  String pcPiecesCount(int n) {
    return 'عدد القطع: $n';
  }

  @override
  String pcExcluded(int n) {
    return 'مستثنى $n قطعة بلا سعر صالح';
  }

  @override
  String get themeDark => 'غامق';

  @override
  String get themeLight => 'فاتح';

  @override
  String get themeSystem => 'تابع النظام';

  @override
  String get secAppearance => 'المظهر';

  @override
  String get secNumerals => 'الأرقام';

  @override
  String get numWestern => 'غربية 123';

  @override
  String get numArabic => 'عربية ١٢٣';

  @override
  String get secFavorites => 'المفضلة في الرئيسية';

  @override
  String get secAccount => 'الحساب';

  @override
  String get secBackup => 'النسخ الاحتياطي';

  @override
  String get secNotifications => 'الإشعارات';

  @override
  String get secLegal => 'القانونية';

  @override
  String get secAbout => 'عن التطبيق';

  @override
  String get aboutVersion =>
      'نسخة تطوير 0.1 — الأسعار الحالية بيانات تجريبية موسومة';

  @override
  String get secLockPrivacy => 'القفل والخصوصية';

  @override
  String get lockApp => 'قفل التطبيق';

  @override
  String get lockOn => 'مفعّل — حماية عرض محلية مش تشفير';

  @override
  String get lockOff => 'خامل — الرقم السري بيتحفظ مشتقًا مش نصًا صريحًا';

  @override
  String get lockTimeout => 'مهلة القفل';

  @override
  String get hideSensitive => 'إخفاء الأرقام الحساسة';

  @override
  String get hideSensitiveSub =>
      'يستبدل المبالغ بنقاط في المحفظة والزكاة لحد ما تطفيها';

  @override
  String get weeklySummary => 'ملخص أسبوعي في المحفظة';

  @override
  String get weeklySummarySub =>
      'بطاقة جوه التطبيق بس، مفيش إشعارات. مطفية لحد ما تفعّلها';

  @override
  String get setPin => 'عيّن رقم سري';

  @override
  String get pinNoRecovery =>
      'لو نسيت الرقم السري مفيش استعادة محلية — هتحتاج تعيد تسجيل الدخول وضبط القفل من الأول';

  @override
  String get pinLabel => 'الرقم السري (4 أرقام على الأقل)';

  @override
  String get pinConfirm => 'أكد الرقم السري';

  @override
  String get pinTooShort => 'الرقم السري 4 أرقام على الأقل';

  @override
  String get pinMismatch => 'الرقمان مش متطابقين';

  @override
  String get enableLock => 'فعّل القفل';

  @override
  String get favKarats => 'العيارات والمعادن';

  @override
  String get favCurrencies => 'العملات';

  @override
  String get favNote =>
      'بتتحكم في اللي يظهر في بطاقة الرئيسية بس. الأسعار كلها بالجنيه المصري.';

  @override
  String get tilt3d => 'ميل المجسّمات مع الجهاز';

  @override
  String get tilt3dSub =>
      'المجسّمات الذهبية تميل وتلمع مع حركة الموبايل. أوقفها لتوفير البطارية.';
}
