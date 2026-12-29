import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'theme/app_theme.dart';

/// A snackbar-looking message drawn above every route. A SnackBar from inside
/// a modal sheet lands on the Scaffold beneath the sheet, out of sight.
void showToast(BuildContext context, String text) =>
    showToastOn(Overlay.of(context, rootOverlay: true), text);

/// [showToast] on [overlay], for code with no context below it.
void showToastOn(OverlayState overlay, String text) {
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (context) => Positioned(
      left: 16,
      right: 16,
      // Above the keyboard when it is open, else above the system's bar.
      bottom:
          16 +
          math.max(
            MediaQuery.viewPaddingOf(context).bottom,
            MediaQuery.viewInsetsOf(context).bottom,
          ),
      child: IgnorePointer(
        child: Material(
          color: V1Colors.foreground,
          elevation: 6,
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Text(
              text,
              style: const TextStyle(fontSize: 15, color: Colors.white),
            ),
          ),
        ),
      ),
    ),
  );
  overlay.insert(entry);
  Timer(const Duration(seconds: 3), entry.remove);
}
