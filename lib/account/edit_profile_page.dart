import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/theme/app_colors.dart';
import '../core/toast.dart';
import '../widgets/labeled_field.dart';
import '../widgets/pill_button.dart';
import '../widgets/user_avatar.dart';
import 'account_page.dart';
import 'email_code_sheet.dart';
import 'profile_cubit.dart';

/// Edit profile (v2-B15, v2-B46), frames `account ! profile-…`, on
/// [ProfileCubit]: the photo row, FULL NAME, EMAIL, and ROLE AND DIVISION
/// read-only ("Set by your admin", 0039). Cancel and the back pill drop the
/// changes. A new email opens [showEmailCodeSheet]. Change photo picks one from the phone and uploads it
/// at once (v2-B13).
class EditProfilePage extends StatefulWidget {
  const EditProfilePage({
    super.key,
    required this.role,
    required this.onBack,
    this.pickPhoto = pickPhotoFromPhone,
    this.unread = false,
    this.onNotifications,
  });

  final bool unread;
  final VoidCallback? onNotifications;

  /// "Member @tech", or null outside any division.
  final String? role;
  final VoidCallback onBack;

  /// The picked photo, or null when the user backs out. Tests stand in for
  /// the phone's picker here.
  final Future<PickedPhoto?> Function() pickPhoto;

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

/// The phone's photo picker. The bytes are read only if the size passes.
Future<PickedPhoto?> pickPhotoFromPhone() async {
  final f = await FilePicker.pickFile(type: FileType.image);
  if (f == null) return null;
  return (size: await f.length() ?? 0, read: f.readAsBytes);
}

class _EditProfilePageState extends State<EditProfilePage> {
  late final ProfileState _start = context.read<ProfileCubit>().state;
  late final _name = TextEditingController(text: _start.name);
  late final _email = TextEditingController(text: _start.email);

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  void _cancel() {
    context.read<ProfileCubit>().cancel();
    widget.onBack();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final cubit = context.read<ProfileCubit>();
    final s = context.watch<ProfileCubit>().state;
    return MultiBlocListener(
      listeners: [
        BlocListener<ProfileCubit, ProfileState>(
          listenWhen: (a, b) => a.failure == null && b.failure != null,
          listener: (context, s) =>
              showToast(context, s.failure!, error: true, up: aboveButtons),
        ),
        BlocListener<ProfileCubit, ProfileState>(
          listenWhen: (a, b) =>
              b.photoError != null && a.photoError != b.photoError,
          listener: (context, s) =>
              showToast(context, s.photoError!, error: true, up: aboveButtons),
        ),
        BlocListener<ProfileCubit, ProfileState>(
          listenWhen: (a, b) => a.code == null && b.code != null,
          listener: (context, _) async {
            await showEmailCodeSheet(context, cubit);
            cubit.closeCode();
          },
        ),
      ],
      child: AccountPage(
        title: 'Edit profile',
        onBack: _cancel,
        unread: widget.unread,
        onNotifications: widget.onNotifications,
        footer: PillButtons(
          onCancel: _cancel,
          label: s.saving ? 'Saving…' : 'Save changes',
          onPressed: s.canSave ? cubit.save : null,
        ),
        children: [
          Row(
            children: [
              UserAvatar(s.user, mine: true, size: 64),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      button: true,
                      child: GestureDetector(
                        onTap: s.photoUploading
                            ? null
                            : () async {
                                final photo = await widget.pickPhoto();
                                if (photo != null) {
                                  await cubit.changePhoto(photo);
                                }
                              },
                        child: Text(
                          s.photoUploading ? 'Uploading…' : 'Change photo',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: c.tintBlueText,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'JPG or PNG, up to 5 MB',
                      style: TextStyle(fontSize: 12, color: c.textSubtle),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          LabeledField(
            label: 'FULL NAME',
            fieldKey: const Key('profile-name'),
            controller: _name,
            autofillHints: const [AutofillHints.name],
            textInputAction: TextInputAction.next,
            onChanged: cubit.nameChanged,
          ),
          const SizedBox(height: 20),
          LabeledField(
            label: 'EMAIL',
            fieldKey: const Key('profile-email'),
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            textInputAction: TextInputAction.done,
            onChanged: cubit.emailChanged,
            onSubmitted: (_) => cubit.save(),
            error: s.emailError,
          ),
          const SizedBox(height: 20),
          Text(
            'ROLE AND DIVISION',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: c.textMuted,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            height: 45,
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 13),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: c.borderDefault),
            ),
            child: Text(
              widget.role ?? 'No division',
              style: TextStyle(fontSize: 15, color: c.textMuted),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Set by your admin.',
            style: TextStyle(fontSize: 12, color: c.textSubtle),
          ),
        ],
      ),
    );
  }
}
