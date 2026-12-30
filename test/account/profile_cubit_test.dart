import 'package:flutter_test/flutter_test.dart';
import 'package:tasko/account/profile_cubit.dart';
import 'package:tasko/tasks/fixture_tasks_api.dart';
import 'package:tasko/tasks/http_tasks_api.dart' show ApiException;
import 'package:tasko/tasks/models.dart';

import '../fixture.dart';

/// A server that refuses with [status].
class _Refusing extends FixtureTasksApi {
  _Refusing(this.status)
    : super.fromJson(fixtureJson(), today: DateTime(2026, 10, 7));

  final int status;

  @override
  Future<User> rename(String name) async => throw ApiException(status, 'no');
}

/// Answers each call for a code with the next of [answers]: null is yes.
class _Codes extends FixtureTasksApi {
  _Codes(this.answers)
    : super.fromJson(fixtureJson(), today: DateTime(2026, 10, 7));

  final List<ApiException?> answers;

  @override
  Future<void> sendEmailCode(String email) async {
    if (answers.removeAt(0) case final e?) throw e;
    return super.sendEmailCode(email);
  }
}

/// v2-B12, v2-B45: saving the profile; a new email needs its code (0045).
void main() {
  late FixtureTasksApi api;
  late ProfileCubit cubit;
  User? saved;

  ProfileCubit cubitOn(FixtureTasksApi a, User me) =>
      ProfileCubit(a, me, onSaved: (u) => saved = u);

  setUp(() async {
    saved = null;
    api = fixtureApi(today: DateTime(2026, 10, 7));
    cubit = cubitOn(api, await api.me());
  });

  test('loads the name and email; Save is off until something changes', () {
    expect(cubit.state.name, 'Mira');
    expect(cubit.state.email, 'mira@arcbyte.dev');
    expect(cubit.state.canSave, isFalse);
    cubit.nameChanged('Mira ');
    expect(cubit.state.canSave, isFalse, reason: 'trimmed, it is the same');
    cubit.nameChanged('Mira L');
    expect(cubit.state.canSave, isTrue);
  });

  test('Save is off for an empty name or a bad email', () {
    cubit.nameChanged('   ');
    expect(cubit.state.canSave, isFalse);
    cubit.nameChanged('Mira L');
    cubit.emailChanged('not-an-email');
    expect(cubit.state.canSave, isFalse);
  });

  test('a new name is saved, and handed on', () async {
    cubit.nameChanged('  Mira Lestari ');
    await cubit.save();
    expect(saved?.name, 'Mira Lestari');
    expect((await api.me()).name, 'Mira Lestari');
    expect(cubit.state.canSave, isFalse, reason: 'saved is the new loaded');
  });

  Future<ProfileCubit> waiting([List<ApiException?>? answers]) async {
    final c = cubitOn(_Codes(answers ?? [null]), await api.me())
      ..nameChanged('Mira L')
      ..emailChanged(' mira.l@arcbyte.dev ');
    addTearDown(c.close);
    await c.save();
    return c;
  }

  test('a new email waits for its code; nothing is saved until then', () async {
    final c = await waiting();
    expect(c.state.code?.resendIn, 60);
    expect(c.state.saving, isFalse);
    expect(saved, isNull);

    await c.verify(' 481923 ');
    expect(c.state.code, isNull);
    expect(saved?.email, 'mira.l@arcbyte.dev');
    expect(saved?.name, 'Mira L');
  });

  test('a wrong code stays, until typing again', () async {
    final c = await waiting();
    await c.verify('000000');
    expect(c.state.code?.error, 'Incorrect code');
    expect(c.state.code?.wrong, isTrue);
    c.codeEdited();
    expect(c.state.code?.error, isNull);
    expect(c.state.code?.resendIn, 60);
    expect(saved, isNull);
  });

  test('Cancel on the code keeps what was typed', () async {
    final c = await waiting();
    c.closeCode();
    expect(c.state.code, isNull);
    expect(c.state.email, ' mira.l@arcbyte.dev ');
    expect(c.state.canSave, isTrue);
  });

  const tooSoon = ApiException(
    429,
    'You can ask for a new code in 42 seconds.',
  );

  test(
    'the same address again within the minute: the code already sent',
    () async {
      final c = await waiting([null, tooSoon]);
      c.closeCode();
      await c.save();
      expect(c.state.code?.resendIn, 42);
    },
  );

  test('another address within the minute has to wait', () async {
    final c = await waiting([null, tooSoon]);
    c
      ..closeCode()
      ..emailChanged('other@arcbyte.dev');
    await c.save();
    expect(c.state.code, isNull);
    expect(c.state.failure, tooSoon.message);
  });

  test('the server’s reasons for not sending are passed on', () async {
    const down = ApiException(503, "Couldn't send the code. Try again.");
    expect((await waiting([down])).state.failure, down.message);
    const odd = ApiException(500, 'Internal Server Error');
    expect((await waiting([odd])).state.failure, "Couldn't save your profile");
  });

  test('the same email in another case is no change', () {
    cubit.emailChanged('Mira@Arcbyte.dev');
    expect(cubit.state.canSave, isFalse);
  });

  test('a taken email shows under the field, until it is edited', () async {
    cubit.emailChanged('ANA@arcbyte.dev');
    await cubit.save();
    expect(cubit.state.emailError, 'That email is already in use');
    expect(cubit.state.failure, isNull);
    expect(cubit.state.saving, isFalse);
    cubit.emailChanged('ana2@arcbyte.dev');
    expect(cubit.state.emailError, isNull);
  });

  test('another failure keeps the form, for the page to toast', () async {
    final c = cubitOn(_Refusing(500), await api.me())..nameChanged('Mira L');
    await c.save();
    expect(c.state.failure, "Couldn't save your profile");
    expect(c.state.name, 'Mira L');
    expect(saved, isNull);
  });

  test('Cancel drops the changes', () {
    cubit
      ..nameChanged('Someone')
      ..emailChanged('x@y.z')
      ..cancel();
    expect(cubit.state.name, 'Mira');
    expect(cubit.state.email, 'mira@arcbyte.dev');
  });
}
