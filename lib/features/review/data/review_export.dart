import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/gps/track_files.dart';
import '../../trail/domain/trail.dart';

/// Renders what is inside [boundary] to a PNG and opens the share sheet with it.
/// [pixelRatio] 3 gives a sharp picture on a phone.
Future<void> shareReviewPng(Trail trail, RenderRepaintBoundary boundary, {double pixelRatio = 3}) async {
  final image = await boundary.toImage(pixelRatio: pixelRatio);
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) throw Exception('Could not draw the picture');
    final dir = await getTemporaryDirectory();
    final stem = gpxFileName(trail).replaceFirst(RegExp(r'\.gpx$'), '');
    final file = File(p.join(dir.path, '$stem-review.png'));
    await file.writeAsBytes(data.buffer.asUint8List(), flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'image/png')],
        title: trail.name,
      ),
    );
  } finally {
    image.dispose();
  }
}
