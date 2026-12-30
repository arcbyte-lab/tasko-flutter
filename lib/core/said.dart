/// What the server said, in the hi-fi's words where it has its own; anything
/// else as it came.
String said(String message) => switch (message) {
  _ when message.startsWith('These credentials') => 'Credentials invalid',
  'Incorrect code.' => 'Incorrect code',
  // "The given password …" or "The given new password …".
  _ when message.contains('data leak') =>
    'This password was found in a data leak. Choose another one.',
  _ => message,
};

/// How long to wait, in the server's refusal of an early new code; null when
/// it refused for another reason.
int? waitForCode(String message) {
  final left = RegExp(r'new code in (\d+) second').firstMatch(message);
  return left == null ? null : int.parse(left[1]!);
}
