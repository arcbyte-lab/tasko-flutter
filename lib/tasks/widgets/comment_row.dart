import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../models.dart';
import 'comment_files.dart';

/// The v2 comment row (frames `discussion ! conversation`, and task detail
/// from B48): a small slate initial, the name and time, then the text. No
/// bubbles; the viewer's own rows say "You".
class CommentRow extends StatelessWidget {
  const CommentRow(
    this.comment, {
    super.key,
    required this.mine,
    required this.onOpenImage,
  });

  final Comment comment;
  final bool mine;
  final OpenImage onOpenImage;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final at = comment.createdAt;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: c.tintSlateBg,
            shape: BoxShape.circle,
          ),
          child: Text(
            comment.author.name.characters.first.toUpperCase(),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: c.tintSlateText,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  // A long name ("Rangga Aditya…") is cut, not the row.
                  Flexible(
                    child: Text(
                      mine ? 'You' : comment.author.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: c.textDefault,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${at.hour.toString().padLeft(2, '0')}:'
                    '${at.minute.toString().padLeft(2, '0')}',
                    style: TextStyle(fontSize: 12, color: c.textSubtle),
                  ),
                ],
              ),
              if (comment.body.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  comment.body,
                  style: TextStyle(fontSize: 15, color: c.textDefault),
                ),
              ],
              if (comment.files.isNotEmpty) ...[
                const SizedBox(height: 10),
                CommentFiles(comment.files, onOpenImage: onOpenImage),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
