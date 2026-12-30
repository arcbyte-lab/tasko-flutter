import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'theme/app_colors.dart';

/// How far a toast moves up to clear the nav bar, and the buttons over it.
const aboveNavBar = 43.0;
const aboveButtons = 99.0;

/// Over Home's MY WORKBENCH card.
const aboveWorkbench = 146.0;

/// A snackbar-looking message drawn above every route. A SnackBar from inside
/// a modal sheet lands on the Scaffold beneath the sheet, out of sight.
///
/// [error]: red, for something that didn't work. [up]: [aboveNavBar],
/// [aboveButtons] or [aboveWorkbench], where the page has them; the keyboard
/// covers those, but not what moves up with it ([withKeyboard]).
void showToast(
  BuildContext context,
  String text, {
  bool error = false,
  double up = 0,
  bool withKeyboard = false,
}) => showToastOn(
  Overlay.of(context, rootOverlay: true),
  text,
  error: error,
  up: up,
  withKeyboard: withKeyboard,
);

/// [showToast] on [overlay], for code with no context below it.
void showToastOn(
  OverlayState overlay,
  String text, {
  bool error = false,
  double up = 0,
  bool withKeyboard = false,
}) {
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (context) => Positioned(
      left: 16,
      right: 16,
      // Above the keyboard when it is open, else above the system's bar.
      bottom:
          16 +
          (MediaQuery.viewInsetsOf(context).bottom > 0 && !withKeyboard
              ? 0
              : up) +
          math.max(
            MediaQuery.viewPaddingOf(context).bottom,
            MediaQuery.viewInsetsOf(context).bottom,
          ),
      child: IgnorePointer(
        child: Builder(
          builder: (context) {
            final c = AppColors.of(context);
            return Semantics(
              liveRegion: true,
              child: Material(
                // The red is see-through, so it lies on the page's colour.
                color: error
                    ? Color.alphaBlend(c.tintRedBg, c.surfaceBase)
                    : c.surfaceRaised,
                elevation: 6,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(
                    color: error ? c.tintRedBorder : c.borderDefault,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    text,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0,
                      color: error ? c.tintRedText : c.textStrong,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ),
  );
  overlay.insert(entry);
  Timer(const Duration(seconds: 3), entry.remove);
}
