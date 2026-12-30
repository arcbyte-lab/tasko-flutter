import 'package:flutter_test/flutter_test.dart';
import 'package:tasko/tasks/home_cubit.dart';
import 'package:tasko/tasks/members_cubit.dart';
import 'package:tasko/tasks/models.dart';
import 'package:tasko/tasks/tasks_api.dart';

void main() {
  final now = DateTime(2026, 10, 7, 10);
  const web = FakeTasksApi.taskoWeb; // Mira owns it
  const app = FakeTasksApi.taskoApp; // Mira is a plain member

  group('MembersCubit', () {
    late FakeTasksApi api;
    late MembersCubit cubit;
    setUp(() async {
      api = FakeTasksApi(today: now);
      cubit = MembersCubit(api, web);
      await cubit.load();
    });

    String? roleOf(int id) =>
        cubit.state!.where((m) => m.user.id == id).firstOrNull?.role;

    test('add, change a role, remove', () async {
      final gita = (await cubit.search('gita')).single;
      await cubit.add(Member(gita, 'member'));
      expect(roleOf(gita.id), 'member');

      final budi = cubit.state!.firstWhere((m) => m.user.id == 3);
      await cubit.setRole(budi, 'viewer');
      expect(roleOf(3), 'viewer');

      await cubit.remove(cubit.state!.firstWhere((m) => m.user.id == 3));
      expect(roleOf(3), isNull);
    });

    test('leaving takes the project off the viewer’s tabs', () async {
      final home = HomeCubit(api, now: () => now);
      await home.load();
      await home.selectTab(app);

      final mira = (await api.membersOf(app)).first;
      await MembersCubit(api, app).leave(mira);
      await home.reloadTabs();

      expect(home.state.tabs, isNot(contains(app)));
      expect(home.state.activeTab, home.state.homeTabs.first);
    });
  });
}
