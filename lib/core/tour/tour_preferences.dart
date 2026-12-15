import 'package:shared_preferences/shared_preferences.dart';

/// Persists tour completion and auto-tour preferences in [SharedPreferences].
class TourPreferences {
  TourPreferences(this._prefs);

  final SharedPreferences _prefs;

  static const String autoToursEnabledKey = 'onboarding_auto_tours_enabled';
  static const String _seenPrefix = 'onboarding_seen_';
  static const String _seenSuffix = '_v1';
  static const String _replayNextTourKey = 'onboarding_replay_next_tour';
  static const String _promptDismissedPrefix = 'screen_tour_prompt_dismissed_v1_';

  /// Builds the preference key for [screenId] and [role].
  static String seenKey(String screenId, String role) =>
      '$_seenPrefix${screenId}_$role$_seenSuffix';

  /// Whether automatic tours are enabled (defaults to `true`).
  bool get autoToursEnabled => _prefs.getBool(autoToursEnabledKey) ?? true;

  /// Sets whether automatic tours are enabled.
  Future<bool> setAutoToursEnabled(bool enabled) =>
      _prefs.setBool(autoToursEnabledKey, enabled);

  /// Returns `true` if the tour for [screenId] and [role] has been seen.
  bool isSeen(String screenId, String role) =>
      _prefs.getBool(seenKey(screenId, role)) ?? false;

  /// Marks the tour for [screenId] and [role] as seen.
  Future<bool> markSeen(String screenId, String role) =>
      _prefs.setBool(seenKey(screenId, role), true);

  /// Clears the seen flag for [screenId] and [role] (used on Replay).
  Future<bool> clearSeen(String screenId, String role) =>
      _prefs.remove(seenKey(screenId, role));

  /// Whether the first-visit prompt was dismissed for this screen and role.
  bool isPromptDismissed(String screenId, String role) =>
      _prefs.getBool('$_promptDismissedPrefix${screenId}_$role') ?? false;

  /// Persists dismissal of the first-visit prompt for this screen and role.
  Future<bool> markPromptDismissed(String screenId, String role) =>
      _prefs.setBool('$_promptDismissedPrefix${screenId}_$role', true);

  /// Requests one manual replay on the next screen that starts a tour.
  /// This bypasses the automatic-tour preference for that one tour only.
  Future<bool> requestReplayNextTour() =>
      _prefs.setBool(_replayNextTourKey, true);

  /// Consumes the one-time manual replay request, if present.
  Future<bool> consumeReplayNextTour() async {
    final shouldReplay = _prefs.getBool(_replayNextTourKey) ?? false;
    if (shouldReplay) await _prefs.remove(_replayNextTourKey);
    return shouldReplay;
  }

  /// Clears all `onboarding_seen_*_v1` keys.
  Future<void> clearAllSeenTours() async {
    final keys = _prefs
        .getKeys()
        .where((k) => k.startsWith(_seenPrefix) && k.endsWith(_seenSuffix))
        .toList();
    for (final key in keys) {
      await _prefs.remove(key);
    }
  }
}
