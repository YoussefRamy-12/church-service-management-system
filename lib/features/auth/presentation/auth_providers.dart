import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart' show StateProvider;
import 'package:go_router/go_router.dart';

import '../../../core/network/supabase_client_provider.dart';
import '../data/servant_profile_repository.dart';
import '../data/session_identity_repository.dart';
import '../data/supabase_auth_repository.dart';
import '../domain/entities/auth_user.dart';
import '../domain/entities/session_identity.dart';
import '../domain/entities/servant_profile.dart';
import '../../../core/auth/servant_role_normalization.dart';
import '../domain/repositories/auth_repository.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return SupabaseAuthRepository(ref.watch(supabaseClientProvider));
});

final servantProfileRepositoryProvider = Provider<ServantProfileRepository>((
  ref,
) {
  return ServantProfileRepository(ref.watch(supabaseClientProvider));
});

final sessionIdentityRepositoryProvider = Provider<SessionIdentityRepository>((
  ref,
) {
  return SessionIdentityRepository(ref.watch(supabaseClientProvider));
});

final authUserProvider = StreamProvider<AuthUser?>((ref) {
  return ref.watch(authRepositoryProvider).authStateChanges;
});

final currentAuthUserProvider = Provider<AuthUser?>((ref) {
  final authState = ref.watch(authUserProvider);
  return authState.hasValue
      ? authState.value
      : ref.watch(authRepositoryProvider).currentUser;
});

final currentSessionIdentityProvider = FutureProvider<SessionIdentity?>((
  ref,
) async {
  final user = ref.watch(currentAuthUserProvider);
  if (user == null) return null;

  return ref
      .watch(sessionIdentityRepositoryProvider)
      .resolve(user.id)
      .timeout(const Duration(seconds: 20));
});

final currentServantProfileProvider = FutureProvider<ServantProfile?>((
  ref,
) async {
  final identity = await ref.watch(currentSessionIdentityProvider.future);
  return switch (identity) {
    ServantIdentity(:final profile) => _canonicalizeProfile(profile),
    MultiServiceServantIdentity() => _canonicalizeProfile(
      ref.watch(selectedServantProfileProvider),
    ),
    _ => null,
  };
});

ServantProfile? _canonicalizeProfile(ServantProfile? profile) =>
    profile?.copyWith(role: normalizeServantRole(profile.role));

final selectedServantProfileProvider = StateProvider<ServantProfile?>(
  (ref) => null,
);

final isSuperAdminProvider = Provider<bool>((ref) {
  final identity = ref.watch(currentSessionIdentityProvider);
  return identity.hasValue && identity.value is SuperAdminIdentity;
});

Future<void> signOutAndGoToLogin(WidgetRef ref, BuildContext context) async {
  try {
    await ref.read(authRepositoryProvider).signOut();
  } catch (_) {
    // In an offline-first app, network or Supabase failure should still allow local sign out.
  }
  ref.read(selectedServantProfileProvider.notifier).state = null;
  ref.invalidate(currentSessionIdentityProvider);
  ref.invalidate(currentServantProfileProvider);
  if (context.mounted) context.go('/login');
}
