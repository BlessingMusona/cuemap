import 'package:shared_preferences/shared_preferences.dart';

import 'team_portal_picker.dart';

// Store only a team identifier, never a cached permission or team record.
// Including the signed-in account ID prevents shared devices from opening
// another account's previously visited portal.
String _key(String userId) => 'cuemap.lastTeamPortal.v1.$userId';

/// Resolves a saved ID against the current server-authorized directory.
/// A missing preference, revoked membership, failed network request or
/// unavailable local storage falls back to the normal portal chooser.
Future<TeamPortalOption?> restoreLastTeamPortal({
  required String userId,
  required Future<List<TeamPortalOption>> Function() load,
}) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final savedId = prefs.getString(_key(userId));
    if (savedId == null || savedId.isEmpty) return null;
    final teams = await load();
    for (final team in teams) {
      if (team.id == savedId) return team;
    }
  } catch (_) {
    // Keep the preference on transient failures. The chooser can retry
    // loading the directory and must still authorize any selection.
  }
  return null;
}

/// Best-effort local persistence must never block entering an approved team.
Future<void> rememberLastTeamPortal({
  required String userId,
  required String teamId,
}) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key(userId), teamId);
  } catch (_) {
    // The selected team remains usable even when preferences are unavailable.
  }
}
