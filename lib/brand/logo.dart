// The brand's artwork (duckpage-brand/brands/famulus/logo), never re-typed: the mark where there is little room,
// the stacked lockup where the app introduces itself. The lockup has one file for ink and one for paper.
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

/// The tile with the pliers: landscape, 1.46:1. Give it its height.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.height = 24});

  final double height;

  @override
  Widget build(BuildContext context) =>
      SvgPicture.asset('assets/brand/mark.svg', height: height, semanticsLabel: 'Famulus');
}

/// The mark, the wordmark and the tagline. At least 96 px wide stacked, 120 px side by side.
class BrandLockup extends StatelessWidget {
  const BrandLockup({super.key, required this.width, this.stacked = false});

  final double width;
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final ground = Theme.of(context).brightness == Brightness.dark ? 'dark' : 'light';
    return SvgPicture.asset('assets/brand/logo${stacked ? '-stack' : ''}-$ground.svg', width: width, semanticsLabel: 'Famulus');
  }
}
