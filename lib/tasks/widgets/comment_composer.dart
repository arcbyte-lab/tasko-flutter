import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/theme/app_colors.dart';
import '../../core/toast.dart';
import '../composer_cubit.dart';
import '../models.dart';

/// Writing a comment (frame `discussion ! composer`), in a conversation and
/// in a task's own thread. The text stays until it has been sent, as a
/// comment with files takes seconds (v2-B35).
class CommentComposer extends StatefulWidget {
  const CommentComposer({super.key, required this.onSend});

  /// Adds the comment; throws when it did not go through.
  final Future<void> Function(String text, List<FileUpload> files) onSend;

  @override
  State<CommentComposer> createState() => _CommentComposerState();
}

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

  Future<void> _send() async {
    if (!_cubit.canSend(_field.text)) return;
    // Taken now: the page may be gone when the answer comes.
    final overlay = Overlay.of(context, rootOverlay: true);
    final error = await _cubit.send(_field.text);
    if (error != null) {
      if (overlay.mounted) showToastOn(overlay, error);
    } else if (mounted) {
      _field.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return BlocBuilder<ComposerCubit, ComposerState>(
      bloc: _cubit,
      builder: (context, state) => Container(
        padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
        decoration: BoxDecoration(
          color: c.surfaceRaised,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Row(
          children: [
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
      ),
    );
  }
}
