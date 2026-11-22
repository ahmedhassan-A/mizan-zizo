/// إعداد سوبا بيز يجي من dart-define وقت البناء، ومفيش مفاتيح في الكود.
/// المفتاح هنا هو المفتاح العام (publishable) فقط؛ الأمان مصدره سياسات RLS في القاعدة.
const kSupabaseUrl = String.fromEnvironment('SUPABASE_URL');
const kSupabasePublishableKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

bool get supabaseConfigured => kSupabaseUrl.isNotEmpty && kSupabasePublishableKey.isNotEmpty;
