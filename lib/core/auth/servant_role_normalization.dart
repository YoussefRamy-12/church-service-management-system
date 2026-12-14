/// Converts only confirmed legacy aliases to the canonical app role strings.
/// class_leader is intentionally preserved: it is a distinct legacy role,
/// not a confirmed alias for class_servant.
String normalizeServantRole(String? role) => switch (role?.trim()) {
  'leader' => 'overall_leader',
  'helper' => 'overall_helper',
  final value => value ?? '',
};
