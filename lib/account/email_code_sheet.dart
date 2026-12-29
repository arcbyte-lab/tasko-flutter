import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_theme.dart' show fontFamily;
import '../widgets/labeled_field.dart';
import '../widgets/pill_button.dart';
import '../widgets/resend_code.dart';
import 'profile_cubit.dart';

/// "Check your new email" (v2-B46), frame `account ! profile-verify-email`:
/// the code sent to the new address. [ProfileCubit] closes it by dropping
/// [ProfileState.code].
Future<void> showEmailCodeSheet(BuildContext context, ProfileCubit cubit) =>
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: AppColors.of(context).surfaceBase,
      builder: (_) =>
          BlocProvider.value(value: cubit, child: const _EmailCodeSheet()),
    );

class _EmailCodeSheet extends StatefulWidget {
  const _EmailCodeSheet();

  @override
  State<_EmailCodeSheet> createState() => _EmailCodeSheetState();
}

class _EmailCodeSheetState extends State<_EmailCodeSheet> {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final cubit = context.read<ProfileCubit>();
    return BlocConsumer<ProfileCubit, ProfileState>(
      listenWhen: (a, b) => a.code != null && b.code == null,
      listener: (context, _) {
        // Pulled down, it is already on its way out.
        if (ModalRoute.of(context)!.isCurrent) Navigator.pop(context);
      },
      // It slides away as it was.
      buildWhen: (_, b) => b.code != null,
      builder: (context, state) {
        final code = state.code;
        if (code == null) return const SizedBox.shrink();
        final ready = !code.busy && _code.text.trim().isNotEmpty;
        return Padding(
          padding: EdgeInsets.fromLTRB(
            15,
            0,
            15,
            24 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: DefaultTextStyle(
            style: const TextStyle(fontFamily: fontFamily),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'CHECK YOUR NEW EMAIL',
                    style: TextStyle(
                      fontSize: 12,
                      letterSpacing: 0.5,
                      fontWeight: FontWeight.w500,
                      color: c.textMuted,
                    ),
                  ),
                  const SizedBox(height: 28),
                  Text(
                    'Enter the 6-digit code sent to ${state.email.trim()}. '
                    'It expires in 10 minutes.',
                    style: TextStyle(fontSize: 15, color: c.textDefault),
                  ),
                  const SizedBox(height: 8),
                  LabeledField(
                    label: 'Code',
                    fieldKey: const Key('email-code'),
                    controller: _code,
                    placeholder: '6 digits',
                    keyboardType: TextInputType.number,
                    autofillHints: const [AutofillHints.oneTimeCode],
                    onChanged: (_) => setState(cubit.codeEdited),
                    onSubmitted: (_) => ready ? cubit.verify(_code.text) : null,
                    error: code.error,
                    wrong: code.wrong,
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: ResendCode(
                      seconds: code.resendIn,
                      onResend: code.busy ? null : cubit.resend,
                    ),
                  ),
                  const SizedBox(height: 16),
                  PillButtons(
                    onCancel: cubit.closeCode,
                    label: 'Verify',
                    onPressed: ready ? () => cubit.verify(_code.text) : null,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
