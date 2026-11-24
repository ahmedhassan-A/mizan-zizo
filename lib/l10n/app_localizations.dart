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
