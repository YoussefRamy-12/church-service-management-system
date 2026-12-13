import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:marionette_flutter/marionette_flutter.dart';

import 'app/app.dart';
import 'core/config/supabase_initializer.dart';
import 'core/providers/service_branding_provider.dart';
import 'features/service/service.dart';

Future<void> main() async {
  MarionetteBinding.ensureInitialized();
  await initializeSupabase();
  runApp(
    ProviderScope(
      overrides: [
        serviceBrandingReaderProvider.overrideWith(
          (ref) => ref.watch(serviceBrandingReaderImplementationProvider),
        ),
        serviceDetailsUpdaterProvider.overrideWith(
          (ref) => ref.watch(serviceDetailsUpdaterImplementationProvider),
        ),
      ],
      child: const ChurchServiceApp(),
    ),
  );
}
