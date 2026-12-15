import 'package:shared_preferences/shared_preferences.dart';

/// Persists tour completion and auto-tour preferences in [SharedPreferences].
class TourPreferences {
  TourPreferences(this._prefs);

  final SharedPreferences _prefs;

  static const String autoToursEnabledKey = 'screen_tours_auto_enabled_v1';
  static const String _seenPrefix = 'screen_tour_seen_';
  static const String _seenSuffix = '_v1';
  static const String _replayNextTourKey = 'screen_tour_replay_next_v1';
  static const String _promptDismissedPrefix = 'screen_tour_prompt_dismissed_v1_';

  // One-time compatibility inputs from the removed onboarding feature.
  static const String _legacyAutoToursEnabledKey =
      'onboarding_auto_tours_enabled';
  static const String _legacySeenPrefix = 'onboarding_seen_';
  static const String _legacyReplayNextTourKey =
      'onboarding_replay_next_tour';

  /// Migrates persisted keys from the removed onboarding feature.
  ///
  /// Existing values are preserved; current screen-tour keys always win.
  /// Legacy keys are removed after their values have been copied.
  Future<void> migrateLegacyKeys() async {
    final legacyAutoToursEnabled =
        _prefs.getBool(_legacyAutoToursEnabledKey);
    if (!_prefs.containsKey(autoToursEnabledKey) &&
        legacyAutoToursEnabled != null) {
      await _prefs.setBool(autoToursEnabledKey, legacyAutoToursEnabled);
    }

    final legacySeenKeys = _prefs
        .getKeys()
        .where(
          (key) =>
              key.startsWith(_legacySeenPrefix) && key.endsWith(_seenSuffix),
        )
        .toList();
    for (final legacyKey in legacySeenKeys) {
      final suffix = legacyKey.substring(_legacySeenPrefix.length);
      final currentKey = '$_seenPrefix$suffix';
      final value = _prefs.getBool(legacyKey);
      if (!_prefs.containsKey(currentKey) && value != null) {
        await _prefs.setBool(currentKey, value);
      }
      await _prefs.remove(legacyKey);
    }

    final legacyReplayRequest = _prefs.getBool(_legacyReplayNextTourKey);
    if (!_prefs.containsKey(_replayNextTourKey) &&
        legacyReplayRequest != null) {
      await _prefs.setBool(_replayNextTourKey, legacyReplayRequest);
    }

    await _prefs.remove(_legacyAutoToursEnabledKey);
    await _prefs.remove(_legacyReplayNextTourKey);
  }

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

  /// Clears all current and legacy per-screen seen flags.
  Future<void> clearAllSeenTours() async {
    final keys = _prefs
        .getKeys()
        .where(
          (k) =>
              (k.startsWith(_seenPrefix) || k.startsWith(_legacySeenPrefix)) &&
              k.endsWith(_seenSuffix),
        )
        .toList();
    for (final key in keys) {
      await _prefs.remove(key);
    }
  }
}
