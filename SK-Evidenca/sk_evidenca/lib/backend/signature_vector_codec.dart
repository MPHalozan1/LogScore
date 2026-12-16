//**************************************************************************
// Compact vector signature codec for SK-Evidenca. Parses and serializes   *
// {"v":1,"w":480,"h":180,"s":[[[x,y],...]]} JSON strokes (<1 KB) while    *
// staying seamlessly backwards-compatible with legacy PNG base64 strings.  *
//**************************************************************************

import 'dart:convert';
import 'dart:ui' show Offset, Size;

class VectorSignatureData {
  final double width;
  final double height;
  final List<List<Offset>> strokes;

  const VectorSignatureData({
    required this.width,
    required this.height,
    required this.strokes,
  });

  bool get isEmpty => strokes.isEmpty;
}

class SignatureVectorCodec {
  SignatureVectorCodec._();

  // Returns true if [raw] is a compact vector signature JSON payload.
  static bool isVectorJson(String raw) {
    final trimmed = raw.trim();
    return trimmed.startsWith('{') && trimmed.contains('"s"');
  }

  // Encodes Flutter canvas strokes into compact downsampled JSON.
  static String encodeStrokes(List<List<Offset>> rawStrokes, Size canvasSize) {
    final w = (canvasSize.width <= 0 ? 440.0 : canvasSize.width).round();
    final h = (canvasSize.height <= 0 ? 145.0 : canvasSize.height).round();
    final encoded = <List<List<int>>>[];

    for (final stroke in rawStrokes) {
      if (stroke.isEmpty) continue;
      final pts = <List<int>>[];
      Offset? prev;
      for (int i = 0; i < stroke.length; i++) {
        final cur = stroke[i];
        final isLast = i == stroke.length - 1;
        if (prev == null ||
            isLast ||
            (cur - prev).distance >= 3.2) {
          pts.add([cur.dx.round(), cur.dy.round()]);
          prev = cur;
        }
      }
      if (pts.isNotEmpty) encoded.add(pts);
    }

    if (encoded.isEmpty) return '';
    return jsonEncode({'v': 1, 'w': w, 'h': h, 's': encoded});
  }

  // Decodes vector signature JSON into normalized drawable strokes.
  static VectorSignatureData? decode(String raw) {
    if (!isVectorJson(raw)) return null;
    try {
      final map = jsonDecode(raw.trim());
      if (map is! Map) return null;
      final w = (map['w'] as num?)?.toDouble() ?? 480.0;
      final h = (map['h'] as num?)?.toDouble() ?? 180.0;
      final rawStrokes = map['s'];
      if (rawStrokes is! List) return null;

      final strokes = <List<Offset>>[];
      for (final item in rawStrokes) {
        if (item is! List) continue;
        final pts = <Offset>[];
        for (final pt in item) {
          if (pt is List && pt.length >= 2) {
            final x = (pt[0] as num?)?.toDouble();
            final y = (pt[1] as num?)?.toDouble();
            if (x != null && y != null) {
              pts.add(Offset(x, y));
            }
          }
        }
        if (pts.isNotEmpty) strokes.add(pts);
      }
      if (strokes.isEmpty) return null;
      return VectorSignatureData(
        width: w <= 0 ? 480.0 : w,
        height: h <= 0 ? 180.0 : h,
        strokes: strokes,
      );
    } catch (_) {
      return null;
    }
  }
}
