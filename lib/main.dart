import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'src/app.dart';
import 'src/data/auth_gateway.dart';
import 'src/data/auth_state.dart';
import 'src/data/pricing_service.dart';
import 'src/data/supabase_config.dart';
import 'src/data/supabase_remote_store.dart';
import 'src/data/sync_engine.dart';
import 'src/data/sync_providers.dart';
import 'src/pricing/live_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  AuthGateway? gateway;
  RemoteStore? remote;
  if (supabaseConfigured) {
    await Supabase.initialize(url: kSupabaseUrl, publishableKey: kSupabasePublishableKey);
    gateway = SupabaseAuthGateway(Supabase.instance.client);
    remote = SupabaseRemoteStore(Supabase.instance.client);
  }
  runApp(ProviderScope(
    overrides: [
      authGatewayProvider.overrideWithValue(gateway),
      remoteStoreProvider.overrideWithValue(remote),
      spotProviderProvider.overrideWithValue(
          LiveWithCacheProvider(live: LiveSpotProvider(), cache: PrefsSpotCache())),
    ],
    child: const MizanApp(),
  ));
}
