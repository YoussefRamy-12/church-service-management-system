/// Thrown when an operation requiring Supabase is attempted without a network.
class ServiceBrandingOfflineException implements Exception {
  const ServiceBrandingOfflineException([
    this.message = 'Service branding changes and logo uploads require an internet connection.',
  ]);

  final String message;

  @override
  String toString() => 'ServiceBrandingOfflineException: $message';
}

class ServiceBrandingValidationException implements Exception {
  const ServiceBrandingValidationException(this.message);

  final String message;

  @override
  String toString() => 'ServiceBrandingValidationException: $message';
}
