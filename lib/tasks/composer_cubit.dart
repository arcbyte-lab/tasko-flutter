import 'package:flutter_bloc/flutter_bloc.dart';

import 'http_tasks_api.dart' show ApiException;
import 'models.dart';
import 'upload_rules.dart';

/// The files waiting to be sent, and whether a comment is on its way.
typedef ComposerState = ({List<PickedFile> files, bool sending});

/// A comment being written (v2-B35): up to ten files beside its text, which
/// the text field holds. A failed send keeps both, so nothing is typed or
/// picked twice.
class ComposerCubit extends Cubit<ComposerState> {
  ComposerCubit(this._send) : super((files: const [], sending: false));

  /// Adds the comment; throws when it did not go through.
  final Future<void> Function(String text, List<FileUpload> files) _send;

  /// The page may close while a comment is on its way.
  @override
  void emit(ComposerState state) {
    if (!isClosed) super.emit(state);
  }

  /// Keeps the picked files that can be sent. Answers why the first of the
  /// others can't, or null when all were kept.
  String? add(List<PickedFile> picked) {
    if (state.sending) return null;
    String? error;
    final files = [...state.files];
    for (final f in picked) {
      final refused = files.length == commentMaxFiles
          ? 'A comment takes $commentMaxFiles files at most'
          : commentFileError(f.name, f.size);
      if (refused == null) {
        files.add(f);
      } else {
        error ??= refused;
      }
    }
    emit((files: files, sending: false));
    return error;
  }

  void remove(PickedFile file) {
    if (state.sending) return;
    emit((
      files: [
        for (final f in state.files)
          if (!identical(f, file)) f,
      ],
      sending: false,
    ));
  }

  bool canSend(String text) =>
      !state.sending && (text.trim().isNotEmpty || state.files.isNotEmpty);

  /// Sends [text] with the files and clears them. Answers what went wrong,
  /// in words for the user, or null when it was sent.
  Future<String?> send(String text) async {
    if (!canSend(text)) return null;
    final files = state.files;
    emit((files: files, sending: true));
    final error = await _try(text.trim(), files);
    emit((files: error == null ? const [] : files, sending: false));
    return error;
  }

  Future<String?> _try(String text, List<PickedFile> files) async {
    final uploads = <FileUpload>[];
    for (final f in files) {
      try {
        final bytes = await f.read();
        // The phone may not have said how big it is.
        final refused = commentFileError(f.name, bytes.length);
        if (refused != null) return refused;
        uploads.add(FileUpload(name: f.name, bytes: bytes));
      } catch (_) {
        return "Couldn't read ${f.name}";
      }
    }
    try {
      await _send(text, uploads);
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (_) {
      return "Couldn't send. Check your connection and try again";
    }
  }
}
