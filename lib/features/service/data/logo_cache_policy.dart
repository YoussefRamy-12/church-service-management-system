/// Pure cache invalidation rule for service logos.
abstract final class LogoCachePolicy {
  static bool shouldRefresh({
    required String? remoteLogoPath,
    required int? remoteLogoVersion,
    required String? cachedLogoPath,
    required int? cachedLogoVersion,
  }) {
    if (remoteLogoPath == null) return false;
    return remoteLogoPath != cachedLogoPath ||
        remoteLogoVersion != cachedLogoVersion;
  }
}
