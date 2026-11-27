import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../pricing/pricing_remote_config.dart';

/// قراءة فقط: select لصف key='pricing' من app_config. لا insert ولا update ولا rpc.
/// لو الجدول غير موجود أو الشبكة فاشلة نرمي، ومن يستدعي يرجع للمخزن أو الافتراضي.
class SupabasePricingConfigSource implements PricingConfigSource {
  SupabasePricingConfigSource(this._client);

  final SupabaseClient _client;

  @override
  Future<Map<String, dynamic>?> fetch() async {
    final row = await _client.from('app_config').select('value').eq('key', 'pricing').maybeSingle().timeout(const Duration(seconds: 8));
    final v = row?['value'];
    return v is Map<String, dynamic> ? v : null;
  }
}
