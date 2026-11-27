// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppStringsEn extends AppStrings {
  AppStringsEn([String locale = 'en']) : super(locale);

  @override
  String get tabHome => 'Home';

  @override
  String get tabPrices => 'Prices';

  @override
  String get tabWallet => 'Wallet';

  @override
  String get tabAlerts => 'Alerts';

  @override
  String get tabMore => 'More';

  @override
  String get drawerBrand => 'Mizan';

  @override
  String get drawerNav => 'Navigate';

  @override
  String get drawerTools => 'Tools';

  @override
  String get drawerApp => 'App';

  @override
  String get convTitle => 'Currency converter';

  @override
  String get zakatCalc => 'Zakat calculator';

  @override
  String get jewelryCalc => 'Jewelry calculator';

  @override
  String get compareDates => 'Compare two dates';

  @override
  String get settings => 'Settings';

  @override
  String get ownerPanel => 'Owner panel';

  @override
  String get privacyPolicy => 'Privacy policy';

  @override
  String get terms => 'Terms of use';

  @override
  String get openMenu => 'Open menu';

  @override
  String get convAmount => 'Amount';

  @override
  String get convFrom => 'From';

  @override
  String get convTo => 'To';

  @override
  String get convSwap => 'Swap currencies';

  @override
  String get convResult => 'Result';

  @override
  String get convEnterNumber => 'Enter a valid number';

  @override
  String get convUnavailable => 'This currency rate is not available right now';

  @override
  String get convStale =>
      'The exchange rate is outdated, so the result is approximate and may have changed.';

  @override
  String get convNote =>
      'Converted at the reference rate shown in the Prices tab, not a buy or sell rate from an exchange house or bank. The actual rate at execution will differ.';

  @override
  String get currencyEgp => 'Egyptian pound';

  @override
  String get langSection => 'Language';

  @override
  String get langArabic => 'العربية';

  @override
  String get langEnglish => 'English';

  @override
  String get langSystem => 'Follow system';

  @override
  String get retry => 'Try again';

  @override
  String get priceLoadError => 'Could not load prices';

  @override
  String get homeGreeting => 'Good morning, this is the gold price now';

  @override
  String get heroLabel => 'Gold 21k: scrap sell price';

  @override
  String tradeLines(String buy, String sell) {
    return '$buy if you buy · $sell if you sell scrap';
  }

  @override
  String ifYouBuy(String v) {
    return '$v if you buy';
  }

  @override
  String ifYouSellScrap(String v) {
    return '$v if you sell scrap';
  }

  @override
  String get qaAddGold => 'Add gold';

  @override
  String get qaAlert => 'Alert';

  @override
  String get qaZakat => 'Zakat';

  @override
  String get qaCompare => 'Compare';

  @override
  String newAlerts(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: 'You have $n new alerts',
      one: 'You have 1 new alert',
    );
    return '$_temp0';
  }

  @override
  String get stampGlobal => 'Global market';

  @override
  String get stampLocal => 'Local market';

  @override
  String get stampDemo => 'Demo data';

  @override
  String get staleOutdated => 'Outdated';

  @override
  String get staleLate => 'Delayed';

  @override
  String fxDaily(String date) {
    return '· Reference daily FX rate dated $date';
  }

  @override
  String get estimatedTag => 'Estimated';

  @override
  String get loadingLabel => 'Loading';

  @override
  String get priceSource => 'Price source';

  @override
  String get whatGlobal =>
      'The price is derived from the global gold and silver price in US dollars per ounce, multiplied by the reference USD/EGP rate. It is not any specific shop\'s price and local jewellers\' prices may differ, so all buy and sell figures are estimates.';

  @override
  String get whatLocal =>
      'An estimated local market price, not taken from an officially licensed source.';

  @override
  String get whatDemo =>
      'Demo data for trying the app only. These are not real prices and are not suitable for a buy or sell decision.';

  @override
  String lastUpdate(String age) {
    return 'Last updated: $age.';
  }

  @override
  String get staleOutdatedLine =>
      'The price is old and not updated, so figures built on it are hidden or disabled until it updates.';

  @override
  String get staleLateLine =>
      'The price is behind its last update, be careful.';

  @override
  String get fxDailyLine =>
      'The exchange rate is a daily reference, not real time.';

  @override
  String get pricesSegGold => 'Gold';

  @override
  String get pricesSegSilver => 'Silver';

  @override
  String get pricesSegCurrencies => 'Currencies';

  @override
  String get searchByName => 'Search by name...';

  @override
  String get shareAsImage => 'Share the price as an image';

  @override
  String get errorShort => 'Error';

  @override
  String get assetNotFound => 'This asset does not exist';

  @override
  String globalUsdLine(String v) {
    return '\\\$$v globally';
  }

  @override
  String equivGram(String v) {
    return 'Equivalent price per gram: $v';
  }

  @override
  String get makeAlert => 'Create alert';

  @override
  String get alertsMetalsOnly =>
      'Alerts are available for gold and silver only.';

  @override
  String get offlineBanner => 'You are offline. Showing the last saved values.';

  @override
  String get yourWallet => 'Your wallet';

  @override
  String get basisDemo => 'Demo data';

  @override
  String get basisLocal => 'Based on a fed local price';

  @override
  String get basisGlobal =>
      'Based on the derived global price, not a jeweller\'s offer';

  @override
  String get pcSemNoPrice =>
      'Your wallet. No valid price for your pieces right now. Open the wallet.';

  @override
  String pcSemValue(String v, String basis) {
    return 'Your wallet. Estimated value $v. Open the wallet. $basis';
  }

  @override
  String pcHint(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: 'sales are',
      one: 'sale is',
    );
    return 'Note: $n $_temp0 not counted in the ledger, so bag weights and totals may be inaccurate';
  }

  @override
  String get pcSomeStale =>
      'Some prices are late, the value may be out of date';

  @override
  String get pcNoValidPrice =>
      'No valid price for your pieces right now, so there is no total';

  @override
  String get pcUnresolvedOne =>
      'One sale is not counted in the ledger, so bag weights and totals here may be inaccurate. Review it in the wallet.';

  @override
  String pcUnresolvedMany(int n) {
    return '$n sales are not counted in the ledger, so bag weights and totals here may be inaccurate. Review them in the wallet.';
  }

  @override
  String pcPiecesCount(int n) {
    return 'Pieces: $n';
  }

  @override
  String pcExcluded(int n) {
    return '$n pieces excluded for lack of a valid price';
  }

  @override
  String get themeDark => 'Dark';

  @override
  String get themeLight => 'Light';

  @override
  String get themeSystem => 'Follow system';

  @override
  String get secAppearance => 'Appearance';

  @override
  String get secNumerals => 'Numerals';

  @override
  String get numWestern => 'Western 123';

  @override
  String get numArabic => 'Arabic ١٢٣';

  @override
  String get secFavorites => 'Favourites on Home';

  @override
  String get secAccount => 'Account';

  @override
  String get secBackup => 'Backup';

  @override
  String get secNotifications => 'Notifications';

  @override
  String get secLegal => 'Legal';

  @override
  String get secAbout => 'About';

  @override
  String get aboutVersion =>
      'Development build 0.1. Current prices are labelled demo data.';

  @override
  String get secLockPrivacy => 'Lock and privacy';

  @override
  String get lockApp => 'App lock';

  @override
  String get lockOn => 'On. Local display protection, not encryption';

  @override
  String get lockOff =>
      'Off. The PIN is stored as a derived value, not as plain text';

  @override
  String get lockTimeout => 'Lock timeout';

  @override
  String get hideSensitive => 'Hide sensitive numbers';

  @override
  String get hideSensitiveSub =>
      'Replaces amounts with dots in the wallet and zakat until you turn it off';

  @override
  String get weeklySummary => 'Weekly summary in the wallet';

  @override
  String get weeklySummarySub =>
      'An in-app card only, no notifications. Off until you turn it on';

  @override
  String get setPin => 'Set a PIN';

  @override
  String get pinNoRecovery =>
      'If you forget the PIN there is no local recovery. You will need to sign in again and set up the lock from the start';

  @override
  String get pinLabel => 'PIN (at least 4 digits)';

  @override
  String get pinConfirm => 'Confirm the PIN';

  @override
  String get pinTooShort => 'The PIN must be at least 4 digits';

  @override
  String get pinMismatch => 'The two PINs do not match';

  @override
  String get enableLock => 'Turn on lock';

  @override
  String get favKarats => 'Karats and metals';

  @override
  String get favCurrencies => 'Currencies';

  @override
  String get favNote =>
      'This only controls what shows in the Home card. All prices are in Egyptian pounds.';

  @override
  String get tilt3d => 'Tilt 3D with device';

  @override
  String get tilt3dSub =>
      'Gold objects tilt and shine as you move the phone. Turn off to save battery.';
}
