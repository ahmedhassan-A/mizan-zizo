package app.mizan.mizan

import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // لا صورة مصغّرة لأرصدة المحفظة/شاشة القفل في قائمة التطبيقات الأخيرة (Android 13+). لا يمنع لقطة الشاشة اليدوية.
        if (Build.VERSION.SDK_INT >= 33) {
            setRecentsScreenshotEnabled(false)
        }
    }
}
