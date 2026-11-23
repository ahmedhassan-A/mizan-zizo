import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// الصفحات القانونية (7.12): بنية جاهزة — الصياغة النهائية مسؤولية المالك قبل الإطلاق.
class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key, required this.kind});

  final LegalKind kind;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final isPrivacy = kind == LegalKind.privacy;
    return Scaffold(
      appBar: AppBar(title: Text(isPrivacy ? 'سياسة الخصوصية' : 'شروط الاستخدام')),
      body: ListView(
        padding: const EdgeInsets.all(MizanSpacing.x4),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(MizanSpacing.x4),
              child: Text(
                'الصياغة القانونية النهائية دي مسؤولية المالك وهتتكتب قبل الإطلاق. دي صفحة جاهزة البنية بس.',
                style: TextStyle(color: p.muted, fontSize: MizanType.s14, height: 1.7),
              ),
            ),
          ),
          const SizedBox(height: MizanSpacing.x3),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(MizanSpacing.x4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('تنويه ثابت', style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  Text(
                    'الأسعار استرشادية وقد تختلف عن أسعار المحلات.',
                    style: TextStyle(color: p.muted, fontSize: MizanType.s14, height: 1.7),
                  ),

                  const SizedBox(height: MizanSpacing.x3),
                  Text('مصادر البيانات', style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  Text(
                    'سعر الذهب والفضة العالمي من gold-api.com، وسعر الدولار والعملات من Frankfurter (أسعار مرجعية من بنوك مركزية). '
                    'أسعار الصاغة المحلية مش من مصدر مرخص، فكل أرقام الشراء والبيع تقديرية.',
                    key: const ValueKey('legal-sources'),
                    style: TextStyle(color: p.muted, fontSize: MizanType.s14, height: 1.7),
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
