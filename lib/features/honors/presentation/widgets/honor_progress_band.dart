import 'package:flutter/material.dart';

import 'package:sacdia_app/core/theme/app_theme.dart';
import 'package:sacdia_app/features/honors/presentation/widgets/honor_badge_image.dart';

/// Header band of the honor screens: patch, category, name, an optional
/// [badge] and a meta line. It carries the identity of the honor only; where
/// the honor stands goes in the state panel on its bottom edge
/// (`HonorStatePanel`), one state at a time.
///
/// The patch never gets a ring: honor patches come in many shapes (oval,
/// round, triangle, star) and a circle around them reads poorly.
///
/// Paints [bandColor] edge to edge and always uses white text, so the caller
/// must pass a color that holds 4.5:1 against white (see `bandColorFor`).
/// [topInset] is the space the overlaid top bar occupies.
class HonorProgressBand extends StatelessWidget {
  const HonorProgressBand({
    super.key,
    required this.bandColor,
    required this.honorName,
    required this.metaLabel,
    required this.topInset,
    this.badge,
    this.categoryName,
    this.imageUrl,
    this.bottomPadding = 34,
  });

  final Color bandColor;
  final String honorName;
  final String? categoryName;
  final String? imageUrl;

  /// Status pill shown before the meta line (e.g. "Validada"). It brings its
  /// own background, so it holds contrast on any band color.
  final Widget? badge;

  /// Line under the name, e.g. "40% · Dentro de la app".
  final String metaLabel;

  final double topInset;

  /// Room left under the content for tabs that float over the band edge.
  final double bottomPadding;

  static const double _patchSize = 108;

  @override
  Widget build(BuildContext context) {
    final white90 = Colors.white.withValues(alpha: 0.9);
    final text = Theme.of(context).textTheme;
    final category = categoryName;

    return Container(
      key: const ValueKey('honor-progress-band'),
      width: double.infinity,
      color: bandColor,
      padding: EdgeInsets.fromLTRB(20, topInset + 4, 20, bottomPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ExcludeSemantics(
                child: HonorBadgeImage(
                  imageUrl: imageUrl,
                  width: _patchSize,
                  height: _patchSize,
                  fallbackColor: Colors.white,
                  fallbackBackgroundColor: Colors.white.withValues(alpha: 0.18),
                  fallbackBorderRadius:
                      BorderRadius.circular(AppTheme.radiusFull),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (category != null && category.isNotEmpty)
                      Text(
                        category,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodySmall?.copyWith(color: white90),
                      ),
                    const SizedBox(height: 2),
                    Text(
                      honorName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.headlineMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (badge != null) badge!,
                        Text(
                          metaLabel,
                          style: text.bodySmall?.copyWith(color: white90),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
