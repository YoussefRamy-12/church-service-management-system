import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:marionette_flutter/marionette_flutter.dart';

import 'app/app.dart';
import 'core/config/supabase_initializer.dart';
import 'core/providers/service_branding_provider.dart';
import 'core/features/service_feature.dart';
import 'features/attendance/attendance_module.dart';
import 'features/export/export_module.dart';
import 'features/follow_up/follow_up_module.dart';
import 'features/points_store/points_store_module.dart';
import 'features/bonus_points/bonus_points_module.dart';
import 'features/reports/reports_module.dart';
import 'features/spiritual_notebook/spiritual_notebook_module.dart';
import 'features/weekly_prep/weekly_prep_module.dart';
import 'features/service/service.dart';

Future<void> main() async {
  MarionetteBinding.ensureInitialized();
  await initializeSupabase();
  runApp(
    ProviderScope(
      overrides: [
        serviceFeatureRegistryProvider.overrideWithValue(
          const ServiceFeatureRegistry([
            attendanceFeature,
            followUpFeature,
            reportsFeature,
            weeklyPrepFeature,
            spiritualNotebookFeature,
            exportFeature,
            graduationFeature,
            pointsStoreFeature,
            pointsPosFeature,
            seasonResetFeature,
            bonusPointsFeature,
          ]),
        ),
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
