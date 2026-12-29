import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../tasks/models.dart';

/// How someone else's avatar is filled. The viewer's is always solid blue.
enum AvatarTone {
  /// Everywhere but discussion: the nav bar's avatar, a white circle with a
  /// black initial in dark (inverted in light) (owner, 2026-12-03).
  plain,

  /// Discussion: one of the frame's fills, picked by user id, white text.
  colorful,
}

/// [photo] clipped to a circle of [size] over [fallback], which shows until
/// it loads and if it fails (an expired link, no network).
Widget photoCircle(String photo, double size, Widget fallback) => SizedBox(
  width: size,
  height: size,
  child: ClipOval(
    child: Image.network(
      photo,
      width: size,
      height: size,
      fit: BoxFit.cover,
      frameBuilder: (_, child, frame, sync) =>
          frame == null && !sync ? fallback : child,
      errorBuilder: (_, _, _) => fallback,
    ),
  ),
);

/// A person's initial in a circle (v2-B5): the viewer's is solid blue,
/// anyone else's follows [tone], and nobody's is a raised disc with a person
/// icon. A user with a photo shows it instead (v2-B13, 0039); while it
/// loads, or if it can't, the initial stays.
class UserAvatar extends StatelessWidget {
  const UserAvatar(
    this.user, {
    super.key,
    this.mine = false,
    this.size = 24,
    this.tone = AvatarTone.plain,
    this.label,
  });

  final User? user;
  final bool mine;
  final double size;
  final AvatarTone tone;

  /// The text the initial comes from, when it isn't the name ("Me").
  final String? label;

  // The discussion frame's fills; they sit under white text in both themes.
  static const _fills = [
    Color(0xFF059669),
    Color(0xFF7C3AED),
    Color(0xFFD97706),
    Color(0xFFDB2777),
    Color(0xFF0891B2),
  ];

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final u = user;
    final (Color fill, Color text) = mine
        ? (c.actionPrimary, c.textOnColor)
        : switch (tone) {
            AvatarTone.plain => (c.iconDefault, c.surfacePure),
            AvatarTone.colorful when u != null => (
              _fills[u.id % _fills.length],
              Colors.white,
            ),
            AvatarTone.colorful => (c.surfaceRaised, c.textMuted),
          };
    final initial = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: u == null ? c.surfaceRaised : fill,
      ),
      child: u == null
          ? Icon(Icons.person_outline, size: size * 0.58, color: c.textMuted)
          : Text(
              (label ?? u.name).characters.first.toUpperCase(),
              style: TextStyle(
                // Never under the frames' smallest, 10 (`Avatar/Small`).
                fontSize: math.max(10, size * 0.42),
                fontWeight: FontWeight.w600,
                color: text,
              ),
            ),
    );
    final photo = u?.avatar;
    return photo == null ? initial : photoCircle(photo, size, initial);
  }
}
