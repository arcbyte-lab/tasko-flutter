import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:tasko/tasks/fixture_tasks_api.dart';
import 'package:tasko/tasks/home_cubit.dart';
import 'package:tasko/tasks/tasks_api.dart';

/// The exported seed variants (Tasko-API `scripts/variants-sql.ts`): the same
/// cases and ids as staging. Read once per test run.
final _json = File('fixtures/variants.json').readAsStringSync();

/// The parsed fixture, fresh each call.
Map<String, dynamic> fixtureJson() => jsonDecode(_json) as Map<String, dynamic>;

/// A [FixtureTasksApi] for [viewer], with dates counted from [today].
FixtureTasksApi fixtureApi({required DateTime today, String viewer = 'mira'}) =>
    FixtureTasksApi.fromJson(
      jsonDecode(_json) as Map<String, dynamic>,
      today: today,
      viewer: viewer,
    );

/// One tab of the app shell, with what the app keeps above it.
Widget inShell(TasksApi api, DateTime today, Widget tab) =>
    RepositoryProvider<TasksApi>.value(
      value: api,
      child: BlocProvider(
        create: (_) => HomeCubit(api, now: () => today)..load(),
        child: tab,
      ),
    );
