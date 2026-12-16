import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A service-scoped, Super-Admin-managed module descriptor.
///
/// Each entry in [requiresAny] is an OR-group; every group must have at least
/// one enabled key. The descriptor is contributed by its feature package and
/// assembled in the application composition root.
class ServiceFeatureDescriptor {
  const ServiceFeatureDescriptor({
    required this.key,
    required this.labelAr,
    this.requiresAny = const [],
    this.sensitive = false,
    this.routePrefixes = const {},
    this.navSegments = const {},
    this.dashboardShortcutIds = const {},
    this.helpFeatureIds = const {},
    this.tourTargetIds = const {},
    this.tourScreenIds = const {},
  });

  final String key;
  final String labelAr;
  final List<Set<String>> requiresAny;
  final bool sensitive;
  final Set<String> routePrefixes;
  final Set<String> navSegments;
  final Set<String> dashboardShortcutIds;
  final Set<String> helpFeatureIds;
  final Set<String> tourTargetIds;
  final Set<String> tourScreenIds;
}

class ServiceFeatureRegistry {
  const ServiceFeatureRegistry(this.features);

  final List<ServiceFeatureDescriptor> features;

  ServiceFeatureDescriptor? descriptorFor(String key) {
    for (final descriptor in features) {
      if (descriptor.key == key) return descriptor;
    }
    return null;
  }

  String? featureForRoute(String serviceRelativePath) {
    final path = _normalizePath(serviceRelativePath);
    final matches = <({String key, int length})>[];
    for (final descriptor in features) {
      for (final prefix in descriptor.routePrefixes) {
        final normalized = _normalizePath(prefix);
        if (path == normalized || path.startsWith('$normalized/')) {
          matches.add((key: descriptor.key, length: normalized.length));
        }
      }
    }
    if (matches.isEmpty) return null;
    matches.sort((a, b) => b.length.compareTo(a.length));
    return matches.first.key;
  }

  String? featureForNavSegment(String segment) => _lookup(
    segment,
    (item) => item.navSegments,
  );

  String? featureForDashboardShortcut(String id) => _lookup(
    id,
    (item) => item.dashboardShortcutIds,
  );

  String? featureForHelpFeature(String id) => _lookup(
    id,
    (item) => item.helpFeatureIds,
  );

  String? featureForTourTarget(String id) => _lookup(
    id,
    (item) => item.tourTargetIds,
  );

  String? featureForTourScreen(String screenId) => _lookup(
    screenId,
    (item) => item.tourScreenIds,
  );

  String? _lookup(
    String value,
    Set<String> Function(ServiceFeatureDescriptor) selector,
  ) {
    for (final descriptor in features) {
      if (selector(descriptor).contains(value)) return descriptor.key;
    }
    return null;
  }

  List<String> dependencyErrors(Map<String, bool> values) {
    final errors = <String>[];
    final snapshot = ServiceFeatureSnapshot(values: values);
    for (final descriptor in features) {
      if (values[descriptor.key] != true) continue;
      for (final group in descriptor.requiresAny) {
        if (!group.any((key) => snapshot.isEnabled(key, this))) {
          errors.add(descriptor.key);
          break;
        }
      }
    }
    return errors;
  }

  static String _normalizePath(String path) =>
      path.replaceAll(RegExp(r'^/+|/+$'), '');
}

class ServiceFeatureSnapshot {
  ServiceFeatureSnapshot({
    required Map<String, bool> values,
    this.fromCache = false,
    this.usedOfflineDefaults = false,
  }) : values = Map.unmodifiable(values);

  final Map<String, bool> values;
  final bool fromCache;
  final bool usedOfflineDefaults;

  bool isEnabled(String key, ServiceFeatureRegistry registry) {
    return _isEnabled(key, registry, <String>{});
  }

  bool isDashboardShortcutEnabled(
    String shortcutId,
    ServiceFeatureRegistry registry,
  ) {
    final key = registry.featureForDashboardShortcut(shortcutId);
    return key == null || isEnabled(key, registry);
  }

  bool _isEnabled(
    String key,
    ServiceFeatureRegistry registry,
    Set<String> visited,
  ) {
    if (values[key] != true) return false;
    if (!visited.add(key)) return false;
    final descriptor = registry.descriptorFor(key);
    if (descriptor == null) return true;
    for (final group in descriptor.requiresAny) {
      var satisfied = false;
      for (final dependency in group) {
        if (_isEnabled(dependency, registry, {...visited})) {
          satisfied = true;
          break;
        }
      }
      if (!satisfied) return false;
    }
    return true;
  }

  factory ServiceFeatureSnapshot.offlineDefaults(
    ServiceFeatureRegistry registry,
  ) {
    return ServiceFeatureSnapshot(
      values: {
        for (final feature in registry.features)
          feature.key: !feature.sensitive,
      },
      usedOfflineDefaults: true,
    );
  }

  factory ServiceFeatureSnapshot.withFallbacks({
    required Map<String, bool> values,
    required ServiceFeatureRegistry registry,
    bool fromCache = false,
  }) {
    // A cached or server-loaded snapshot is authoritative: a registered
    // key omitted by the server is disabled, matching private.is_feature_enabled.
    // Offline fail-open defaults are used only when no snapshot exists at all.
    return ServiceFeatureSnapshot(
      values: {
        for (final feature in registry.features)
          feature.key: values[feature.key] ?? false,
      },
      fromCache: fromCache,
      usedOfflineDefaults: false,
    );
  }
}


/// Returns the service dashboard redirect for a disabled module deep link.
/// The caller remains responsible for loading flags and invoking this from
/// the central GoRouter redirect callback.
String? serviceFeatureDashboardRedirect(
  String serviceId,
  String moduleKey,
  ServiceFeatureRegistry registry,
  ServiceFeatureSnapshot flags,
) {
  if (flags.isEnabled(moduleKey, registry)) return null;
  return '/service/$serviceId/dashboard?moduleDisabled=$moduleKey';
}

String? serviceFeatureRedirectForPath(
  String path,
  ServiceFeatureRegistry registry,
  ServiceFeatureSnapshot flags,
) {
  final match = RegExp(r'^/service/([^/]+)(?:/(.*))?$').firstMatch(path);
  if (match == null) return null;
  final serviceId = match.group(1)!;
  final relativePath = match.group(2) ?? '';
  final moduleKey = registry.featureForRoute(relativePath);
  if (moduleKey == null) return null;
  return serviceFeatureDashboardRedirect(
    serviceId,
    moduleKey,
    registry,
    flags,
  );
}

final serviceFeatureRegistryProvider = Provider<ServiceFeatureRegistry>(
  (ref) => const ServiceFeatureRegistry([]),
);
