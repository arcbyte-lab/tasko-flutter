import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasko/core/theme/app_colors.dart';

/// A token's values by mode; none for the palette, which has one.
Map<String, dynamic> _modes(Map<String, dynamic> node) {
  final modes = node[r'$extensions']?['ai.storyteller.figcraft']?['modes'];
  return modes is Map<String, dynamic> ? modes : const {};
}

/// v2-B4: `AppColors` equals FigCraft's variables, exported to
/// `fixtures/tokens.json` (FigCraft `variable.export`, format dtcg). When the
/// colour guide changes, export again; this test fails until then.
void main() {
  final json =
      jsonDecode(File('fixtures/tokens.json').readAsStringSync())
          as Map<String, dynamic>;

  /// `{token name: {mode: colour}}`; a single-mode collection gives its one
  /// value to both modes.
  Map<String, Map<String, Color>> exported() {
    final out = <String, Map<String, Color>>{};

    Color color(Map<String, dynamic> c) {
      final hex = int.parse((c['hex'] as String).substring(1), radix: 16);
      final alpha = ((c['alpha'] as num? ?? 1) * 255).round();
      return Color(alpha << 24 | hex);
    }

    /// A value, or a link to one: `{palette.red.500}`, or another token such
    /// as `{tasko.tint.amber.bg}`, which has its own value for each [mode].
    Color resolve(Object v, String mode) {
      if (v is String) {
        Object? node = json;
        for (final part in v.substring(1, v.length - 1).split('.')) {
          node = (node as Map<String, dynamic>)[part];
        }
        final to = node as Map<String, dynamic>;
        return resolve((_modes(to)[mode] ?? to[r'$value']) as Object, mode);
      }
      return color(v as Map<String, dynamic>);
    }

    void walk(Map<String, dynamic> group, String path) {
      for (final MapEntry(:key, :value) in group.entries) {
        if (key.startsWith(r'$')) continue;
        final node = value as Map<String, dynamic>;
        final name = path.isEmpty ? key : '$path/$key';
        if (node[r'$type'] != 'color') {
          if (!node.containsKey(r'$value')) walk(node, name);
          continue;
        }
        out[name] = {
          for (final m in ['dark', 'light'])
            m: resolve((_modes(node)[m] ?? node[r'$value']) as Object, m),
        };
      }
    }

    walk(json['tasko'] as Map<String, dynamic>, '');
    final brand = (json['palette'] as Map<String, dynamic>)['brand'];
    walk({'brand': brand}, '');
    return out;
  }

  test('every FigCraft token is in AppColors, and the other way round', () {
    expect(AppColors.dark.tokens.keys.toSet(), exported().keys.toSet());
  });

  for (final (mode, colors) in [
    ('dark', AppColors.dark),
    ('light', AppColors.light),
  ]) {
    test('$mode: every token has FigCraft’s value', () {
      final figcraft = exported();
      for (final MapEntry(:key, :value) in colors.tokens.entries) {
        expect(
          value.toARGB32(),
          figcraft[key]![mode]!.toARGB32(),
          reason: '$mode $key',
        );
      }
    });
  }
}
