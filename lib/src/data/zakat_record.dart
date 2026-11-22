import 'dart:convert';

/// سجل زكاة محفوظ (19.8 / 22.x): لقطة ثابتة لما حُسب وقت الحفظ. لا يُعاد حسابه
/// من الأسعار الحالية، ولا يتغير إلا بالحذف. المحتوى هو نص التقرير نفسه كما عُرض.
class ZakatRecord {
  const ZakatRecord({
    required this.id,
    required this.savedAt,
    required this.dueText,
    required this.reached,
    required this.reportJson,
  });

  final String id;
  final DateTime savedAt;

  /// نص الزكاة المستحقة كما ظهر للمستخدم (للقائمة فقط، المصدر هو [reportJson]).
  final String dueText;
  final bool reached;

  /// JSON لـ ZakatReportData كما حُفظ.
  final String reportJson;

  Map<String, Object?> get report => jsonDecode(reportJson) as Map<String, Object?>;
}
