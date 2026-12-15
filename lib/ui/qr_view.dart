import 'package:flutter/material.dart';
import 'package:qr/qr.dart';

/// Draws a QR code for [data], or says why it could not.
///
/// The code is generated on the device from the text alone — nothing is
/// fetched and nothing is sent. It is **not signed**; see `domain/card.dart`
/// and the notice the card screen prints beside it.
class QrView extends StatelessWidget {
  const QrView({required this.data, this.size = 240, super.key});

  final String data;
  final double size;

  @override
  Widget build(BuildContext context) {
    QrImage? image;
    try {
      image = QrImage(
        QrCode(
          payload: QrPayload.fromString(data),
          // The card is shown on a screen and may be read off a photograph, so
          // the extra recovery is worth the extra modules.
          errorCorrectLevel: QrErrorCorrectLevel.quartile,
        ),
      );
    } on Exception {
      image = null;
    }

    if (image == null) {
      return _Unavailable(size: size);
    }
    return Semantics(
      label: 'QR code holding this child\'s recorded doses. Not signed.',
      image: true,
      child: Container(
        width: size,
        height: size,
        padding: const EdgeInsets.all(12),
        decoration: const BoxDecoration(
          // Always on white: a scanner needs the contrast, in either theme.
          color: Colors.white,
          borderRadius: BorderRadius.all(Radius.circular(10)),
        ),
        child: CustomPaint(
          painter: _QrPainter(image),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _Unavailable extends StatelessWidget {
  const _Unavailable({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: const BorderRadius.all(Radius.circular(10)),
      ),
      child: Text(
        'Too many doses to fit in one QR code. Use "Copy card text" instead.',
        textAlign: TextAlign.center,
        style: TextStyle(color: scheme.onSurfaceVariant),
      ),
    );
  }
}

class _QrPainter extends CustomPainter {
  const _QrPainter(this.image);

  final QrImage image;

  @override
  void paint(Canvas canvas, Size size) {
    final count = image.moduleCount;
    if (count == 0) return;
    final module = size.width / count;
    final paint = Paint()..color = Colors.black;
    for (var row = 0; row < count; row++) {
      for (var col = 0; col < count; col++) {
        if (!image.isDark(row, col)) continue;
        canvas.drawRect(
          // A hair of overlap, so neighbouring modules do not show a seam when
          // the module size is not a whole number of pixels.
          Rect.fromLTWH(col * module, row * module, module + 0.5, module + 0.5),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter oldDelegate) => oldDelegate.image != image;
}
