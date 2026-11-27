import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppStrings
/// returned by `AppStrings.of(context)`.
///
/// Applications need to include `AppStrings.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppStrings.localizationsDelegates,
///   supportedLocales: AppStrings.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppStrings.supportedLocales
/// property.
abstract class AppStrings {
  AppStrings(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppStrings of(BuildContext context) {
    return Localizations.of<AppStrings>(context, AppStrings)!;
  }

  static const LocalizationsDelegate<AppStrings> delegate =
      _AppStringsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar'),
    Locale('en'),
  ];

  /// No description provided for @tabHome.
  ///
  /// In ar, this message translates to:
  /// **'الرئيسية'**
  String get tabHome;

  /// No description provided for @tabPrices.
  ///
  /// In ar, this message translates to:
  /// **'الأسعار'**
  String get tabPrices;

  /// No description provided for @tabWallet.
  ///
  /// In ar, this message translates to:
  /// **'المحفظة'**
  String get tabWallet;

  /// No description provided for @tabAlerts.
  ///
  /// In ar, this message translates to:
  /// **'التنبيهات'**
  String get tabAlerts;

  /// No description provided for @tabMore.
  ///
  /// In ar, this message translates to:
  /// **'المزيد'**
  String get tabMore;

  /// No description provided for @drawerBrand.
  ///
  /// In ar, this message translates to:
  /// **'ميزان'**
  String get drawerBrand;

  /// No description provided for @drawerNav.
  ///
  /// In ar, this message translates to:
  /// **'التنقل'**
  String get drawerNav;

  /// No description provided for @drawerTools.
  ///
  /// In ar, this message translates to:
  /// **'الأدوات'**
  String get drawerTools;

  /// No description provided for @drawerApp.
  ///
  /// In ar, this message translates to:
  /// **'التطبيق'**
  String get drawerApp;

  /// No description provided for @convTitle.
  ///
  /// In ar, this message translates to:
  /// **'محوّل العملات'**
  String get convTitle;

  /// No description provided for @zakatCalc.
  ///
  /// In ar, this message translates to:
  /// **'حاسبة الزكاة'**
  String get zakatCalc;

  /// No description provided for @jewelryCalc.
  ///
  /// In ar, this message translates to:
  /// **'حاسبة المشغولات'**
  String get jewelryCalc;

  /// No description provided for @compareDates.
  ///
  /// In ar, this message translates to:
  /// **'قارن بين تاريخين'**
  String get compareDates;

  /// No description provided for @settings.
  ///
  /// In ar, this message translates to:
  /// **'الإعدادات'**
  String get settings;

  /// No description provided for @ownerPanel.
  ///
  /// In ar, this message translates to:
  /// **'لوحة المالك'**
  String get ownerPanel;

  /// No description provided for @privacyPolicy.
  ///
  /// In ar, this message translates to:
  /// **'سياسة الخصوصية'**
  String get privacyPolicy;

  /// No description provided for @terms.
  ///
  /// In ar, this message translates to:
  /// **'شروط الاستخدام'**
  String get terms;

  /// No description provided for @openMenu.
  ///
  /// In ar, this message translates to:
  /// **'فتح القائمة'**
  String get openMenu;

  /// No description provided for @convAmount.
  ///
  /// In ar, this message translates to:
  /// **'المبلغ'**
  String get convAmount;

  /// No description provided for @convFrom.
  ///
  /// In ar, this message translates to:
  /// **'من'**
  String get convFrom;

  /// No description provided for @convTo.
  ///
  /// In ar, this message translates to:
  /// **'إلى'**
  String get convTo;

  /// No description provided for @convSwap.
  ///
  /// In ar, this message translates to:
  /// **'اعكس العملتين'**
  String get convSwap;

  /// No description provided for @convResult.
  ///
  /// In ar, this message translates to:
  /// **'النتيجة'**
  String get convResult;

  /// No description provided for @convEnterNumber.
  ///
  /// In ar, this message translates to:
  /// **'اكتب رقم صحيح'**
  String get convEnterNumber;

  /// No description provided for @convUnavailable.
  ///
  /// In ar, this message translates to:
  /// **'سعر العملة مش متاح دلوقتي'**
  String get convUnavailable;

  /// No description provided for @convStale.
  ///
  /// In ar, this message translates to:
  /// **'سعر الصرف قديم، النتيجة تقريبية وممكن تكون اختلفت.'**
  String get convStale;

  /// No description provided for @convNote.
  ///
  /// In ar, this message translates to:
  /// **'التحويل بسعر الصرف المرجعي المعروض في تبويب الأسعار، مش سعر شراء أو بيع الصرافة أو البنك. السعر الفعلي عند التنفيذ بيختلف.'**
  String get convNote;

  /// No description provided for @currencyEgp.
  ///
  /// In ar, this message translates to:
  /// **'جنيه مصري'**
  String get currencyEgp;

  /// No description provided for @langSection.
  ///
  /// In ar, this message translates to:
  /// **'اللغة'**
  String get langSection;

  /// No description provided for @langArabic.
  ///
  /// In ar, this message translates to:
  /// **'العربية'**
  String get langArabic;

  /// No description provided for @langEnglish.
  ///
  /// In ar, this message translates to:
  /// **'English'**
  String get langEnglish;

  /// No description provided for @langSystem.
  ///
  /// In ar, this message translates to:
  /// **'تابع النظام'**
  String get langSystem;

  /// No description provided for @retry.
  ///
  /// In ar, this message translates to:
  /// **'حاول تاني'**
  String get retry;

  /// No description provided for @priceLoadError.
  ///
  /// In ar, this message translates to:
  /// **'حصلت مشكلة في تحميل الأسعار'**
  String get priceLoadError;

  /// No description provided for @homeGreeting.
  ///
  /// In ar, this message translates to:
  /// **'صباح الفل، ده سعر الذهب دلوقتي'**
  String get homeGreeting;

  /// No description provided for @heroLabel.
  ///
  /// In ar, this message translates to:
  /// **'ذهب عيار 21 : بيع الكسر'**
  String get heroLabel;

  /// No description provided for @tradeLines.
  ///
  /// In ar, this message translates to:
  /// **'{buy} لو هتشتري · {sell} لو هتبيع كسر'**
  String tradeLines(String buy, String sell);

  /// No description provided for @ifYouBuy.
  ///
  /// In ar, this message translates to:
  /// **'{v} لو هتشتري'**
  String ifYouBuy(String v);

  /// No description provided for @ifYouSellScrap.
  ///
  /// In ar, this message translates to:
  /// **'{v} لو هتبيع كسر'**
  String ifYouSellScrap(String v);

  /// No description provided for @qaAddGold.
  ///
  /// In ar, this message translates to:
  /// **'أضف ذهب'**
  String get qaAddGold;

  /// No description provided for @qaAlert.
  ///
  /// In ar, this message translates to:
  /// **'تنبيه'**
  String get qaAlert;

  /// No description provided for @qaZakat.
  ///
  /// In ar, this message translates to:
  /// **'الزكاة'**
  String get qaZakat;

  /// No description provided for @qaCompare.
  ///
  /// In ar, this message translates to:
  /// **'قارن'**
  String get qaCompare;

  /// No description provided for @newAlerts.
  ///
  /// In ar, this message translates to:
  /// **'{n, plural, =1{عندك تنبيه واحد جديد} other{عندك {n} تنبيهات جديدة}}'**
  String newAlerts(int n);

  /// No description provided for @stampGlobal.
  ///
  /// In ar, this message translates to:
  /// **'السوق العالمي'**
  String get stampGlobal;

  /// No description provided for @stampLocal.
  ///
  /// In ar, this message translates to:
  /// **'سوق محلي'**
  String get stampLocal;

  /// No description provided for @stampDemo.
  ///
  /// In ar, this message translates to:
  /// **'بيانات تجريبية'**
  String get stampDemo;

  /// No description provided for @staleOutdated.
  ///
  /// In ar, this message translates to:
  /// **'غير محدّث'**
  String get staleOutdated;

  /// No description provided for @staleLate.
  ///
  /// In ar, this message translates to:
  /// **'متأخر'**
  String get staleLate;

  /// No description provided for @fxDaily.
  ///
  /// In ar, this message translates to:
  /// **'· سعر الصرف مرجعي يومي بتاريخ {date}'**
  String fxDaily(String date);

  /// No description provided for @estimatedTag.
  ///
  /// In ar, this message translates to:
  /// **'تقديري'**
  String get estimatedTag;

  /// No description provided for @loadingLabel.
  ///
  /// In ar, this message translates to:
  /// **'بيحمّل'**
  String get loadingLabel;

  /// No description provided for @priceSource.
  ///
  /// In ar, this message translates to:
  /// **'مصدر السعر'**
  String get priceSource;

  /// No description provided for @whatGlobal.
  ///
  /// In ar, this message translates to:
  /// **'السعر مشتق من سعر الذهب والفضة العالمي بالدولار للأوقية مضروبًا في سعر الدولار/الجنيه المرجعي. ده مش سعر محل بعينه، وأسعار الصاغة المحلية ممكن تختلف، فكل أرقام البيع والشراء تقديرية.'**
  String get whatGlobal;

  /// No description provided for @whatLocal.
  ///
  /// In ar, this message translates to:
  /// **'سعر سوق محلي تقديري، ومش مأخوذ من مصدر مرخص رسميًّا.'**
  String get whatLocal;

  /// No description provided for @whatDemo.
  ///
  /// In ar, this message translates to:
  /// **'بيانات تجريبية للتجربة بس، مش أسعار حقيقية ولا تصلح لقرار شراء أو بيع.'**
  String get whatDemo;

  /// No description provided for @lastUpdate.
  ///
  /// In ar, this message translates to:
  /// **'آخر تحديث: {age}.'**
  String lastUpdate(String age);

  /// No description provided for @staleOutdatedLine.
  ///
  /// In ar, this message translates to:
  /// **'السعر قديم ومش محدّث، فالأرقام المبنية عليه مخفية أو معطلة لحد ما يتحدث.'**
  String get staleOutdatedLine;

  /// No description provided for @staleLateLine.
  ///
  /// In ar, this message translates to:
  /// **'السعر متأخر عن آخر تحديث، خد بالك.'**
  String get staleLateLine;

  /// No description provided for @fxDailyLine.
  ///
  /// In ar, this message translates to:
  /// **'سعر الصرف مرجعي يومي، مش لحظي.'**
  String get fxDailyLine;

  /// No description provided for @pricesSegGold.
  ///
  /// In ar, this message translates to:
  /// **'ذهب'**
  String get pricesSegGold;

  /// No description provided for @pricesSegSilver.
  ///
  /// In ar, this message translates to:
  /// **'فضة'**
  String get pricesSegSilver;

  /// No description provided for @pricesSegCurrencies.
  ///
  /// In ar, this message translates to:
  /// **'عملات'**
  String get pricesSegCurrencies;

  /// No description provided for @searchByName.
  ///
  /// In ar, this message translates to:
  /// **'ابحث بالاسم...'**
  String get searchByName;

  /// No description provided for @shareAsImage.
  ///
  /// In ar, this message translates to:
  /// **'شارك السعر كصورة'**
  String get shareAsImage;

  /// No description provided for @errorShort.
  ///
  /// In ar, this message translates to:
  /// **'خطأ'**
  String get errorShort;

  /// No description provided for @assetNotFound.
  ///
  /// In ar, this message translates to:
  /// **'الأصل ده مش موجود'**
  String get assetNotFound;

  /// No description provided for @globalUsdLine.
  ///
  /// In ar, this message translates to:
  /// **'\\\${v} عالميًّا'**
  String globalUsdLine(String v);

  /// No description provided for @equivGram.
  ///
  /// In ar, this message translates to:
  /// **'سعر الجرام المعادل: {v}'**
  String equivGram(String v);

  /// No description provided for @makeAlert.
  ///
  /// In ar, this message translates to:
  /// **'اعمل تنبيه'**
  String get makeAlert;

  /// No description provided for @alertsMetalsOnly.
  ///
  /// In ar, this message translates to:
  /// **'التنبيهات متاحة للذهب والفضة بس.'**
  String get alertsMetalsOnly;

  /// No description provided for @offlineBanner.
  ///
  /// In ar, this message translates to:
  /// **'انت مش متصل — بنعرض آخر قيم محفوظة'**
  String get offlineBanner;

  /// No description provided for @yourWallet.
  ///
  /// In ar, this message translates to:
  /// **'محفظتك'**
  String get yourWallet;

  /// No description provided for @basisDemo.
  ///
  /// In ar, this message translates to:
  /// **'بيانات تجريبية'**
  String get basisDemo;

  /// No description provided for @basisLocal.
  ///
  /// In ar, this message translates to:
  /// **'مبني على سعر محلي مغذّى'**
  String get basisLocal;

  /// No description provided for @basisGlobal.
  ///
  /// In ar, this message translates to:
  /// **'مبني على السعر العالمي المشتق، مش عرض صايغ'**
  String get basisGlobal;

  /// No description provided for @pcSemNoPrice.
  ///
  /// In ar, this message translates to:
  /// **'محفظتك، لا يوجد سعر صالح لقطعك الآن، افتح المحفظة'**
  String get pcSemNoPrice;

  /// No description provided for @pcSemValue.
  ///
  /// In ar, this message translates to:
  /// **'محفظتك، القيمة التقديرية {v}، افتح المحفظة. {basis}'**
  String pcSemValue(String v, String basis);

  /// No description provided for @pcHint.
  ///
  /// In ar, this message translates to:
  /// **'تنبيه: فيه {n} {n, plural, =1{بيع} other{مبيعات}} مش محسوبة في الدفتر، فأوزان الأكياس والإجماليات ممكن تكون مش دقيقة'**
  String pcHint(int n);

  /// No description provided for @pcSomeStale.
  ///
  /// In ar, this message translates to:
  /// **'بعض الأسعار متأخرة، القيمة قد تكون قديمة'**
  String get pcSomeStale;

  /// No description provided for @pcNoValidPrice.
  ///
  /// In ar, this message translates to:
  /// **'مفيش سعر صالح لقطعك دلوقتي، فمفيش إجمالي'**
  String get pcNoValidPrice;

  /// No description provided for @pcUnresolvedOne.
  ///
  /// In ar, this message translates to:
  /// **'فيه بيع مش محسوب في الدفتر، فأوزان الأكياس والإجماليات هنا ممكن تكون مش دقيقة. راجعه من المحفظة.'**
  String get pcUnresolvedOne;

  /// No description provided for @pcUnresolvedMany.
  ///
  /// In ar, this message translates to:
  /// **'فيه {n} مبيعات مش محسوبة في الدفتر، فأوزان الأكياس والإجماليات هنا ممكن تكون مش دقيقة. راجعها من المحفظة.'**
  String pcUnresolvedMany(int n);

  /// No description provided for @pcPiecesCount.
  ///
  /// In ar, this message translates to:
  /// **'عدد القطع: {n}'**
  String pcPiecesCount(int n);

  /// No description provided for @pcExcluded.
  ///
  /// In ar, this message translates to:
  /// **'مستثنى {n} قطعة بلا سعر صالح'**
  String pcExcluded(int n);

  /// No description provided for @themeDark.
  ///
  /// In ar, this message translates to:
  /// **'غامق'**
  String get themeDark;

  /// No description provided for @themeLight.
  ///
  /// In ar, this message translates to:
  /// **'فاتح'**
  String get themeLight;

  /// No description provided for @themeSystem.
  ///
  /// In ar, this message translates to:
  /// **'تابع النظام'**
  String get themeSystem;

  /// No description provided for @secAppearance.
  ///
  /// In ar, this message translates to:
  /// **'المظهر'**
  String get secAppearance;

  /// No description provided for @secNumerals.
  ///
  /// In ar, this message translates to:
  /// **'الأرقام'**
  String get secNumerals;

  /// No description provided for @numWestern.
  ///
  /// In ar, this message translates to:
  /// **'غربية 123'**
  String get numWestern;

  /// No description provided for @numArabic.
  ///
  /// In ar, this message translates to:
  /// **'عربية ١٢٣'**
  String get numArabic;

  /// No description provided for @secFavorites.
  ///
  /// In ar, this message translates to:
  /// **'المفضلة في الرئيسية'**
  String get secFavorites;

  /// No description provided for @secAccount.
  ///
  /// In ar, this message translates to:
  /// **'الحساب'**
  String get secAccount;

  /// No description provided for @secBackup.
  ///
  /// In ar, this message translates to:
  /// **'النسخ الاحتياطي'**
  String get secBackup;

  /// No description provided for @secNotifications.
  ///
  /// In ar, this message translates to:
  /// **'الإشعارات'**
  String get secNotifications;

  /// No description provided for @secLegal.
  ///
  /// In ar, this message translates to:
  /// **'القانونية'**
  String get secLegal;

  /// No description provided for @secAbout.
  ///
  /// In ar, this message translates to:
  /// **'عن التطبيق'**
  String get secAbout;

  /// No description provided for @aboutVersion.
  ///
  /// In ar, this message translates to:
  /// **'نسخة تطوير 0.1 — الأسعار الحالية بيانات تجريبية موسومة'**
  String get aboutVersion;

  /// No description provided for @secLockPrivacy.
  ///
  /// In ar, this message translates to:
  /// **'القفل والخصوصية'**
  String get secLockPrivacy;

  /// No description provided for @lockApp.
  ///
  /// In ar, this message translates to:
  /// **'قفل التطبيق'**
  String get lockApp;

  /// No description provided for @lockOn.
  ///
  /// In ar, this message translates to:
  /// **'مفعّل — حماية عرض محلية مش تشفير'**
  String get lockOn;

  /// No description provided for @lockOff.
  ///
  /// In ar, this message translates to:
  /// **'خامل — الرقم السري بيتحفظ مشتقًا مش نصًا صريحًا'**
  String get lockOff;

  /// No description provided for @lockTimeout.
  ///
  /// In ar, this message translates to:
  /// **'مهلة القفل'**
  String get lockTimeout;

  /// No description provided for @hideSensitive.
  ///
  /// In ar, this message translates to:
  /// **'إخفاء الأرقام الحساسة'**
  String get hideSensitive;

  /// No description provided for @hideSensitiveSub.
  ///
  /// In ar, this message translates to:
  /// **'يستبدل المبالغ بنقاط في المحفظة والزكاة لحد ما تطفيها'**
  String get hideSensitiveSub;

  /// No description provided for @weeklySummary.
  ///
  /// In ar, this message translates to:
  /// **'ملخص أسبوعي في المحفظة'**
  String get weeklySummary;

  /// No description provided for @weeklySummarySub.
  ///
  /// In ar, this message translates to:
  /// **'بطاقة جوه التطبيق بس، مفيش إشعارات. مطفية لحد ما تفعّلها'**
  String get weeklySummarySub;

  /// No description provided for @setPin.
  ///
  /// In ar, this message translates to:
  /// **'عيّن رقم سري'**
  String get setPin;

  /// No description provided for @pinNoRecovery.
  ///
  /// In ar, this message translates to:
  /// **'لو نسيت الرقم السري مفيش استعادة محلية — هتحتاج تعيد تسجيل الدخول وضبط القفل من الأول'**
  String get pinNoRecovery;

  /// No description provided for @pinLabel.
  ///
  /// In ar, this message translates to:
  /// **'الرقم السري (4 أرقام على الأقل)'**
  String get pinLabel;

  /// No description provided for @pinConfirm.
  ///
  /// In ar, this message translates to:
  /// **'أكد الرقم السري'**
  String get pinConfirm;

  /// No description provided for @pinTooShort.
  ///
  /// In ar, this message translates to:
  /// **'الرقم السري 4 أرقام على الأقل'**
  String get pinTooShort;

  /// No description provided for @pinMismatch.
  ///
  /// In ar, this message translates to:
  /// **'الرقمان مش متطابقين'**
  String get pinMismatch;

  /// No description provided for @enableLock.
  ///
  /// In ar, this message translates to:
  /// **'فعّل القفل'**
  String get enableLock;

  /// No description provided for @favKarats.
  ///
  /// In ar, this message translates to:
  /// **'العيارات والمعادن'**
  String get favKarats;

  /// No description provided for @favCurrencies.
  ///
  /// In ar, this message translates to:
  /// **'العملات'**
  String get favCurrencies;

  /// No description provided for @favNote.
  ///
  /// In ar, this message translates to:
  /// **'بتتحكم في اللي يظهر في بطاقة الرئيسية بس. الأسعار كلها بالجنيه المصري.'**
  String get favNote;

  /// No description provided for @tilt3d.
  ///
  /// In ar, this message translates to:
  /// **'ميل المجسّمات مع الجهاز'**
  String get tilt3d;

  /// No description provided for @tilt3dSub.
  ///
  /// In ar, this message translates to:
  /// **'المجسّمات الذهبية تميل وتلمع مع حركة الموبايل. أوقفها لتوفير البطارية.'**
  String get tilt3dSub;
}

class _AppStringsDelegate extends LocalizationsDelegate<AppStrings> {
  const _AppStringsDelegate();

  @override
  Future<AppStrings> load(Locale locale) {
    return SynchronousFuture<AppStrings>(lookupAppStrings(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['ar', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppStringsDelegate old) => false;
}

AppStrings lookupAppStrings(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return AppStringsAr();
    case 'en':
      return AppStringsEn();
  }

  throw FlutterError(
    'AppStrings.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
