import 'package:flutter/material.dart';

import '../../core/file_access.dart';
import '../../core/theme/app_colors.dart';
import '../models.dart';
import '../screens/media_screen.dart' show FileCell, imagesIn, openOutside;

/// Opens the viewer over [images] at the tapped one (0026).
typedef OpenImage = void Function(List<MediaFile> images, int index);

/// A comment's files under its text (frame `discussion !
/// conversation-images`): images three across, then documents as Media's
/// tiles, two across. The viewer swipes through this comment's images only.
class CommentFiles extends StatelessWidget {
  const CommentFiles(this.files, {super.key, required this.onOpenImage});

  final List<MediaFile> files;
  final OpenImage onOpenImage;

  static const _gap = 6.0;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final images = imagesIn(files);
    final others = [
      for (final f in files)
        if (f.type != MediaType.image) f,
    ];
    return LayoutBuilder(
      builder: (context, box) {
        // Rounded down, so three always fit on a row.
        final side = ((box.maxWidth - 2 * _gap) / 3).floorToDouble();
        final half = ((box.maxWidth - 2 * _gap) / 2).floorToDouble();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            if (images.isNotEmpty)
              Wrap(
                spacing: _gap,
                runSpacing: _gap,
                children: [
                  for (final (i, f) in images.indexed)
                    Semantics(
                      container: true,
                      button: true,
                      label: f.name,
                      child: GestureDetector(
                        key: ValueKey('comment-image-${f.id}'),
                        onTap: () => onOpenImage(images, i),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            width: side,
                            height: side,
                            color: c.surfaceRaised,
                            child: Image.network(
                              f.url,
                              headers: fileHeaders(f.url),
                              fit: BoxFit.cover,
                              // Decoded near the size shown: a thread can
                              // hold many.
                              cacheWidth:
                                  (side *
                                          MediaQuery.devicePixelRatioOf(
                                            context,
                                          ) *
                                          _widen(f))
                                      .round(),
                              errorBuilder: (_, _, _) => Icon(
                                Icons.broken_image_outlined,
                                color: c.iconDefault,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            if (others.isNotEmpty)
              Wrap(
                spacing: 2 * _gap,
                runSpacing: 12,
                children: [
                  for (final f in others)
                    SizedBox(
                      width: half,
                      child: FileCell(f, onTap: () => openOutside(context, f)),
                    ),
                ],
              ),
          ],
        );
      },
    );
  }

  /// A landscape image is cut to a square by its height, so it is decoded
  /// that much wider to stay sharp.
  static double _widen(MediaFile f) => switch ((f.width, f.height)) {
    (final w?, final h?) when h > 0 && w > h => (w / h).clamp(1, 4).toDouble(),
    _ => 1,
  };
}
