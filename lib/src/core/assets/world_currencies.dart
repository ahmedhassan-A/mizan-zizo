import '../ui_lang.dart';

/// عملات العالم للمحوّل (والبحث والعلم): بيانات فقط، لا تدخل كتالوج الأصول الخمسة عشر.
/// كل سطر: الرمز|رمز الدولة|الاسم بالإنجليزية|الاسم بالعربية. مصدر الأسعار: Frankfurter (مرجعي يومي).
/// الأسطر بلا علامات اقتباس عمدًا، فلا تدخل في عدّاد حرفيات l10n؛ هذا بيانات اسم لا نصوص واجهة.
class WorldCurrency {
  const WorldCurrency(this.code, this.country, this.nameEn, this.nameAr);
  final String code;
  final String country;
  final String nameEn;
  final String nameAr;

  String get label => UiLang.english ? nameEn : nameAr;

  /// علم الدولة من رمزها (مؤشرات إقليمية)؛ فارغ لو الرمز غير صالح.
  String get flag {
    if (country.length != 2) return '';
    return String.fromCharCodes(
      country.toUpperCase().codeUnits.map((c) => 0x1F1E6 + c - 0x41),
    );
  }
}

const _raw = '''
EGP|EG|Egyptian pound|جنيه مصري
AED|AE|UAE dirham|درهم إماراتي
AFN|AF|Afghan afghani|أفغاني أفغانستاني
ALL|AL|Albanian lek|ليك ألباني
AMD|AM|Armenian dram|درام أرميني
ANG|CW|Netherlands Antillean guilder|غيلدر الأنتيل الهولندية
AOA|AO|Angolan kwanza|كوانزا أنغولي
ARS|AR|Argentine peso|بيزو أرجنتيني
AUD|AU|Australian dollar|دولار أسترالي
AWG|AW|Aruban florin|فلورن أروبي
AZN|AZ|Azerbaijani manat|مانات أذربيجاني
BAM|BA|Bosnia-Herzegovina convertible mark|مارك بوسني قابل للتحويل
BBD|BB|Barbadian dollar|دولار بربادوسي
BDT|BD|Bangladeshi taka|تاكا بنغلاديشي
BHD|BH|Bahraini dinar|دينار بحريني
BIF|BI|Burundian franc|فرنك بوروندي
BMD|BM|Bermudian dollar|دولار برمودي
BND|BN|Brunei dollar|دولار بروناي
BOB|BO|Bolivian boliviano|بوليفيانو بوليفي
BRL|BR|Brazilian real|ريال برازيلي
BSD|BS|Bahamian dollar|دولار باهامي
BTN|BT|Bhutanese ngultrum|نغولترم بوتاني
BWP|BW|Botswana pula|بولا بوتسواني
BYN|BY|Belarusian ruble|روبل بيلاروسي
BZD|BZ|Belize dollar|دولار بليزي
CAD|CA|Canadian dollar|دولار كندي
CDF|CD|Congolese franc|فرنك كونغولي
CHF|CH|Swiss franc|فرنك سويسري
CLP|CL|Chilean peso|بيزو تشيلي
CNY|CN|Chinese yuan|يوان صيني
COP|CO|Colombian peso|بيزو كولومبي
CRC|CR|Costa Rican colón|كولون كوستاريكي
CUP|CU|Cuban peso|بيزو كوبي
CVE|CV|Cape Verdean escudo|إسكودو الرأس الأخضر
CZK|CZ|Czech koruna|كورونا تشيكية
DJF|DJ|Djiboutian franc|فرنك جيبوتي
DKK|DK|Danish krone|كرونة دنماركية
DOP|DO|Dominican peso|بيزو دومينيكاني
DZD|DZ|Algerian dinar|دينار جزائري
ERN|ER|Eritrean nakfa|ناكفا إريترية
ETB|ET|Ethiopian birr|بير إثيوبي
EUR|EU|Euro|يورو
FJD|FJ|Fijian dollar|دولار فيجي
FKP|FK|Falkland Islands pound|جنيه جزر فوكلاند
GBP|GB|British pound|جنيه إسترليني
GEL|GE|Georgian lari|لاري جورجي
GHS|GH|Ghanaian cedi|سيدي غاني
GIP|GI|Gibraltar pound|جنيه جبل طارق
GMD|GM|Gambian dalasi|دالاسي غامبي
GNF|GN|Guinean franc|فرنك غيني
GTQ|GT|Guatemalan quetzal|كيتزال غواتيمالي
GYD|GY|Guyanese dollar|دولار غياني
HKD|HK|Hong Kong dollar|دولار هونغ كونغ
HNL|HN|Honduran lempira|لمبيرة هندوراسية
HTG|HT|Haitian gourde|غورد هايتي
HUF|HU|Hungarian forint|فورنت مجري
IDR|ID|Indonesian rupiah|روبية إندونيسية
ILS|IL|Israeli shekel|شيكل إسرائيلي
INR|IN|Indian rupee|روبية هندية
IQD|IQ|Iraqi dinar|دينار عراقي
IRR|IR|Iranian rial|ريال إيراني
ISK|IS|Icelandic króna|كرونة آيسلندية
JMD|JM|Jamaican dollar|دولار جامايكي
JOD|JO|Jordanian dinar|دينار أردني
JPY|JP|Japanese yen|ين ياباني
KES|KE|Kenyan shilling|شلن كيني
KGS|KG|Kyrgyzstani som|سوم قيرغيزستاني
KHR|KH|Cambodian riel|ريال كمبودي
KMF|KM|Comorian franc|فرنك جزر القمر
KPW|KP|North Korean won|وون كوري شمالي
KRW|KR|South Korean won|وون كوري جنوبي
KWD|KW|Kuwaiti dinar|دينار كويتي
KYD|KY|Cayman Islands dollar|دولار جزر كايمان
KZT|KZ|Kazakhstani tenge|تنغي كازاخستاني
LAK|LA|Lao kip|كيب لاوسي
LBP|LB|Lebanese pound|ليرة لبنانية
LKR|LK|Sri Lankan rupee|روبية سريلانكية
LRD|LR|Liberian dollar|دولار ليبيري
LSL|LS|Lesotho loti|لوتي ليسوتو
LYD|LY|Libyan dinar|دينار ليبي
MAD|MA|Moroccan dirham|درهم مغربي
MDL|MD|Moldovan leu|ليو مولدوفي
MGA|MG|Malagasy ariary|أرياري مدغشقري
MKD|MK|Macedonian denar|دينار مقدوني
MMK|MM|Myanmar kyat|كيات ميانماري
MNT|MN|Mongolian tögrög|توغروغ منغولي
MOP|MO|Macanese pataca|باتاكا ماكاوية
MRU|MR|Mauritanian ouguiya|أوقية موريتانية
MUR|MU|Mauritian rupee|روبية موريشيوسية
MVR|MV|Maldivian rufiyaa|روفية مالديفية
MWK|MW|Malawian kwacha|كواشا مالاوي
MXN|MX|Mexican peso|بيزو مكسيكي
MYR|MY|Malaysian ringgit|رينغيت ماليزي
MZN|MZ|Mozambican metical|متيكال موزمبيقي
NAD|NA|Namibian dollar|دولار ناميبي
NGN|NG|Nigerian naira|نايرا نيجيرية
NIO|NI|Nicaraguan córdoba|قرطبة نيكاراغوا
NOK|NO|Norwegian krone|كرونة نرويجية
NPR|NP|Nepalese rupee|روبية نيبالية
NZD|NZ|New Zealand dollar|دولار نيوزيلندي
OMR|OM|Omani rial|ريال عماني
PAB|PA|Panamanian balboa|بالبوا بنمي
PEN|PE|Peruvian sol|سول بيروفي
PGK|PG|Papua New Guinean kina|كينا بابوا غينيا الجديدة
PHP|PH|Philippine peso|بيزو فلبيني
PKR|PK|Pakistani rupee|روبية باكستانية
PLN|PL|Polish złoty|زلوتي بولندي
PYG|PY|Paraguayan guaraní|غواراني باراغواي
QAR|QA|Qatari riyal|ريال قطري
RON|RO|Romanian leu|ليو روماني
RSD|RS|Serbian dinar|دينار صربي
RUB|RU|Russian ruble|روبل روسي
RWF|RW|Rwandan franc|فرنك رواندي
SAR|SA|Saudi riyal|ريال سعودي
SBD|SB|Solomon Islands dollar|دولار جزر سليمان
SCR|SC|Seychellois rupee|روبية سيشلية
SDG|SD|Sudanese pound|جنيه سوداني
SEK|SE|Swedish krona|كرونة سويدية
SGD|SG|Singapore dollar|دولار سنغافوري
SHP|SH|Saint Helena pound|جنيه سانت هيلانة
SLE|SL|Sierra Leonean leone|ليون سيراليوني
SOS|SO|Somali shilling|شلن صومالي
SRD|SR|Surinamese dollar|دولار سورينامي
SSP|SS|South Sudanese pound|جنيه جنوب سوداني
STN|ST|São Tomé and Príncipe dobra|دوبرا ساو تومي وبرينسيبي
SVC|SV|Salvadoran colón|كولون سلفادوري
SYP|SY|Syrian pound|ليرة سورية
SZL|SZ|Eswatini lilangeni|ليلانجيني إسواتيني
THB|TH|Thai baht|باخت تايلندي
TJS|TJ|Tajikistani somoni|سوموني طاجيكي
TMT|TM|Turkmenistani manat|مانات تركمانستاني
TND|TN|Tunisian dinar|دينار تونسي
TOP|TO|Tongan paʻanga|بانغا تونغي
TRY|TR|Turkish lira|ليرة تركية
TTD|TT|Trinidad and Tobago dollar|دولار ترينيداد وتوباغو
TWD|TW|New Taiwan dollar|دولار تايواني جديد
TZS|TZ|Tanzanian shilling|شلن تنزاني
UAH|UA|Ukrainian hryvnia|هريفنيا أوكرانية
UGX|UG|Ugandan shilling|شلن أوغندي
USD|US|US dollar|دولار أمريكي
UYU|UY|Uruguayan peso|بيزو أوروغواي
UZS|UZ|Uzbekistani som|سوم أوزبكي
VES|VE|Venezuelan bolívar|بوليفار فنزويلي
VND|VN|Vietnamese dong|دونغ فيتنامي
VUV|VU|Vanuatu vatu|فاتو فانواتو
WST|WS|Samoan tala|تالا ساموي
XAF|CM|Central African CFA franc|فرنك وسط أفريقيا
XCD|AG|East Caribbean dollar|دولار شرق الكاريبي
XOF|SN|West African CFA franc|فرنك غرب أفريقيا
XPF|PF|CFP franc|فرنك المحيط الهادئ
YER|YE|Yemeni rial|ريال يمني
ZAR|ZA|South African rand|راند جنوب أفريقي
ZMW|ZM|Zambian kwacha|كواشا زامبي
ZWG|ZW|Zimbabwe Gold|ذهب زيمبابوي
''';

final List<WorldCurrency> kWorldCurrencies = [
  for (final l in _raw.split('\n'))
    if (l.trim().isNotEmpty) _parse(l.trim()),
];

WorldCurrency _parse(String l) {
  final p = l.split('|');
  return WorldCurrency(p[0], p[1], p[2], p[3]);
}

final Map<String, WorldCurrency> kWorldCurrencyByCode = {
  for (final c in kWorldCurrencies) c.code: c,
};

/// توحيد نص البحث: حروف صغيرة، وبلا تشكيل، والألف والياء والتاء المربوطة موحّدة.
String normalizeCurrencySearch(String s) {
  final b = StringBuffer();
  for (final r in s.trim().toLowerCase().runes) {
    if (r >= 0x064B && r <= 0x065F) continue; // تشكيل
    if (r == 0x0640) continue; // تطويل
    switch (r) {
      case 0x0623:
      case 0x0625:
      case 0x0622:
        b.writeCharCode(0x0627);
      case 0x0649:
        b.writeCharCode(0x064A);
      case 0x0629:
        b.writeCharCode(0x0647);
      default:
        b.writeCharCode(r);
    }
  }
  return b.toString();
}

/// بحث بالرمز أو الاسم العربي أو الإنجليزي. الاستعلام الفارغ يرجع القائمة كاملة بترتيبها.
List<WorldCurrency> searchWorldCurrencies(
  String query, [
  List<WorldCurrency>? from,
]) {
  final all = from ?? kWorldCurrencies;
  final q = normalizeCurrencySearch(query);
  if (q.isEmpty) return all;
  return [
    for (final c in all)
      if (c.code.toLowerCase().contains(q) ||
          normalizeCurrencySearch(c.nameEn).contains(q) ||
          normalizeCurrencySearch(c.nameAr).contains(q))
        c,
  ];
}
