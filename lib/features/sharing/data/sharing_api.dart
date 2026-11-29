import '../../../core/rust/api/sharing.dart' as rust;
import '../../../core/rust/sharing/trail_event.dart';
import '../../../core/rust/tracks/gpx.dart' as rust_gpx;
import '../../../core/rust/tracks/simplify.dart' as rust_track;
import '../../trail/domain/trail.dart';

export '../../../core/rust/api/sharing.dart' show ShareResult;

/// Publishing the user's trails over Nostr. Everything happens in the Rust core
/// (`rust/src/sharing`): building and signing events, talking to relays.
abstract final class SharingApi {
  /// Publishes a trail, signed with the user's key. Timestamps never leave the device.
  static Future<rust.ShareResult> shareTrail(Trail trail, {String? authorName}) => rust.shareTrail(
    trail: ShareInput(
      id: trail.id,
      name: trail.name,
      description: trail.description,
      activity: trail.activity,
      coordinates: [
        for (final c in trail.coordinates)
          rust_track.Point(latitude: c.latitude, longitude: c.longitude, altitude: c.altitude),
      ],
      waypoints: [
        for (final w in trail.waypoints)
          rust_gpx.Waypoint(latitude: w.latitude, longitude: w.longitude, altitude: w.altitude, name: w.name),
      ],
      authorName: authorName,
    ),
  );

  /// Asks relays to delete a shared trail. Returns the relays that took the request.
  static Future<List<String>> unshareTrail(String trailId) => rust.unshareTrail(trailId: trailId);
}
