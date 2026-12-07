import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../domain/ai_review.dart';

/// Reads and writes the AI review of a trail in SQLite: one per trail, replaced when asked again.
class ReviewRepository {
  ReviewRepository(this._open);

  final Future<Database> Function() _open;

  Future<AiReview?> get(String trailId) async {
    final db = await _open();
    final rows = await db.query('trail_ai_reviews', columns: ['review'], where: 'trail_id = ?', whereArgs: [trailId]);
    if (rows.isEmpty) return null;
    try {
      return AiReview.fromJson((jsonDecode(rows.first['review'] as String) as Map).cast<String, Object?>());
    } catch (_) {
      // A review nobody can read any more is the same as none: the person can ask again.
      return null;
    }
  }

  Future<void> save(String trailId, AiReview review) async {
    final db = await _open();
    await db.insert('trail_ai_reviews', {
      'trail_id': trailId,
      'created_at': review.createdAt.toUtc().toIso8601String(),
      'model': review.model,
      'review': jsonEncode(review.toJson()),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> delete(String trailId) async {
    final db = await _open();
    await db.delete('trail_ai_reviews', where: 'trail_id = ?', whereArgs: [trailId]);
  }
}
