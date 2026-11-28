import 'package:material_ui/material_ui.dart';
import '../../core/contact.dart';
import '../../core/ui_lang.dart';

import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../widgets/mizan_widgets.dart';

/// الصفحات القانونية (7.12): بنية ومصادر وتنويه فقط؛ النص الكامل يُصاغ كمسودة ويُعتمد من المالك قبل أي إطلاق.
class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key, required this.kind});

  final LegalKind kind;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final isPrivacy = kind == LegalKind.privacy;
    return Scaffold(
      appBar: AppBar(title: Text(isPrivacy ? tr('سياسة الخصوصية', 'Privacy policy') : tr('شروط الاستخدام', 'Terms of use'))),
      body: ListView(
        padding: const EdgeInsets.all(MizanSpacing.x4),
        children: [
          if (UiLang.english) ...[
            MizanCard( margin: const EdgeInsets.all(4),
              child: Padding(
                padding: const EdgeInsets.all(MizanSpacing.x4),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('English translation pending qualified legal review. The Arabic original below is the reference text.',
                      key: const Key('legal-translation-caveat'), style: TextStyle(color: p.warn, fontSize: MizanType.s14, height: 1.6)),
                  const SizedBox(height: MizanSpacing.x2),
                  Directionality(
                    textDirection: TextDirection.rtl,
                    child: Text('$_arDraft\n$_arNotice\n$_arLocalPrices',  // l10n-ok: canonical Arabic legal original; English caveat widget (legal-translation-caveat) shown directly above
                        style: TextStyle(color: p.muted, fontSize: MizanType.s14, height: 1.7)),
                  ),
                ]),
              ),
            ),
            const SizedBox(height: MizanSpacing.x3),
          ],
          MizanCard( margin: const EdgeInsets.all(4),
            child: Padding(
              padding: const EdgeInsets.all(MizanSpacing.x4),
              child: Text(
                tr(_arDraft, 'The full legal text is not approved yet. This page is a preliminary draft.'),
                style: TextStyle(color: p.muted, fontSize: MizanType.s14, height: 1.7),
              ),
            ),
          ),
          const SizedBox(height: MizanSpacing.x3),
          MizanCard( margin: const EdgeInsets.all(4),
            child: Padding(
              padding: const EdgeInsets.all(MizanSpacing.x4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tr('تنويه ثابت', 'Standing notice'), style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  Text(
                    tr(_arNotice, 'Prices are indicative and may differ from shop prices.'),
                    style: TextStyle(color: p.muted, fontSize: MizanType.s14, height: 1.7),
                  ),

                  const SizedBox(height: MizanSpacing.x3),
                  Text(tr('مصادر البيانات', 'Data sources'), style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  Text(
                    tr('سعر الذهب والفضة العالمي من gold-api.com، وسعر الدولار والعملات من Frankfurter (أسعار مرجعية من بنوك مركزية). $_arLocalPrices',
                    'Global gold and silver prices come from gold-api.com, and the dollar and currency rates from Frankfurter (reference rates from central banks). Local jeweller prices are not from a licensed source, so all buy and sell numbers are estimates.'),
                    key: const ValueKey('legal-sources'),
                    style: TextStyle(color: p.muted, fontSize: MizanType.s14, height: 1.7),
                  ),
                  const SizedBox(height: MizanSpacing.x3),
                  Text(tr('تواصل معنا', 'Contact us'), style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: InkWell(
                        key: const ValueKey('legal-contact-email'),
                        onTap: () => openSupportEmail(context),
                        child: Text(kSupportEmail,
                            textDirection: TextDirection.ltr,
                            style: TextStyle(color: p.gold, fontSize: MizanType.s14, height: 1.7, decoration: TextDecoration.underline)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum LegalKind { privacy, terms }

// مصدر واحد لكل جملة عربية (مراجعة 151): بطاقة المرجع الإنجليزية وصفحة العربية تقرآن من هنا فلا ينجرف النص.
const String _arDraft = 'النص القانوني الكامل لسه ماتعتمدش. الصفحة دي مسودة مبدئية.'; // l10n-ok: canonical Arabic legal original, single source
const String _arNotice = 'الأسعار استرشادية وقد تختلف عن أسعار المحلات.'; // l10n-ok: canonical Arabic legal original, single source
const String _arLocalPrices = 'أسعار الصاغة المحلية مش من مصدر مرخص، فكل أرقام الشراء والبيع تقديرية.'; // l10n-ok: canonical Arabic legal original, single source
