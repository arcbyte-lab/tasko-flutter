import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasko/core/theme/app_colors.dart';
import 'package:tasko/core/theme/app_theme.dart';
import 'package:tasko/tasks/fixture_tasks_api.dart';
import 'package:tasko/tasks/models.dart';
import 'package:tasko/tasks/screens/project_sheets.dart';
import 'package:tasko/tasks/task_rules.dart';
import 'package:tasko/tasks/widgets/pickers.dart';
import 'package:tasko/tasks/widgets/team_widgets.dart';

import '../fixture.dart';

/// v2-B19: the create, edit and team sheets as drawn, every variant in dark
/// and light, on the fixture's brand-refresh (Ana owner, Citra PIC, Budi
/// member, Dimas viewer).
void main() {
  final today = DateTime(2026, 10, 7);
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  for (final (mode, theme, colors) in [
    ('dark', darkTheme, AppColors.dark),
    ('light', lightTheme, AppColors.light),
  ]) {
    group(mode, () {
      late FixtureTasksApi api;
      Object? result;

      /// A page with one button that opens [open].
      Future<void> open(
        WidgetTester tester,
        String viewer,
        Future<Object?> Function(BuildContext) open,
      ) async {
        tester.view.physicalSize = const Size(426 * 3, 930 * 3);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        api = fixtureApi(today: today, viewer: viewer);
        result = null;
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () async => result = await open(context),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
      }

      Future<TaskTab> brand() async =>
          (await api.myTabs()).firstWhere((t) => t.name == 'brand-refresh');

      Finder action(String label) => find.widgetWithText(FilledButton, label);
      bool on(WidgetTester tester, String label) =>
          tester.widget<FilledButton>(action(label)).onPressed != null;

      group('create', () {
        Future<void> openCreate(WidgetTester tester, [String viewer = 'ana']) =>
            open(tester, viewer, (context) async {
              final division = (await api.myTabs()).firstWhere(
                (t) => t.kind == TabKind.division,
              );
              if (!context.mounted) return null;
              return showCreateProjectSheet(
                context,
                api: api,
                division: division,
                me: await api.me(),
                today: today,
              );
            });

        testWidgets('empty: the hints, Done off', (tester) async {
          await openCreate(tester);
          expect(find.text('New project'), findsOneWidget);
          expect(find.text('Add description'), findsOneWidget);
          expect(on(tester, 'Done'), isFalse);
          expect(find.byTooltip('Due date'), findsOneWidget);
          expect(find.byTooltip('Members'), findsOneWidget);
        });

        testWidgets('the due date has no Time row; picked shows', (
          tester,
        ) async {
          await openCreate(tester);
          await tester.tap(find.byTooltip('Due date'));
          await tester.pumpAndSettle();
          expect(find.text('DUE DATE'), findsOneWidget);
          expect(find.text('Time'), findsNothing);
          await tester.tap(find.bySemanticsLabel('Due 20'));
          await tester.tap(find.text('Done').last);
          await tester.pumpAndSettle();
          expect(find.text('Due Oct 20'), findsOneWidget);
        });

        testWidgets(
          'members: Me locked as Owner; a pick lights, roles without Owner',
          (tester) async {
            await openCreate(tester);
            await tester.tap(find.byTooltip('Members'));
            await tester.pumpAndSettle();
            expect(find.text('MEMBERS'), findsOneWidget);
            expect(find.text('Owner'), findsOneWidget);
            expect(find.byIcon(Icons.lock_outline), findsOneWidget);
            await tester.tap(find.text('Gita'));
            await tester.pumpAndSettle();
            expect(find.byIcon(Icons.check), findsOneWidget);
            await tester.tap(find.text('Member'));
            await tester.pumpAndSettle();
            expect(find.text('PIC'), findsOneWidget);
            expect(find.text('Viewer'), findsNothing);
            expect(
              find.text('Hands over ownership. You become Member.'),
              findsNothing,
            );
            await tester.tap(find.text('PIC'));
            await tester.pumpAndSettle();
            await tester.tap(find.text('Done').last);
            await tester.pumpAndSettle();
            expect(find.text('1 member'), findsOneWidget);
          },
        );

        testWidgets('filled, then Done creates it with its member', (
          tester,
        ) async {
          await openCreate(tester);
          await tester.enterText(
            find.byKey(const Key('project-name')),
            'Launch',
          );
          await tester.pump();
          expect(on(tester, 'Done'), isTrue);
          await tester.tap(find.byTooltip('Members'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Gita'));
          await tester.tap(find.text('Done').last);
          await tester.pumpAndSettle();
          await tester.tap(action('Done'));
          await tester.pumpAndSettle();
          final tab = result! as TaskTab;
          expect(tab.name, 'Launch');
          final members = await api.membersOf(tab);
          expect(members.map((m) => (m.user.name, m.role)), [
            ('Ana', 'owner'),
            ('Gita', 'member'),
          ]);
        });

        testWidgets('a long name wraps without overflow', (tester) async {
          await openCreate(tester);
          await tester.enterText(
            find.byKey(const Key('project-name')),
            'A very long project name for the 2027 brand relaunch across every market',
          );
          await tester.pump();
          expect(tester.takeException(), isNull);
        });

        testWidgets('a refusal toasts and keeps the sheet', (tester) async {
          await openCreate(tester, 'mira');
          await tester.enterText(find.byKey(const Key('project-name')), 'Mine');
          await tester.pump();
          await tester.tap(action('Done'));
          await tester.pump();
          expect(find.text("Couldn't create the project"), findsOneWidget);
          expect(find.byType(CreateProjectForm), findsOneWidget);
          await tester.pump(const Duration(seconds: 5));
        });
      });

      group('edit', () {
        Future<void> openEdit(WidgetTester tester) =>
            open(tester, 'ana', (context) async {
              final b = await brand();
              final info = await api.projectInfo(b);
              if (!context.mounted) return null;
              return showEditProjectSheet(
                context,
                api: api,
                project: b,
                info: info,
                today: today,
                onTeam: () {},
              );
            });

        testWidgets('loaded: the label, the fields, Save off until a change', (
          tester,
        ) async {
          await openEdit(tester);
          expect(find.text('EDIT PROJECT'), findsOneWidget);
          expect(find.text('brand-refresh'), findsOneWidget);
          expect(
            find.text(
              'New logo, colours and landing page for the 2027 launch.',
            ),
            findsOneWidget,
          );
          expect(find.text('Due Oct 30 · 4 members'), findsOneWidget);
          expect(on(tester, 'Save'), isFalse);
          await tester.enterText(
            find.byKey(const Key('project-name')),
            'Brand 2027',
          );
          await tester.pump();
          expect(on(tester, 'Save'), isTrue);
          await tester.tap(action('Save'));
          await tester.pumpAndSettle();
          expect((result! as ProjectInfo).name, 'Brand 2027');
        });
      });

      group('team', () {
        Future<void> openTeam(WidgetTester tester, String viewer) =>
            open(tester, viewer, (context) async {
              final b = await brand();
              final me = await api.me();
              if (!context.mounted) return null;
              return showTeamSheet(context, api: api, project: b, meId: me.id);
            });

        testWidgets(
          'as owner: the count, Add member, the locked row, Done only',
          (tester) async {
            await openTeam(tester, 'ana');
            expect(find.text('BRAND-REFRESH TEAM · 4'), findsOneWidget);
            expect(find.text('Add member'), findsOneWidget);
            expect(find.text('Me'), findsOneWidget);
            expect(find.byIcon(Icons.lock_outline), findsOneWidget);
            expect(find.text('tech'), findsNWidgets(4));
            expect(find.text('Leave project'), findsNothing);
            // Every row but the owner's can be changed.
            expect(find.byIcon(Icons.expand_more), findsNWidgets(3));
          },
        );

        testWidgets('the role menu: Owner with its hint, Remove in red', (
          tester,
        ) async {
          await openTeam(tester, 'ana');
          await tester.tap(find.text('Member'));
          await tester.pumpAndSettle();
          expect(
            find.text('Hands over ownership. You become Member.'),
            findsOneWidget,
          );
          final remove = tester.widget<Text>(find.text('Remove'));
          expect(remove.style!.color, colors.tintRedText);
          expect(find.text('Viewer'), findsOneWidget); // Dimas, still one
        });

        testWidgets('picking Owner hands it over: Ana becomes Member', (
          tester,
        ) async {
          await openTeam(tester, 'ana');
          await tester.tap(find.text('PIC'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Owner').last);
          await tester.pumpAndSettle();
          final rows = {
            for (final m in (await api.membersOf(await brand())))
              m.user.name: m.role,
          };
          expect(rows['Citra'], 'owner');
          expect(rows['Ana'], 'member');
          expect(find.text('Add member'), findsNothing);
          expect(find.text('Leave project'), findsOneWidget);
        });

        testWidgets('as a plain member: no Add, no menus, Leave project', (
          tester,
        ) async {
          await openTeam(tester, 'budi');
          expect(find.text('Add member'), findsNothing);
          expect(find.byIcon(Icons.expand_more), findsNothing);
          await tester.tap(find.text('Leave project'));
          await tester.pumpAndSettle();
          // It asks first (rules.md).
          expect(find.text('Leave “brand-refresh”?'), findsOneWidget);
          await tester.tap(find.text('Cancel'));
          await tester.pumpAndSettle();
          expect(find.byType(TeamSheet), findsOneWidget);
          await tester.tap(find.text('Leave project'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Leave project').last);
          await tester.pumpAndSettle();
          expect(result, TeamResult.left);
          expect(
            (await api.myTabs()).map((t) => t.name),
            isNot(contains('brand-refresh')),
          );
        });

        testWidgets('removing someone asks first', (tester) async {
          await openTeam(tester, 'ana');
          Future<void> remove(String answer) async {
            await tester.tap(find.text('Member'));
            await tester.pumpAndSettle();
            await tester.tap(find.text('Remove'));
            await tester.pumpAndSettle();
            expect(
              find.text('Remove Budi from “brand-refresh”?'),
              findsOneWidget,
            );
            await tester.tap(find.widgetWithText(FilledButton, answer));
            await tester.pumpAndSettle();
          }

          await remove('Cancel');
          expect(find.text('BRAND-REFRESH TEAM · 4'), findsOneWidget);
          await remove('Remove');
          expect(find.text('BRAND-REFRESH TEAM · 3'), findsOneWidget);
        });

        testWidgets('add member: search, emails, the pick joins as PIC', (
          tester,
        ) async {
          await openTeam(tester, 'ana');
          await tester.tap(find.text('Add member'));
          await tester.pumpAndSettle();
          expect(find.byType(UserSearchPicker), findsOneWidget);
          expect(find.text('ADD MEMBER'), findsOneWidget);
          expect(find.text('gita@arcbyte.dev'), findsOneWidget);
          await tester.tap(find.text('Gita'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Member').last);
          await tester.pumpAndSettle();
          await tester.tap(find.text('PIC').last);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Done').last);
          await tester.pumpAndSettle();
          expect(find.text('BRAND-REFRESH TEAM · 5'), findsOneWidget);
          final gita = (await api.membersOf(
            await brand(),
          )).firstWhere((m) => m.user.name == 'Gita');
          expect(gita.role, 'person-in-charge');
        });
      });
    });
  }

  test('the role pill reads as the frames write it', () {
    expect(
      ['owner', 'person-in-charge', 'member', 'viewer'].map(projectRoleLabel),
      ['Owner', 'PIC', 'Member', 'Viewer'],
    );
    expect(canLeaveTeam('owner'), isFalse);
  });
}
