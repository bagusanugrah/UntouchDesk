import 'package:material_ui/material_ui.dart';

import '../services/host_strings.dart';

/// Crisp vector flag badge rendered via CustomPainter so flags look sharp
/// across both Linux and Windows regardless of system emoji fonts.
class FlagIcon extends StatelessWidget {
  final AppLanguage language;
  final double width;
  final double height;

  const FlagIcon({
    super.key,
    required this.language,
    this.width = 20,
    this.height = 14,
  });

  @override
  Widget build(BuildContext context) {
    final borderColor =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.22);
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: borderColor, width: 0.6),
      ),
      clipBehavior: Clip.antiAlias,
      child: CustomPaint(
        painter: language == AppLanguage.en
            ? const _UsFlagPainter()
            : const _IdFlagPainter(),
      ),
    );
  }
}

class _UsFlagPainter extends CustomPainter {
  const _UsFlagPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final stripeH = size.height / 13;
    final redPaint = Paint()..color = const Color(0xFFB22234);
    final whitePaint = Paint()..color = const Color(0xFFFFFFFF);
    final bluePaint = Paint()..color = const Color(0xFF3C3B6E);

    canvas.drawRect(Offset.zero & size, whitePaint);
    for (var i = 0; i < 13; i += 2) {
      canvas.drawRect(
        Rect.fromLTWH(0, i * stripeH, size.width, stripeH),
        redPaint,
      );
    }

    final cantonW = size.width * 0.44;
    final cantonH = stripeH * 7;
    canvas.drawRect(Rect.fromLTWH(0, 0, cantonW, cantonH), bluePaint);

    // Subtle crisp star dots (5x4 grid)
    final dotRadius = (cantonH / 16).clamp(0.45, 0.8);
    for (var row = 0; row < 4; row++) {
      for (var col = 0; col < 5; col++) {
        final cx = cantonW * (col + 0.6) / 5.2;
        final cy = cantonH * (row + 0.6) / 4.2;
        canvas.drawCircle(Offset(cx, cy), dotRadius, whitePaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _IdFlagPainter extends CustomPainter {
  const _IdFlagPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final halfH = size.height / 2;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, halfH),
      Paint()..color = const Color(0xFFCE1126),
    );
    canvas.drawRect(
      Rect.fromLTWH(0, halfH, size.width, halfH),
      Paint()..color = const Color(0xFFFFFFFF),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
