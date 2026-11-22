# بحث مصادر الأسعار — حي وتاريخي (22 نوفمبر 2026)

بحث جدوى فقط، بلا أي تهيئة حسابات. الأسعار والشروط كما رُصدت على صفحات المصادر
الرسمية يوم 22 نوفمبر 2026 وتُعاد مراجعتها عند التنفيذ الفعلي.

## الخلاصة الموصى بها (تحقق حي 22 نوفمبر 2026)

1. **سعر الذهب العالمي (XAUUSD حي): gold-api.com** — نقطة `/price/XAU` مجانية
   بلا مفتاح وبلا حد معدل، والاستخدام التجاري مسموح صراحة حسب وثائقهم. تحقق حي
   يوم 22 نوفمبر 2026: السعر بالدولار **للأوقية (تروي، 31.1035 جم)** لا للجرام،
   والطوابع الزمنية UTC، والتحديث كل ~30 ثانية (الرد الفعلي: 3539.0 دولار/أوقية
   بطابع 00:51 UTC). المصدر: https://gold-api.com/docs
   وhttps://gold-api.com/llms.txt («Commercial use: Always permitted»).
2. **الدولار/الجنيه: Frankfurter (api.frankfurter.dev)** — مجاني بلا مفتاح وبلا
   حصة، أسعار مرجعية من بنوك مركزية، تجاري مسموح، تاريخ يومي من 1994. **دعم EGP
   مؤكد حيًّا**: طلب `/v2/rate/usd/egp` يوم 22 نوفمبر 2026 أعاد 53.823.
   المصدر: https://frankfurter.dev/ («free for commercial use? Yes»).
3. **التاريخ لأداة «قارن بين تاريخين»: نجمعه بأنفسنا من اليوم الأول** — لقطة
   يومية ذاتية (XAUUSD من gold-api.com + USDEGP من Frankfurter) في قاعدتنا،
   موسومة «عالمي مشتق». لا نعتمد على طلبات تاريخ مدفوعة لكل مستخدم.
   **حدّ جوهري: السجل الذاتي يبدأ من يوم بدء التجميع فقط** — التواريخ الأقدم
   منه ستعرض «مفيش بيانات» بصدق حتى لو وُجدت مصادر أخرى؛ لا تعبئة رجعية.

## البدائل ولماذا ليست الأساس

- **GoldAPI.io**: يدعم EGP والعيارات مباشرة وتاريخًا يوميًّا، لكن المجاني 150
  طلبًا شهريًّا مشتركة — للتقييم لا للتشغيل. المدفوع 99$/شهر.
  https://www.goldapi.io/api-documentation
- **gold-api.com التاريخي (/history و/ohlc)**: يتطلب مفتاحًا؛ المجاني 10 طلبات
  في الساعة مشتركة بين النقطتين — لا يكفي أداة مكافأة جماهيرية. المدفوع
  10$/شهر غير محدود. https://gold-api.com/pricing
- **ExchangeRate-API (open.er-api.com)**: مجاني بلا مفتاح مع إسناد إلزامي
  («Rates By Exchange Rate API») وتحديث يومي — احتياطي مناسب لـ Frankfurter.
  https://www.exchangerate-api.com/docs/free
- **البنك المركزي المصري**: ينشر أسعار الصرف الرسمية يوميًّا على cbe.org.eg بلا
  واجهة برمجية موثقة مجانية — مرجع تحقق لا مغذٍّ آلي.
  https://www.cbe.org.eg/en/economic-research/statistics/exchange-rates

## أسعار السوق المحلي (الصاغة)

حتى 22 نوفمبر 2026 **لم يُعثر على** مصدر رسمي مرخص معلن لأسعار الصاغة المصرية
(بيع/شراء كسر بالمصنعية) — هذا غياب تحقق في بحثنا، لا إثبات عدم وجود. تبقى
أسعارنا «مشتقة عالمي × دولار» موسومة «تقديري» كما في قرار المنتج 20.1#7 حتى
يُتحقق من مصدر مرخص — وهذا قرار المالك.

## ماذا يعني هذا للتطبيق

- الاشتقاق الحالي (عالمي × دولار، ختم «عالمي») يبقى كما هو مع مغذيين مجانيين
  حقيقيين بدل الوهمي — بلا تكلفة شهرية.
- «قارن بين تاريخين» تشتغل بصدق على السجل المجمع ذاتيًّا (مع «مفيش بيانات»
  قبل تراكمه)، بلا إنفاق ولا سلسلة مخترعة.
- التحقق من الانتشار (spread) المحلي يحتاج عينات يدوية موثقة — مرشحاته في
  docs/SPREAD-RESEARCH.md بانتظار اختيار المالك.

## حالة التنفيذ (22 نوفمبر 2026)

- `lib/src/pricing/live_provider.dart`: المعادن من gold-api.com (XAU وXAG بالدولار للأوقية) والدولار وسلة العملات من Frankfurter (مرجعي يومي، التقاطع عبر الدولار). الناتج موسوم `global`، أي مشتق عالمي × دولار، لا سوق محلي.
- لا استعلام أسرع من 30 ثانية (طلب المصدر)، والرد الفاشل أو التالف يُرفض بالتحقق (رمز وعملة وقيم موجبة وطابع زمني) بدل أن يُعرض.
- gold-api.com يرد 429 على وكيل المستخدم الافتراضي لـ Dart، فالتطبيق يعرّف نفسه باسم `Mizan/1.0`.
- عند الفشل: آخر لقطة حية محفوظة على الجهاز بوقتها الأصلي (تظهر قديمة بحسب 9.9)، وإن لم توجد فالخطأ يصل للواجهة. لا أرقام تجريبية في التطبيق الفعلي.
- مجرَّب: اختبارات وحدة بمزود وهمي، وتشغيل حي واحد من بيئة التطوير أعاد XAU 3539 وXAG 41.08 وUSDEGP 53.856. لم يُجرَّب على جهاز.
- لم يتغير: أسعار الصاغة المحلية (بلا مصدر مرخص).
- التاريخ لأداة المقارنة (23 نوفمبر 2026): `lib/src/data/local_price_history.dart` يجمع على الجهاز نفسه، في ملف `mizan_prices.db` مستقل عن المحفظة (لا مزامنة ولا نسخ احتياطي له). يُسجَّل فقط لقطة حية «عالمي» طازجة بطابع غير مستقبلي (ضمن 5 دقائق) لأصول بسعر جرام؛ لا تجريبي ولا قديم ولا تعبئة رجعية. اليوم = اليوم التقويمي المحلي للجهاز وقت التقاط المصدر (فيطابق ما يختاره المستخدم في المنتقي، والتوقيت الصيفي المصري يحسبه نظام الجهاز)؛ يُخزَّن مع كل صف لحظة المصدر UTC والإزاحة المستخدمة والعملة (EGP) والوحدة (جرام) صراحةً، وصف بغيرها يُرفض عند القراءة. تبقى آخر لقطة طازجة في اليوم. السجل يبدأ من أول تشغيل على الجهاز، وما قبله «مفيش بيانات». ليس سجلًّا مشتركًا بين الأجهزة، ومن يسافر بين مناطق زمنية يسجّل يومه المحلي وقتها. يظهر تنبيه صريح بأنه محلي غير منسوخ ولا متزامن في شاشة المقارنة. مجرَّب بالوحدات فقط (بإزاحتي +2 و+3 حول منتصف الليل)، لم يُجرَّب على جهاز ولا عبر أيام فعلية.

## Live source terms and semantics (checked Nov 22, 2026)

- gold-api.com terms (https://gold-api.com/terms, section 9) say commercial use of the API is permitted, including mobile apps. Section 4 bans abusive request rates. llms.txt asks for a 30 second cache; the app enforces that.
- Units: XAU and XAG are USD per troy ounce. Response `updatedAt` is the metal timestamp. Metals older than 6 hours are rejected, not shown as live.
- Frankfurter rates are daily reference rates, not live. Each quote carries its own `date`; the bundle records the oldest as `fxAsOf`. Quotes older than 5 days are rejected (weekends and holidays are covered). The price stamp's "captured" time is the metal time only; `fxAsOf` is kept separately. The badge on prices, asset, home, wallet and zakat screens shows the FX reference date separately. The zakat share card, PDF and compare tool do not show it yet (open gap).
- Weekends and closed markets: metal prices stop moving, `updatedAt` ages, and the app reports stale then unavailable past 6 hours. No synthetic price.
- Throttling: HTTP 429 or 503 stops requests to that host for max(Retry-After, 120s). The app does not rotate headers to get around it.
- User-Agent: a manual check showed the server answered 429 to Dart's default User-Agent and 200 to curl and to a descriptive Mizan User-Agent. The source documents no such requirement, so the cause is observed, not documented. The app sends an honest descriptive User-Agent; it does not impersonate other clients.
- Still untested: behavior on a real device and over a long period.
