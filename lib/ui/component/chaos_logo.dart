import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

class ChaosLogo extends StatelessWidget {
  const ChaosLogo({required this.size, super.key});

  final double size;

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
        'assets/brand/chaos.svg',
        width: size,
        height: size,
        fit: BoxFit.contain,
        excludeFromSemantics: true,
      );
}
