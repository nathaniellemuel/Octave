import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

class OctaveLogo extends StatelessWidget {
  const OctaveLogo({super.key, this.size = 28});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      'assets/branding/octave.svg',
      width: size,
      height: size,
    );
  }
}
