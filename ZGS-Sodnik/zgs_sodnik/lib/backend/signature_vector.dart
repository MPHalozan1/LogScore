//**************************************************************************
// Compact vector signature encoder/decoder for ZGS-Sodnik. Serializes     *
// SignatureController strokes into lightweight JSON {"v":1,"w":...,"h":.. *
// ,"s":[[[x,y],...]]} (<1 KB) so Wi-Fi Burst uploads succeed reliably     *
// even on 1-bar field Wi-Fi, with safe fallback rendering for PNG base64. *
//**************************************************************************

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:signature/signature.dart';

class VectorSignatureData {
  final double width;
  final double height;
  final List<List<Offset>> strokes;

  const VectorSignatureData({
    required this.width,
    required this.height,
    required this.strokes,
  });
}

class SignatureVectorCodec {
  SignatureVectorCodec._();

  static bool isVectorJson(String? raw) {
    if (raw == null) return false;
    final trimmed = raw.trim();
    return trimmed.startsWith('{') && trimmed.contains('"s"');
  }

  static bool hasValidSignature(String? raw) {
    if (raw == null || raw.trim().isEmpty) return false;
    if (decode(raw) != null) return true;
    try {
      return base64Decode(raw.trim()).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  // Encodes downsampled SignatureController strokes into compact JSON (<1 KB).
  static String? encodeFromController(
    SignatureController ctrl, {
    Size canvasSize = const Size(340, 150),
  }) {
    if (ctrl.isEmpty) return null;
    final points = ctrl.points;
    if (points.isEmpty) return null;

    final strokes = <List<List<int>>>[];
    var current = <List<int>>[];
    Offset? prevOffset;

    for (final pt in points) {
      if (pt.type == PointType.move) {
        if (current.isNotEmpty) {
          strokes.add(current);
          current = <List<int>>[];
        }
        final rx = pt.offset.dx.round();
        final ry = pt.offset.dy.round();
        current.add([rx, ry]);
        prevOffset = pt.offset;
      } else {
        final dist = prevOffset != null
            ? (pt.offset - prevOffset).distance
            : 999.0;
        if (dist >= 3.2) {
          current.add([pt.offset.dx.round(), pt.offset.dy.round()]);
          prevOffset = pt.offset;
        }
      }
    }
    if (current.isNotEmpty) strokes.add(current);
    if (strokes.isEmpty) return null;

    final w = canvasSize.width <= 0 ? 340 : canvasSize.width.round();
    final h = canvasSize.height <= 0 ? 150 : canvasSize.height.round();
    return jsonEncode({'v': 1, 'w': w, 'h': h, 's': strokes});
  }

  static VectorSignatureData? decode(String? raw) {
    if (!isVectorJson(raw)) return null;
    try {
      final dec = jsonDecode(raw!.trim());
      if (dec is! Map) return null;
      final w = (dec['w'] as num?)?.toDouble() ?? 340.0;
      final h = (dec['h'] as num?)?.toDouble() ?? 150.0;
      final rawStrokes = dec['s'];
      if (rawStrokes is! List) return null;

      final strokes = <List<Offset>>[];
      for (final item in rawStrokes) {
        if (item is! List) continue;
        final pts = <Offset>[];
        for (final pt in item) {
          if (pt is List && pt.length >= 2) {
            final x = (pt[0] as num?)?.toDouble();
            final y = (pt[1] as num?)?.toDouble();
            if (x != null && y != null) pts.add(Offset(x, y));
          }
        }
        if (pts.isNotEmpty) strokes.add(pts);
      }
      if (strokes.isEmpty) return null;
      return VectorSignatureData(
        width: w <= 0 ? 340.0 : w,
        height: h <= 0 ? 150.0 : h,
        strokes: strokes,
      );
    } catch (_) {
      return null;
    }
  }
}

//**************************************************************************
// Renders either compact vector JSON signatures or legacy PNG base64.     *
//**************************************************************************
class SignaturePreviewWidget extends StatelessWidget {
  final String rawSignature;
  final Color penColor;

  const SignaturePreviewWidget({
    super.key,
    required this.rawSignature,
    this.penColor = const Color(0xFF141B17),
  });

  @override
  Widget build(BuildContext context) {
    final vec = SignatureVectorCodec.decode(rawSignature);
    if (vec != null) {
      return CustomPaint(
        painter: _VectorSigPainter(data: vec, penColor: penColor),
      );
    }
    try {
      final bytes = base64Decode(rawSignature.trim());
      if (bytes.isNotEmpty) {
        return Image.memory(bytes, fit: BoxFit.contain);
      }
    } catch (_) {}
    return const SizedBox.shrink();
  }
}

class _VectorSigPainter extends CustomPainter {
  final VectorSignatureData data;
  final Color penColor;

  const _VectorSigPainter({required this.data, required this.penColor});

  @override
  void paint(Canvas canvas, Size size) {
    if (data.strokes.isEmpty || data.width <= 0 || data.height <= 0) return;
    final sx = size.width / data.width;
    final sy = size.height / data.height;
    final scale = sx < sy ? sx : sy;
    final dx = (size.width - data.width * scale) / 2;
    final dy = (size.height - data.height * scale) / 2;

    final p = Paint()
      ..color = penColor
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    for (final stroke in data.strokes) {
      if (stroke.isEmpty) continue;
      if (stroke.length == 1) {
        canvas.drawCircle(
          Offset(dx + stroke.first.dx * scale, dy + stroke.first.dy * scale),
          1.4,
          p,
        );
      } else {
        final path = Path()
          ..moveTo(dx + stroke.first.dx * scale, dy + stroke.first.dy * scale);
        for (int i = 1; i < stroke.length; i++) {
          path.lineTo(dx + stroke[i].dx * scale, dy + stroke[i].dy * scale);
        }
        canvas.drawPath(path, p);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _VectorSigPainter oldDelegate) =>
      oldDelegate.data != data || oldDelegate.penColor != penColor;
}
