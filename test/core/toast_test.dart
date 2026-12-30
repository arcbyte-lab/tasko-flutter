import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasko/core/theme/app_theme.dart';
import 'package:tasko/core/toast.dart';

void main() {
  testWidgets('a toast shows above the keyboard, and low without it', (
    tester,
  ) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(400, 800)
      ..viewPadding = const FakeViewPadding(bottom: 24);
    addTearDown(tester.view.reset);
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        theme: darkTheme,
        home: Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );
    double bottom() => tester
        .getRect(
          find.ancestor(of: find.text('Why'), matching: find.byType(Material)),
        )
        .bottom;

    showToast(context, 'Why');
    await tester.pump();
    expect(bottom(), 800 - 24 - 16);

    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pump();
    expect(bottom(), 800 - 300 - 16);

    await tester.pump(const Duration(seconds: 3)); // it goes by itself
    await tester.pump();
    expect(find.text('Why'), findsNothing);
  });
}
