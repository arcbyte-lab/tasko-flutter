import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasko/account/edit_profile_page.dart';
import 'package:tasko/account/profile_cubit.dart';
import 'package:tasko/core/theme/app_theme.dart';
import 'package:tasko/shell/nav_bar.dart';
import 'package:tasko/tasks/fixture_tasks_api.dart';
import 'package:tasko/tasks/http_tasks_api.dart' show ApiException;
import 'package:tasko/tasks/models.dart';
import 'package:tasko/widgets/user_avatar.dart';

import '../fixture.dart';

/// Counts uploads; with [refuse], the server answers that status.
class _Photos extends FixtureTasksApi {
  _Photos({this.refuse})
    : super.fromJson(fixtureJson(), today: DateTime(2026, 10, 7));

  final int? refuse;
  int sent = 0;

  @override
  Future<User> uploadAvatar(List<int> bytes) async {
    sent++;
    if (refuse case final status?) {
      throw ApiException(status, 'The photo must be a JPG or PNG');
    }
    return super.uploadAvatar(bytes);
  }
}

/// v2-B13: the profile photo (0039).
void main() {
  const mira = User(id: 1, name: 'Mira');
  const withPhoto = User(
    id: 1,
    name: 'Mira',
    avatar: 'https://files.example/avatars/1.png',
  );

  /// A photo of [size] bytes, counting whether it was read.
  var reads = 0;
  PickedPhoto photo(int size) => (
    size: size,
    read: () async {
      reads++;
      return List.filled(size, 1);
    },
  );

  setUp(() => reads = 0);

  Future<void> pumpIn(WidgetTester tester, Widget child) => tester.pumpWidget(
    MaterialApp(
      theme: darkTheme,
      home: Scaffold(body: Center(child: child)),
    ),
  );

  group('UserAvatar and the nav bar', () {
    testWidgets('a photo replaces the initial', (tester) async {
      await pumpIn(tester, const UserAvatar(withPhoto, size: 32));
      expect(find.byType(Image), findsOneWidget);
    });

    testWidgets('without one the initial stays', (tester) async {
      await pumpIn(tester, const UserAvatar(mira, size: 32));
      expect(find.byType(Image), findsNothing);
      expect(find.text('M'), findsOneWidget);
    });

    testWidgets('the nav bar shows the viewer\'s photo, else the initial', (
      tester,
    ) async {
      Widget bar(String? photo) => NavBar(
        active: NavTab.home,
        initial: 'M',
        photo: photo,
        onSelect: (_) {},
      );
      await pumpIn(tester, bar(withPhoto.avatar));
      expect(find.byType(Image), findsOneWidget);
      await pumpIn(tester, bar(null));
      expect(find.byType(Image), findsNothing);
      expect(find.text('M'), findsOneWidget);
    });
  });

  group('ProfileCubit.changePhoto', () {
    test('uploads, keeps the typed form, and passes the user up', () async {
      final api = _Photos();
      User? changed;
      final c = ProfileCubit(
        api,
        await api.me(),
        onSaved: (_) {},
        onPhotoChanged: (u) => changed = u,
      )..nameChanged('Mira W');
      await c.changePhoto(photo(1200));
      expect(api.sent, 1);
      expect(c.state.user.avatar, isNotNull);
      expect(changed?.avatar, c.state.user.avatar);
      expect(c.state.name, 'Mira W');
      expect((await api.me()).avatar, c.state.user.avatar);
    });

    test('one over 5 MB is refused before it is read or sent', () async {
      final api = _Photos();
      final c = ProfileCubit(api, await api.me(), onSaved: (_) {});
      await c.changePhoto(photo(photoMaxBytes + 1));
      expect((reads, api.sent), (0, 0));
      expect(c.state.photoError, 'The photo must be 5 MB or less');
      expect(c.state.user.avatar, isNull);
    });
  });

  testWidgets('a failed upload shows a toast and keeps the old photo', (
    tester,
  ) async {
    final api = _Photos(refuse: 415);
    final cubit = ProfileCubit(api, withPhoto, onSaved: (_) {});
    await tester.pumpWidget(
      MaterialApp(
        theme: darkTheme,
        home: BlocProvider.value(
          value: cubit,
          child: EditProfilePage(
            role: 'Member @tech',
            onBack: () {},
            pickPhoto: () async => photo(800),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Change photo'));
    await tester.pump();
    await tester.pump();
    expect(api.sent, 1);
    expect(find.text('The photo must be a JPG or PNG'), findsOneWidget);
    expect(cubit.state.user.avatar, withPhoto.avatar);
    expect(find.text('Change photo'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5)); // the toast leaves
  });
}
