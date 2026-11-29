import '../../../core/rust/analysis/geo.dart';
import '../../../core/rust/api/sharing.dart' as rust;
import '../../../core/rust/sharing/trail_event.dart';
import '../../trail/domain/gps_coordinate.dart';

export '../../../core/rust/sharing/trail_event.dart' show ExploreQuery, SharedTrail, Fidelity;
export '../../../core/rust/tracks/difficulty.dart' show Difficulty;

/// A shared trail's points as the app's own coordinate type.
List<GpsCoordinate> sharedCoordinates(SharedTrail t) => [
  for (final p in t.coordinates) GpsCoordinate(latitude: p.latitude, longitude: p.longitude, altitude: p.altitude),
];

List<Waypoint> sharedWaypoints(SharedTrail t) => [
  for (final w in t.waypoints)
    Waypoint(latitude: w.latitude, longitude: w.longitude, altitude: w.altitude, name: w.name),
];

/// Exploring trails other people shared over Nostr, and the relay list. Everything happens in the
/// Rust core (`rust/src/sharing`): talking to relays, validating what comes back.
abstract final class ExploreApi {
  static Future<List<String>> relaysList() => rust.relaysList();
  static Future<List<String>> relaysAdd(String url) => rust.relaysAdd(url: url);
  static Future<List<String>> relaysRemove(String url) => rust.relaysRemove(url: url);
  static Future<List<String>> relaysReset() => rust.relaysReset();

  static Future<List<SharedTrail>> explore(ExploreQuery query) => rust.exploreTrails(query: query);
}

Activity? activityOrNull(String id) => id == 'foot' ? Activity.foot : (id == 'bike' ? Activity.bike : null);
