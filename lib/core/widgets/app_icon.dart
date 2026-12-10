import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'app_icons.dart';
export 'app_icons.dart';

// Extends Icon to also support Flutter APIs whose icon slots require Icon,
// including the date/time picker entry-mode buttons. No font glyph is rendered.
class AppIcon extends Icon {
  const AppIcon(
    this.glyph, {
    super.key,
    super.size,
    super.color,
    super.semanticLabel,
    super.textDirection,
  }) : super(null);

  final AppIconData? glyph;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final extent = size ?? theme.size ?? 24;
    if (glyph == null) return SizedBox.square(dimension: extent);
    final tint =
        color ?? theme.color ?? Theme.of(context).colorScheme.onSurface;
    final opacity = theme.opacity ?? 1;
    Widget picture = SvgPicture.asset(
      glyph!.asset,
      width: extent,
      height: extent,
      colorFilter: ColorFilter.mode(
        tint.withValues(alpha: tint.a * opacity),
        BlendMode.srcIn,
      ),
      semanticsLabel: semanticLabel,
      excludeFromSemantics: semanticLabel == null,
    );
    if (glyph!.matchTextDirection &&
        (textDirection ?? Directionality.of(context)) == TextDirection.rtl) {
      picture = Transform.flip(flipX: true, child: picture);
    }
    return SizedBox.square(
      dimension: extent,
      child: Center(child: picture),
    );
  }
}
