import 'dart:typed_data';

import 'models.dart';

/// What the server takes (v2-A35, 0042), checked before sending so nobody
/// waits on an upload that will be refused. The server checks again.

/// A file picked on the phone: its bytes are read only when it is sent.
/// [size] is null when the phone doesn't say.
typedef PickedFile = ({
  String name,
  int? size,
  Future<Uint8List> Function() read,
});

/// The most files one comment carries.
const commentMaxFiles = 10;

/// What a File task's proof can be.
const proofExtensions = [
  'pdf',
  'doc',
  'docx',
  'xls',
  'xlsx',
  'ppt',
  'pptx',
  'txt',
  'csv',
];

/// Files that run, which a comment does not take.
const _blocked = {
  'php', 'phtml', 'exe', 'sh', 'bat', 'cmd', 'com', 'js', 'jar', 'msi', //
  'dll', 'bin',
};

/// Images the server can't read.
const _otherImages = {
  'svg', 'heic', 'heif', 'bmp', 'avif', 'tif', 'tiff', 'ico', //
};

String _extension(String name) {
  final dot = name.lastIndexOf('.');
  return dot < 0 ? '' : name.substring(dot + 1).trim().toLowerCase();
}

/// Why [name] can't be sent in a comment, naming it; null when it can.
String? commentFileError(String name, int? size) {
  final ext = _extension(name);
  if (_blocked.contains(ext)) return "$name: this type of file can't be sent";
  if (_otherImages.contains(ext)) {
    return '$name: an image must be a JPG, PNG, WebP or GIF';
  }
  return _sizeError(name, size);
}

/// Why [name] can't be a File task's proof; null when it can. Phones may
/// offer other types than the picker asked for.
String? proofFileError(String name) =>
    proofExtensions.contains(_extension(name))
    ? null
    : '$name: the proof must be a PDF, Word, Excel, PowerPoint, TXT or CSV '
          'file';

String? _sizeError(String name, int? size) => switch (size) {
  0 => '$name: the file is empty',
  final s? when s > fileMaxBytes => '$name: the file must be 10 MB or less',
  _ => null,
};
