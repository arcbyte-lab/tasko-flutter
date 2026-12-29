import 'package:flutter_bloc/flutter_bloc.dart';

/// For a cubit that waits for the server: its screen may be closed, or the
/// viewer signed out, before the answer comes. There is nothing left to show
/// it on then, and a plain [Cubit] throws.
mixin LateAnswers<S> on BlocBase<S> {
  @override
  void emit(S state) {
    if (!isClosed) super.emit(state);
  }
}
