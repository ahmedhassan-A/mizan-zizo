import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// محاكاة قناة flutter_secure_storage للاختبارات. يعيد الخريطة لفحص ما خُزّن.
Map<String, String> mockSecureStorage() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = <String, String>{};
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
        (call) async {
          final args = call.arguments as Map<dynamic, dynamic>? ?? {};
          final key = args['key'] as String? ?? '';
          switch (call.method) {
            case 'read':
              return store[key];
            case 'write':
              store[key] = args['value'] as String? ?? '';
              return null;
            case 'delete':
              store.remove(key);
              return null;
            case 'deleteAll':
              store.clear();
              return null;
            case 'readAll':
              return Map<String, String>.from(store);
          }
          return null;
        },
      );
  return store;
}
