import 'package:flutter_test/flutter_test.dart';
import 'package:tasko/tasks/fixture_tasks_api.dart';
import 'package:tasko/tasks/home_cubit.dart';
import 'package:tasko/tasks/http_tasks_api.dart' show ApiException;
import 'package:tasko/tasks/members_cubit.dart';
import 'package:tasko/tasks/models.dart';
import 'package:tasko/tasks/task_rules.dart';

import '../fixture.dart';

/// v2-B18: the team sheet's rules (0010, 0023), on the fixture's
/// brand-refresh: Ana owner, Citra PIC, Budi member, Dimas viewer.
void main() {
  final today = DateTime(2026, 10, 7);

  Future<(FixtureTasksApi, MembersCubit, User)> team(String viewer) async {
    final api = fixtureApi(today: today, viewer: viewer);
    final brand = (await api.myTabs()).firstWhere(
      (t) => t.name == 'brand-refresh',
    );
    final cubit = MembersCubit(api, brand);
    await cubit.load();
    return (api, cubit, await api.me());
  }

  Map<String, String> roles(MembersCubit c) => {
    for (final m in c.state!) m.user.name: m.role,
  };
  Member who(MembersCubit c, String name) =>
      c.state!.firstWhere((m) => m.user.name == name);
  String? myRole(MembersCubit c, User me) =>
      c.state!.where((m) => m.user.id == me.id).firstOrNull?.role;

  test(
    'lists members with their division and role, the viewer first',
    () async {
      final (_, c, _) = await team('budi');
      expect(c.state!.first.user.name, 'Budi');
      expect(
        {for (final m in c.state!) m.user.name: (m.division, m.role)},
        {
          'Budi': ('tech', 'member'),
          'Ana': ('tech', 'owner'),
          'Citra': ('tech', 'person-in-charge'),
          'Dimas': ('tech', 'viewer'),
        },
      );
    },
  );

  test('the owner adds someone from another division, as Member', () async {
    final (api, c, _) = await team('ana');
    final indra = (await c.search('indra')).single;
    await c.add(Member(indra, 'member'));
    expect(who(c, 'Indra').role, 'member');
    expect(who(c, 'Indra').division, 'design');
    expect(api.addMember(c.tab, indra.id), throwsA(isA<ApiException>()));
  });

  test(
    'roles offered: the owner row is locked; only the owner offers Owner',
    () async {
      final (_, owner, ana) = await team('ana');
      expect(teamRolesFor(myRole(owner, ana), who(owner, 'Ana')), isEmpty);
      expect(teamRolesFor(myRole(owner, ana), who(owner, 'Budi')), [
        'owner',
        'person-in-charge',
        'member',
      ]);
      final (_, pic, citra) = await team('citra');
      expect(teamRolesFor(myRole(pic, citra), who(pic, 'Budi')), [
        'person-in-charge',
        'member',
      ]);
      expect(teamRolesFor(myRole(pic, citra), who(pic, 'Ana')), isEmpty);
      final (_, member, budi) = await team('budi');
      expect(teamRolesFor(myRole(member, budi), who(member, 'Dimas')), isEmpty);
    },
  );

  test('picking Owner hands it over: the old owner becomes Member', () async {
    final (_, c, ana) = await team('ana');
    await c.setRole(who(c, 'Citra'), 'owner');
    expect(roles(c), {
      'Ana': 'member',
      'Citra': 'owner',
      'Budi': 'member',
      'Dimas': 'viewer',
    });
    expect(roles(c).values.where((r) => r == 'owner'), hasLength(1));
    // Ana is a plain member now: nothing to change, and she may leave.
    expect(teamRolesFor(myRole(c, ana), who(c, 'Budi')), isEmpty);
    expect(canLeaveTeam(myRole(c, ana)), isTrue);
  });

  test("a PIC can't make an owner or touch the owner's row", () async {
    final (_, c, _) = await team('citra');
    await expectLater(
      c.setRole(who(c, 'Budi'), 'owner'),
      throwsA(isA<ApiException>()),
    );
    await expectLater(
      c.setRole(who(c, 'Ana'), 'member'),
      throwsA(isA<ApiException>()),
    );
    await expectLater(c.remove(who(c, 'Ana')), throwsA(isA<ApiException>()));
    await c.setRole(who(c, 'Budi'), 'viewer');
    expect(who(c, 'Budi').role, 'viewer');
  });

  test(
    'a manager removes a member; nobody removes themselves that way',
    () async {
      final (_, c, ana) = await team('ana');
      expect(canRemoveFromTeam('owner', who(c, 'Budi'), ana.id), isTrue);
      expect(canRemoveFromTeam('owner', who(c, 'Ana'), ana.id), isFalse);
      await c.remove(who(c, 'Budi'));
      expect(roles(c).keys, isNot(contains('Budi')));
    },
  );

  test('a member leaves, and the project leaves their Home', () async {
    final (api, c, budi) = await team('budi');
    final home = HomeCubit(api, now: () => today);
    await home.load();
    expect(canLeaveTeam(myRole(c, budi)), isTrue);
    await c.leave(who(c, 'Budi'));
    await home.reloadTabs();
    expect(
      home.state.tabs.map((t) => t.name),
      isNot(contains('brand-refresh')),
    );
  });

  test("the owner can't leave until they hand over", () async {
    final (_, c, ana) = await team('ana');
    expect(canLeaveTeam(myRole(c, ana)), isFalse);
    await expectLater(c.leave(who(c, 'Ana')), throwsA(isA<ApiException>()));
  });
}
