import 'package:core_theme/core_theme.dart';
import 'package:flutter/material.dart';

/// [RowGroup]'s surface, rounded hairline border and inset separators, as a
/// sliver whose rows are built only as they scroll into view. Each row sits on
/// its own transparent [Material] so its ink shows above the card fill; the
/// first and last rows clip that ink to the card's rounded corners.
class SliverRowGroup extends StatelessWidget {
  const SliverRowGroup({
    required this.itemCount,
    required this.itemBuilder,
    this.separatorIndent = 68,
    super.key,
  });

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  /// Left inset of separators, as in [RowGroup].
  final double separatorIndent;

  @override
  Widget build(BuildContext context) {
    final c = SuiteColors.of(context);
    const corner = Radius.circular(AppSpacing.radiusLg);
    const radius = BorderRadius.all(corner);
    final last = itemCount - 1;
    return DecoratedSliver(
      decoration: ShapeDecoration(
        color: c.surface,
        shape: const RoundedRectangleBorder(borderRadius: radius),
      ),
      sliver: DecoratedSliver(
        // The border is drawn over the rows, as a [Material]'s is.
        position: DecorationPosition.foreground,
        decoration: ShapeDecoration(
          shape: _ClippedOutline(
            borderRadius: radius,
            side: BorderSide(color: c.hairline),
          ),
        ),
        sliver: SliverList.builder(
          itemCount: itemCount,
          itemBuilder: (context, i) {
            Widget row = Material(
              type: MaterialType.transparency,
              child: itemBuilder(context, i),
            );
            if (i == 0 || i == last) {
              row = ClipRRect(
                borderRadius: BorderRadius.vertical(
                  top: i == 0 ? corner : Radius.zero,
                  bottom: i == last ? corner : Radius.zero,
                ),
                child: row,
              );
            }
            if (i == 0) return row;
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Divider(height: 1, indent: separatorIndent, color: c.hairline),
                row,
              ],
            );
          },
        ),
      ),
    );
  }
}

/// A [RoundedRectangleBorder] whose stroke is clipped to the shape's outer
/// edge, as a [Material] with an anti-aliased clip paints its border — so the
/// rounded corners match [RowGroup] pixel for pixel.
class _ClippedOutline extends RoundedRectangleBorder {
  const _ClippedOutline({super.borderRadius, super.side});

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    canvas
      ..save()
      ..clipPath(getOuterPath(rect, textDirection: textDirection));
    super.paint(canvas, rect, textDirection: textDirection);
    canvas.restore();
  }
}
