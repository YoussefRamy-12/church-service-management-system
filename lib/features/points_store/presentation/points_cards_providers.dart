import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/connectivity_service.dart';
import '../../../core/network/connectivity_service_impl.dart';
import '../../../core/network/supabase_client_provider.dart';
import '../data/supabase_points_cards_repository.dart';
import '../domain/repositories/points_cards_repository.dart';
import 'points_cards_pdf_service.dart';

final pointsCardsRepositoryProvider = Provider<PointsCardsRepository>((ref) {
  return SupabasePointsCardsRepository(ref.watch(supabaseClientProvider));
});

final pointsCardsConnectivityProvider = Provider<ConnectivityService>(
  (ref) => ConnectivityServiceImpl(),
);

final pointsCardsPdfServiceProvider = Provider<PointsCardsPdfService>(
  (ref) => const PointsCardsPdfService(),
);
