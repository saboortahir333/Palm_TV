import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:palm_tv/core/constants/theme_extension.dart';

/// Maps white fills in [logo.svg] to black in light mode; keeps red "TV".
class _PalmLogoColorMapper extends ColorMapper {
  const _PalmLogoColorMapper(this.markColor);

  final Color markColor;

  @override
  Color substitute(
    String? id,
    String elementName,
    String attributeName,
    Color color,
  ) {
    // White / near-white brand mark → theme text color
    if (color.r > 0.9 && color.g > 0.9 && color.b > 0.9) {
      return markColor;
    }
    return color;
  }
}

class PalmLogo extends StatelessWidget {
  final double height;

  const PalmLogo({super.key, this.height = 56});

  @override
  Widget build(BuildContext context) {
    final markColor = context.isLight ? Colors.black : Colors.white;

    return SvgPicture.asset(
      'assets/images/logo.svg',
      height: height,
      fit: BoxFit.contain,
      colorMapper: _PalmLogoColorMapper(markColor),
    );
  }
}
