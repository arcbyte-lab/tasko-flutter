import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasko/core/theme/app_colors.dart';
import 'package:tasko/core/theme/app_theme.dart';
import 'package:tasko/tasks/models.dart';
import 'package:tasko/tasks/widgets/task_badges.dart';
import 'package:tasko/widgets/back_pill.dart';
import 'package:tasko/widgets/chips.dart';
import 'package:tasko/widgets/loading.dart';
import 'package:tasko/widgets/round_button.dart';
import 'package:tasko/widgets/task_checkbox.dart';
import 'package:tasko/widgets/user_avatar.dart';

import '../fixture.dart';

/// v2-B5: every shared widget, for the cases it shows, in dark and light,
/// with the seed variants' people and tasks (rule 8).
void main() {
  final today = DateTime(2026, 10, 7, 10);
  final api = fixtureApi(today: today);

  Future<User> user(String slug) async => (await api.membersOf(
    (await api.myTabs()).firstWhere((t) => t.name == 'tasko-web'),
  )).map((m) => m.user).firstWhere((u) => u.id == api.idOf('users', slug));

  for (final (mode, theme, colors) in [
    ('dark', darkTheme, AppColors.dark),
    ('light', lightTheme, AppColors.light),
  ]) {
    Future<void> show(WidgetTester tester, Widget child) => tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          body: Center(child: SizedBox(width: 220, child: child)),
        ),
      ),
    );

    group(mode, () {
      testWidgets('every priority and status badge', (tester) async {
        await show(
          tester,
          Wrap(
            children: [
              for (final p in Priority.values) PriorityBadge(p),
              for (final s in TaskStatus.values) StatusBadge(s),
            ],
          ),
        );
        for (final p in Priority.values) {
          expect(find.text(PriorityBadge.label(p)), findsOneWidget);
        }
        expect(
          find.byType(StatusBadge),
          findsNWidgets(TaskStatus.values.length),
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('badge fills follow the pen file', (tester) async {
        await show(
          tester,
          const Wrap(
            children: [
              PriorityBadge(Priority.medium),
              StatusBadge(TaskStatus.review),
            ],
          ),
        );
        Color? fill(String label) =>
            (tester
                        .widget<Container>(
                          find
                              .ancestor(
                                of: find.text(label),
                                matching: find.byType(Container),
                              )
                              .first,
                        )
                        .decoration!
                    as BoxDecoration)
                .color;
        final dark = mode == 'dark';
        expect(fill('Medium'), Color(dark ? 0x26F59E0B : 0x80FFFBEB));
        expect(fill('Under Review'), Color(dark ? 0x26F97316 : 0x80FFF7ED));
      });

      testWidgets('avatars: me, someone, nobody, a long name', (tester) async {
        final mira = await user('mira');
        final ana = await user('ana');
        final rangga = await user('rangga');
        await show(
          tester,
          Row(
            children: [
              UserAvatar(mira, mine: true, key: const Key('me')),
              UserAvatar(ana, key: const Key('ana')),
              const UserAvatar(null, key: Key('nobody')),
              UserAvatar(rangga, key: const Key('rangga')),
            ],
          ),
        );
        Color fill(String key) =>
            ((tester.widget<Container>(
                      find.descendant(
                        of: find.byKey(Key(key)),
                        matching: find.byType(Container),
                      ),
                    )).decoration!
                    as BoxDecoration)
                .color!;
        expect(fill('me'), colors.actionPrimary);
        expect(fill('ana'), colors.iconDefault);
        expect(fill('nobody'), colors.surfaceRaised);
        expect(find.text('M'), findsOneWidget);
        expect(find.text('R'), findsOneWidget);
        expect(find.byIcon(Icons.person_outline), findsOneWidget);
      });

      testWidgets('the checkbox in each task status', (tester) async {
        var ticked = 0;
        await show(
          tester,
          Column(
            children: [
              for (final slug in [
                'web-waiting',
                'web-in-progress',
                'web-review',
                'web-done',
              ])
                TaskCheckbox(
                  key: Key(slug),
                  status: api.taskOf(slug).status,
                  label: api.taskOf(slug).name,
                  onTap: () => ticked++,
                ),
              const TaskCheckbox(
                key: Key('needs-proof'),
                status: TaskStatus.waiting,
                label: 'needs proof',
                onTap: null,
              ),
            ],
          ),
        );
        Checkbox box(String key) => tester.widget<Checkbox>(
          find.descendant(
            of: find.byKey(Key(key)),
            matching: find.byType(Checkbox),
          ),
        );
        expect(box('web-waiting').value, isFalse);
        expect(box('web-done').value, isTrue);
        expect(box('web-review').value, isNull); // waits on the reviewer
        expect(box('web-review').onChanged, isNull);
        expect(box('needs-proof').onChanged, isNull);
        await tester.tap(find.byKey(const Key('web-waiting')));
        expect(ticked, 1);
      });

      testWidgets('a chip with a long label stays on one line', (tester) async {
        final rangga = await user('rangga');
        await show(
          tester,
          Wrap(
            children: [
              MetaChip(leading: UserAvatar(rangga), label: rangga.name),
              SheetChip(icon: Icons.flag_outlined, label: 'High', onTap: () {}),
            ],
          ),
        );
        expect(tester.takeException(), isNull);
        expect(find.text(rangga.name), findsOneWidget);
      });

      testWidgets('the round button, back pill, skeleton and retry', (
        tester,
      ) async {
        var taps = 0;
        await show(
          tester,
          Column(
            children: [
              RoundButton(
                icon: Icons.edit_outlined,
                tooltip: 'Edit',
                onTap: () => taps++,
              ),
              const RoundButton(
                icon: Icons.more_horiz,
                tooltip: 'More',
                onTap: null,
              ),
              BackPill(() => taps++, label: 'MY WORKBENCH'),
              const SkeletonBox(width: 120, height: 14),
              RetryBanner(message: "Couldn't load", onRetry: () => taps++),
            ],
          ),
        );
        await tester.tap(find.byTooltip('Edit'));
        await tester.tap(find.byTooltip('More'));
        await tester.tap(find.text('MY WORKBENCH'));
        await tester.tap(find.text('Retry'));
        expect(taps, 3);
        final disabled = tester.widget<Icon>(find.byIcon(Icons.more_horiz));
        expect(disabled.color, colors.textDisabled);
        expect(find.byType(SkeletonBox), findsOneWidget);
      });
    });
  }
}
