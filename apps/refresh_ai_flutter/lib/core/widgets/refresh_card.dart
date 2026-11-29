import 'package:material_ui/material_ui.dart';
import 'package:refresh_ai_flutter/theme/app_colors.dart';
import 'package:refresh_ai_flutter/theme/app_spacing.dart';

class RefreshSurfaceCard extends StatelessWidget {
  const RefreshSurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.s16),
    this.borderColor,
    this.backgroundColor,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;
  final Color? backgroundColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = RefreshAiPalette.of(context);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
      side: BorderSide(
        color: borderColor ?? palette.borderHairline,
        width: AppSpacing.borderWidth,
      ),
    );

    final inner = Padding(padding: padding, child: child);

    return Material(
      color: backgroundColor ?? palette.surfacePrimary,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? inner
          : InkWell(
              onTap: onTap,
              customBorder: shape,
              child: inner,
            ),
    );
  }
}
