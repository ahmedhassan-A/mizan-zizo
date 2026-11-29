import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/auth_gateway.dart';
import 'package:mizan/src/data/google_id_token.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _Mem extends GotrueAsyncStorage {
  final m = <String, String>{};
  @override
  Future<String?> getItem({required String key}) async => m[key];
  @override
  Future<void> setItem({required String key, required String value}) async =>
      m[key] = value;
  @override
  Future<void> removeItem({required String key}) async => m.remove(key);
}

void main() {
  late HttpServer server;
  final hits = <String>[];
  final bodies = <Map<String, dynamic>>[];

  setUp(() async {
    HttpOverrides.global = null;
    hits.clear();
    bodies.clear();
    server = await HttpServer.bind('127.0.0.1', 0);
    server.listen((req) async {
      hits.add('${req.method} ${req.uri.path}?${req.uri.query}');
      bodies.add(
        jsonDecode(await utf8.decodeStream(req)) as Map<String, dynamic>,
      );
      req.response.headers.contentType = ContentType.json;
      req.response.write(
        jsonEncode({
          'access_token': 'a.b.c',
          'token_type': 'bearer',
          'expires_in': 3600,
          'refresh_token': 'r',
          'user': {
            'id': 'u1',
            'aud': 'authenticated',
            'email': 'g@example.com',
            'app_metadata': {},
            'user_metadata': {},
            'created_at': '2026-01-01T00:00:00Z',
          },
        }),
      );
      await req.response.close();
    });
  });
  tearDown(() => server.close(force: true));

  SupabaseAuthGateway gw(GoogleIdTokenSource? src) => SupabaseAuthGateway(
    SupabaseClient(
      'http://127.0.0.1:${server.port}',
      'anon-local',
      authOptions: AuthClientOptions(
        autoRefreshToken: false,
        pkceAsyncStorage: _Mem(),
      ),
    ),
    googleIdToken: src,
  );

  test(
    'device idToken is exchanged via signInWithIdToken for google',
    () async {
      final g = gw(() async => 'device-id-token');
      await g.signInWithGoogle();
      expect(hits.single, contains('/auth/v1/token'));
      expect(hits.single, contains('grant_type=id_token'));
      expect(bodies.single['provider'], 'google');
      expect(bodies.single['id_token'], 'device-id-token');
      expect(g.current?.email, 'g@example.com');
    },
  );

  test(
    'user cancelling the chooser sends nothing and signs nobody in',
    () async {
      final g = gw(() async => null);
      await g.signInWithGoogle();
      expect(hits, isEmpty);
      expect(g.current, isNull);
    },
  );
}
