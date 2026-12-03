// Vector geometry transcribed from frozen design/exports/icons/*.svg.
// Only color and the semantic icon box adapt to the active theme.
import 'package:material_ui/material_ui.dart';

enum CashFlowGlyph {
  home,
  budget,
  plus,
  activity,
  settings,
  search,
  close,
  chevron,
  dropdown,
  info,
  warning,
  cloud,
  check,
  food,
  income,
  transfer,
  shopping,
  transport,
  briefcase,
  bank,
  wallet,
  cash,
  eye,
  expense,
  back,
}

class CashFlowIcon extends StatelessWidget {
  const CashFlowIcon(this.glyph, {super.key, this.color, this.size = 24});
  final CashFlowGlyph glyph;
  final Color? color;
  final double size;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Center(
      widthFactor: 1,
      heightFactor: 1,
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _GlyphPainter(glyph, color ?? IconTheme.of(context).color!),
        ),
      ),
    ),
  );
}

class _GlyphPainter extends CustomPainter {
  const _GlyphPainter(this.glyph, this.color);
  final CashFlowGlyph glyph;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final path = switch (glyph) {
      CashFlowGlyph.home =>
        Path()
          ..moveTo(0, 7)
          ..lineTo(8, 0)
          ..lineTo(16, 7)
          ..lineTo(16, 16)
          ..lineTo(10, 16)
          ..lineTo(10, 10)
          ..lineTo(6, 10)
          ..lineTo(6, 16)
          ..lineTo(0, 16)
          ..lineTo(0, 7)
          ..close(),
      CashFlowGlyph.budget =>
        Path()
          ..moveTo(6.928, 1)
          ..cubicTo(2.824, 1.555, -0.177, 5.15, 0.008, 9.286)
          ..cubicTo(0.194, 13.423, 3.505, 16.734, 7.642, 16.92)
          ..cubicTo(11.778, 17.105, 15.373, 14.103, 15.928, 10)
          ..lineTo(6.928, 10)
          ..lineTo(6.928, 1)
          ..close()
          ..moveTo(9.928, 0)
          ..lineTo(9.928, 7)
          ..lineTo(16.928, 7)
          ..cubicTo(16.492, 3.33, 13.598, 0.436, 9.928, 0)
          ..close(),
      CashFlowGlyph.plus =>
        Path()
          ..moveTo(7, 0)
          ..lineTo(7, 14)
          ..moveTo(0, 7)
          ..lineTo(14, 7),
      CashFlowGlyph.activity =>
        Path()
          ..moveTo(3, 5)
          ..lineTo(9, 5)
          ..moveTo(3, 8)
          ..lineTo(9, 8)
          ..moveTo(0, 0)
          ..lineTo(12, 0)
          ..lineTo(12, 16)
          ..lineTo(9, 14)
          ..lineTo(6, 16)
          ..lineTo(3, 14)
          ..lineTo(0, 16)
          ..lineTo(0, 0)
          ..close(),
      CashFlowGlyph.settings =>
        Path()
          ..moveTo(0, 2)
          ..lineTo(8, 2)
          ..moveTo(12, 2)
          ..lineTo(16, 2)
          ..moveTo(0, 12)
          ..lineTo(3, 12)
          ..moveTo(7, 12)
          ..lineTo(16, 12)
          ..moveTo(12, 2)
          ..cubicTo(12, 3.105, 11.105, 4, 10, 4)
          ..cubicTo(8.895, 4, 8, 3.105, 8, 2)
          ..cubicTo(8, 0.895, 8.895, 0, 10, 0)
          ..cubicTo(11.105, 0, 12, 0.895, 12, 2)
          ..close()
          ..moveTo(7, 12)
          ..cubicTo(7, 13.105, 6.105, 14, 5, 14)
          ..cubicTo(3.895, 14, 3, 13.105, 3, 12)
          ..cubicTo(3, 10.895, 3.895, 10, 5, 10)
          ..cubicTo(6.105, 10, 7, 10.895, 7, 12)
          ..close(),
      CashFlowGlyph.search =>
        Path()
          ..moveTo(10.5, 10.5)
          ..lineTo(16, 16)
          ..moveTo(12, 6)
          ..cubicTo(12, 9.314, 9.314, 12, 6, 12)
          ..cubicTo(2.686, 12, 0, 9.314, 0, 6)
          ..cubicTo(0, 2.686, 2.686, 0, 6, 0)
          ..cubicTo(9.314, 0, 12, 2.686, 12, 6)
          ..close(),
      CashFlowGlyph.close =>
        Path()
          ..moveTo(0, 0)
          ..lineTo(10, 10)
          ..moveTo(10, 0)
          ..lineTo(0, 10),
      CashFlowGlyph.chevron =>
        Path()
          ..moveTo(0, 0)
          ..lineTo(5, 5)
          ..lineTo(0, 10),
      CashFlowGlyph.dropdown =>
        Path()
          ..moveTo(0, 0)
          ..lineTo(5, 5)
          ..lineTo(10, 0),
      CashFlowGlyph.info =>
        Path()
          ..moveTo(8, 7)
          ..lineTo(8, 12)
          ..moveTo(8, 4)
          ..lineTo(8, 4.6)
          ..moveTo(16, 8)
          ..cubicTo(16, 12.418, 12.418, 16, 8, 16)
          ..cubicTo(3.582, 16, 0, 12.418, 0, 8)
          ..cubicTo(0, 3.582, 3.582, 0, 8, 0)
          ..cubicTo(12.418, 0, 16, 3.582, 16, 8)
          ..close(),
      CashFlowGlyph.warning =>
        Path()
          ..moveTo(9, 5)
          ..lineTo(9, 9)
          ..moveTo(9, 11)
          ..lineTo(9, 12)
          ..moveTo(9, 0)
          ..lineTo(18, 15)
          ..lineTo(0, 15)
          ..lineTo(9, 0)
          ..close(),
      CashFlowGlyph.cloud =>
        Path()
          ..moveTo(4.532, 12.165)
          ..cubicTo(2.322, 12.441, 0.308, 10.874, 0.032, 8.665)
          ..cubicTo(-0.245, 6.455, 1.322, 4.441, 3.532, 4.165)
          ..cubicTo(4.268, 1.873, 6.303, 0.243, 8.701, 0.025)
          ..cubicTo(11.098, -0.193, 13.394, 1.043, 14.532, 3.165)
          ..cubicTo(17.017, 2.888, 19.255, 4.679, 19.532, 7.165)
          ..cubicTo(19.808, 9.65, 18.017, 11.888, 15.532, 12.165)
          ..moveTo(6.532, 10.165)
          ..lineTo(8.532, 12.165)
          ..lineTo(12.532, 8.165),
      CashFlowGlyph.check =>
        Path()
          ..moveTo(0, 5)
          ..lineTo(5, 10)
          ..lineTo(14, 0),
      CashFlowGlyph.food =>
        Path()
          ..moveTo(0, 0)
          ..lineTo(0, 5)
          ..cubicTo(1.333, 7.667, 3, 7.667, 5, 5)
          ..lineTo(5, 0)
          ..moveTo(2.5, 0)
          ..lineTo(2.5, 16)
          ..moveTo(13, 0)
          ..cubicTo(9.667, 2, 8.333, 5, 9, 9)
          ..lineTo(13, 9)
          ..moveTo(13, 0)
          ..lineTo(13, 16),
      CashFlowGlyph.income =>
        Path()
          ..moveTo(10, 0)
          ..lineTo(0, 10)
          ..moveTo(0, 2)
          ..lineTo(0, 10)
          ..lineTo(8, 10),
      CashFlowGlyph.transfer =>
        Path()
          ..moveTo(0, 4)
          ..lineTo(15, 4)
          ..lineTo(11, 0)
          ..moveTo(16, 12)
          ..lineTo(1, 12)
          ..lineTo(5, 16),
      CashFlowGlyph.shopping =>
        Path()
          ..moveTo(5, 5)
          ..lineTo(5, 3)
          ..cubicTo(5, 1.343, 6.343, 0, 8, 0)
          ..cubicTo(9.657, 0, 11, 1.343, 11, 3)
          ..lineTo(11, 5)
          ..moveTo(1, 4)
          ..lineTo(15, 4)
          ..lineTo(16, 16)
          ..lineTo(0, 16)
          ..lineTo(1, 4)
          ..close(),
      CashFlowGlyph.transport =>
        Path()
          ..moveTo(0, 7)
          ..lineTo(14, 7)
          ..moveTo(2, 13)
          ..lineTo(2, 16)
          ..moveTo(12, 13)
          ..lineTo(12, 16)
          ..moveTo(3, 10)
          ..lineTo(4, 10)
          ..moveTo(10, 10)
          ..lineTo(11, 10)
          ..moveTo(0, 1)
          ..cubicTo(4.667, -0.333, 9.333, -0.333, 14, 1)
          ..lineTo(14, 13)
          ..lineTo(0, 13)
          ..lineTo(0, 1)
          ..close(),
      CashFlowGlyph.briefcase =>
        Path()
          ..moveTo(5, 3)
          ..lineTo(5, 0)
          ..lineTo(11, 0)
          ..lineTo(11, 3)
          ..moveTo(0, 7)
          ..cubicTo(5.333, 9.667, 10.667, 9.667, 16, 7)
          ..moveTo(0, 3)
          ..lineTo(16, 3)
          ..lineTo(16, 14)
          ..lineTo(0, 14)
          ..lineTo(0, 3)
          ..close(),
      CashFlowGlyph.bank =>
        Path()
          ..moveTo(0, 4)
          ..lineTo(16, 4)
          ..moveTo(3, 8)
          ..lineTo(7, 8)
          ..moveTo(0, 0)
          ..lineTo(16, 0)
          ..lineTo(16, 12)
          ..lineTo(0, 12)
          ..lineTo(0, 0)
          ..close(),
      CashFlowGlyph.wallet =>
        Path()
          ..moveTo(1, 3)
          ..lineTo(12, 0)
          ..lineTo(12, 3)
          ..moveTo(16, 7)
          ..lineTo(11, 7)
          ..lineTo(11, 11)
          ..lineTo(16, 11)
          ..moveTo(0, 3)
          ..lineTo(16, 3)
          ..lineTo(16, 15)
          ..lineTo(0, 15)
          ..lineTo(0, 3)
          ..close(),
      CashFlowGlyph.cash =>
        Path()
          ..moveTo(0, 0)
          ..lineTo(16, 0)
          ..lineTo(16, 9)
          ..lineTo(0, 9)
          ..lineTo(0, 0)
          ..close()
          ..moveTo(10, 4.5)
          ..cubicTo(10, 5.605, 9.105, 6.5, 8, 6.5)
          ..cubicTo(6.895, 6.5, 6, 5.605, 6, 4.5)
          ..cubicTo(6, 3.395, 6.895, 2.5, 8, 2.5)
          ..cubicTo(9.105, 2.5, 10, 3.395, 10, 4.5)
          ..close(),
      CashFlowGlyph.eye =>
        Path()
          ..moveTo(0, 6)
          ..cubicTo(6, -2, 12, -2, 18, 6)
          ..cubicTo(12, 14, 6, 14, 0, 6)
          ..close()
          ..moveTo(11.5, 6)
          ..cubicTo(11.5, 7.381, 10.381, 8.5, 9, 8.5)
          ..cubicTo(7.619, 8.5, 6.5, 7.381, 6.5, 6)
          ..cubicTo(6.5, 4.619, 7.619, 3.5, 9, 3.5)
          ..cubicTo(10.381, 3.5, 11.5, 4.619, 11.5, 6)
          ..close(),
      CashFlowGlyph.expense =>
        Path()
          ..moveTo(0, 10)
          ..lineTo(10, 0)
          ..moveTo(2, 0)
          ..lineTo(10, 0)
          ..lineTo(10, 8),
      CashFlowGlyph.back =>
        Path()
          ..moveTo(8, 0)
          ..lineTo(0, 8)
          ..lineTo(8, 16),
    };
    final bounds = path.getBounds();
    // Preserve each export's intrinsic optical size inside a 24-pixel icon box.
    final scale = size.shortestSide / 24;
    canvas.translate(
      (size.width - bounds.width * scale) / 2 - bounds.left * scale,
      (size.height - bounds.height * scale) / 2 - bounds.top * scale,
    );
    canvas.scale(scale);
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.65
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_GlyphPainter oldDelegate) =>
      glyph != oldDelegate.glyph || color != oldDelegate.color;
}
