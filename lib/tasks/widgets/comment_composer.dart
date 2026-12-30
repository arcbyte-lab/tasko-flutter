import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/theme/app_colors.dart';
import '../../core/toast.dart';
import '../composer_cubit.dart';
import '../models.dart';
import '../upload_rules.dart';

/// Writing a comment (frame `discussion ! composer`), in a conversation and
/// in a task's own thread. The text stays until it has been sent, as a
/// comment with files takes seconds (v2-B35). The picked files wait in a row
/// above the field, each with a button to take it off (v2-B36).
class CommentComposer extends StatefulWidget {
  const CommentComposer({
    super.key,
    required this.onSend,
    this.pickFiles = pickFilesFromPhone,
  });

  /// Adds the comment; throws when it did not go through.
  final Future<void> Function(String text, List<FileUpload> files) onSend;

  /// The picked files, none when the user backs out. Tests stand in for the
  /// phone's picker here.
  final Future<List<PickedFile>> Function() pickFiles;

  @override
  State<CommentComposer> createState() => _CommentComposerState();
}

/// The phone's picker, photos and documents alike. The bytes are read only
/// when the comment is sent.
Future<List<PickedFile>> pickFilesFromPhone() async => [
  for (final f in await FilePicker.pickFiles())
    (name: f.name, size: f.lengthSync(), read: f.readAsBytes),
];

class _CommentComposerState extends State<CommentComposer> {
  late final _cubit = ComposerCubit(
    (text, files) => widget.onSend(text, files),
  );
  final _field = TextEditingController();

  @override
  void dispose() {
    _cubit.close();
    _field.dispose();
    super.dispose();
  }

  /// A toast this far up sits just over the composer.
  double get _top => (context.size?.height ?? 48) + 4;

  Future<void> _attach() async {
    final picked = await widget.pickFiles();
    if (!mounted) return;
    final error = _cubit.add(picked);
    if (error == null) return;
    showToast(context, error, error: true, up: _top, withKeyboard: true);
  }

  Future<void> _send() async {
    if (!_cubit.canSend(_field.text)) return;
    // Taken now: the page may be gone when the answer comes.
    final overlay = Overlay.of(context, rootOverlay: true);
    final up = _top;
    final error = await _cubit.send(_field.text);
    if (error != null) {
      if (!overlay.mounted) return;
      showToastOn(overlay, error, error: true, up: up, withKeyboard: true);
    } else if (mounted) {
      _field.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return BlocBuilder<ComposerCubit, ComposerState>(
      bloc: _cubit,
      builder: (context, state) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          if (state.files.isNotEmpty)
            SizedBox(
              height: _PickedTile.side,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: state.files.length,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (_, i) => _PickedTile(
                  state.files[i],
                  key: ObjectKey(state.files[i]),
                  onRemove: state.sending
                      ? null
                      : () => _cubit.remove(state.files[i]),
                ),
              ),
            ),
          _bar(c, state),
        ],
      ),
    );
  }

  Widget _bar(AppColors c, ComposerState state) => Container(
    padding: const EdgeInsets.fromLTRB(8, 6, 6, 6),
    decoration: BoxDecoration(
      color: c.surfaceRaised,
      borderRadius: BorderRadius.circular(24),
    ),
    child: Row(
      children: [
        IconButton(
          onPressed: state.sending ? null : _attach,
          tooltip: 'Attach files',
          style: IconButton.styleFrom(
            fixedSize: const Size(36, 36),
            minimumSize: const Size(36, 36),
            padding: EdgeInsets.zero,
          ),
          icon: Icon(Icons.attach_file, size: 24, color: c.iconDefault),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: TextField(
            controller: _field,
            readOnly: state.sending,
            minLines: 1,
            maxLines: 4,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => _send(),
            style: TextStyle(fontSize: 15, color: c.textStrong),
            decoration: InputDecoration(
              isDense: true,
              border: InputBorder.none,
              hintText: 'Write a comment…',
              hintStyle: TextStyle(color: c.textSubtle),
            ),
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          onPressed: state.sending ? null : _send,
          tooltip: state.sending ? 'Sending' : 'Send',
          style: IconButton.styleFrom(
            backgroundColor: c.actionPrimary,
            disabledBackgroundColor: c.actionPrimary.withValues(alpha: 0.4),
            fixedSize: const Size(36, 36),
            minimumSize: const Size(36, 36),
            padding: EdgeInsets.zero,
          ),
          icon: state.sending
              ? SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: c.textOnColor,
                  ),
                )
              : Icon(Icons.send_outlined, size: 20, color: c.textOnColor),
        ),
      ],
    ),
  );
}

/// A picked file waiting to be sent: the image itself, or an icon over the
/// document's name.
class _PickedTile extends StatefulWidget {
  const _PickedTile(this.file, {super.key, required this.onRemove});

  static const side = 72.0;

  final PickedFile file;

  /// Null while it is being sent.
  final VoidCallback? onRemove;

  @override
  State<_PickedTile> createState() => _PickedTileState();
}

class _PickedTileState extends State<_PickedTile> {
  static final _image = RegExp(
    r'\.(png|jpe?g|webp|gif)$',
    caseSensitive: false,
  );

  late final Future<Uint8List>? _bytes = _image.hasMatch(widget.file.name)
      ? widget.file.read()
      : null;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    const side = _PickedTile.side;
    final document = Padding(
      padding: const EdgeInsets.fromLTRB(6, 10, 6, 6),
      child: Column(
        children: [
          Icon(Icons.insert_drive_file_outlined, color: c.iconDefault),
          const SizedBox(height: 4),
          Text(
            widget.file.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 10, color: c.textDefault),
          ),
        ],
      ),
    );
    return SizedBox.square(
      dimension: side,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: ColoredBox(
              color: c.surfaceRaised,
              child: _bytes == null
                  ? document
                  : FutureBuilder(
                      future: _bytes,
                      builder: (context, read) => switch (read) {
                        AsyncSnapshot(:final data?) => Image.memory(
                          data,
                          fit: BoxFit.cover,
                          cacheWidth:
                              (side *
                                      2 *
                                      MediaQuery.devicePixelRatioOf(context))
                                  .round(),
                          errorBuilder: (_, _, _) => document,
                        ),
                        AsyncSnapshot(hasError: true) => document,
                        _ => const SizedBox(),
                      },
                    ),
            ),
          ),
          if (widget.onRemove case final remove?)
            Positioned(
              top: 0,
              right: 0,
              child: Semantics(
                button: true,
                label: 'Remove ${widget.file.name}',
                child: GestureDetector(
                  onTap: remove,
                  behavior: HitTestBehavior.opaque,
                  // A bigger target than the mark itself.
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 4, 12),
                    child: Container(
                      key: ValueKey('remove-${widget.file.name}'),
                      width: 20,
                      height: 20,
                      decoration: const BoxDecoration(
                        color: Color(0xB3000000),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.close,
                        size: 14,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
