import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:http/http.dart' as http;

import '../../core/theme/app_colors.dart';
import '../../core/toast.dart';
import '../models.dart';
import '../task_rules.dart';
import '../tasks_api.dart';
import 'media_screen.dart' show fileSize;
import 'task_detail_page.dart';

/// The task the images belong to, for the info sheet's Task row. [place] is
/// its project or division.
typedef ImageTask = ({int id, String? code, String name, String place});

/// Opens the image viewer (B35, decision 0026) on `images[index]`, full
/// screen over the nav bar. Media and Discussion both open it.
Future<void> openImageViewer(
  BuildContext context, {
  required TasksApi api,
  required List<MediaFile> images,
  required int index,
  required ImageTask task,
  DateTime? now,
  Future<void> Function(MediaFile)? download,
}) => Navigator.of(context, rootNavigator: true).push(
  MaterialPageRoute<void>(
    builder: (_) => ImageViewer(
      api: api,
      images: images,
      index: index,
      task: task,
      now: now ?? DateTime.now(),
      download: download ?? saveToGallery,
    ),
  ),
);

/// Saves [image] to the phone's gallery. Throws when it can't.
Future<void> saveToGallery(MediaFile image) async {
  if (!await Gal.hasPermission() && !await Gal.requestPermission()) {
    throw Exception('no gallery access');
  }
  final res = await http.get(Uri.parse(image.url));
  if (res.statusCode != 200) throw Exception('download ${res.statusCode}');
  final dot = image.name.lastIndexOf('.');
  await Gal.putImageBytes(
    res.bodyBytes,
    name: dot > 0 ? image.name.substring(0, dot) : image.name,
  );
}

/// Frame `media ! files ! image-viewer`: black, the image fitted and centred,
/// "n / m" and download on top, the caption and page dots below. Swipe left
/// or right between images; swipe up for the info sheet, down to close.
/// Zoomed in, a swipe pans the image instead.
class ImageViewer extends StatefulWidget {
  const ImageViewer({
    super.key,
    required this.api,
    required this.images,
    required this.index,
    required this.task,
    required this.now,
    required this.download,
  });

  final TasksApi api;
  final List<MediaFile> images;
  final int index;
  final ImageTask task;
  final DateTime now;
  final Future<void> Function(MediaFile) download;

  @override
  State<ImageViewer> createState() => _ImageViewerState();
}

class _ImageViewerState extends State<ImageViewer> {
  late final _pages = PageController(initialPage: widget.index);
  late var _index = widget.index;
  final _zoom = TransformationController();
  var _zoomed = false;
  var _sheet = false;

  /// Bumped by a failed image's retry tile, to load it again.
  var _retries = 0;

  MediaFile get _image => widget.images[_index];

  @override
  void initState() {
    super.initState();
    _zoom.addListener(() {
      final zoomed = _zoom.value.getMaxScaleOnAxis() > 1.01;
      if (zoomed != _zoomed) setState(() => _zoomed = zoomed);
    });
  }

  @override
  void dispose() {
    _pages.dispose();
    _zoom.dispose();
    super.dispose();
  }

  Future<void> _download() async {
    final image = _image;
    try {
      await widget.download(image);
      if (mounted) showToast(context, 'Saved to your photos');
    } catch (_) {
      if (mounted) showToast(context, "Couldn't save ${image.name}");
    }
  }

  Future<void> _openSheet() async {
    setState(() => _sheet = true);
    final openTask = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.transparent,
      builder: (_) => _InfoSheet(image: _image, task: widget.task),
    );
    if (!mounted) return;
    setState(() => _sheet = false);
    if (openTask != true) return;
    final task = await widget.api.task(widget.task.id);
    if (!mounted) return;
    // Back from the detail returns here, on the same image.
    await openTaskDetail(
      context,
      api: widget.api,
      task: task,
      today: widget.now,
      from: 'MEDIA',
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final small = TextStyle(fontSize: 12, color: c.textMuted);
    final image = _image;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(15, 8, 15, 8),
              child: Row(
                children: [
                  _RoundButton(
                    Icons.chevron_left,
                    tooltip: 'Back',
                    onTap: () => Navigator.pop(context),
                  ),
                  Expanded(
                    child: Text(
                      '${_index + 1} / ${widget.images.length}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 13, color: Colors.white),
                    ),
                  ),
                  _RoundButton(
                    Icons.download_outlined,
                    tooltip: 'Download',
                    onTap: _download,
                  ),
                ],
              ),
            ),
            Expanded(
              child: GestureDetector(
                key: const Key('viewer-swipe'),
                // Zoomed in, the image pans instead.
                onVerticalDragEnd: _zoomed
                    ? null
                    : (d) {
                        final v = d.primaryVelocity ?? 0;
                        if (v < -200) _openSheet();
                        if (v > 200) Navigator.pop(context);
                      },
                child: PageView.builder(
                  controller: _pages,
                  physics: _zoomed
                      ? const NeverScrollableScrollPhysics()
                      : null,
                  itemCount: widget.images.length,
                  onPageChanged: (i) => setState(() {
                    _index = i;
                    _zoom.value = Matrix4.identity();
                  }),
                  itemBuilder: (_, i) => AnimatedAlign(
                    duration: const Duration(milliseconds: 200),
                    // The image moves up to stay visible above the sheet.
                    alignment: _sheet
                        ? const Alignment(0, -0.75)
                        : Alignment.center,
                    child: InteractiveViewer(
                      transformationController: i == _index ? _zoom : null,
                      maxScale: 5,
                      child: Image.network(
                        widget.images[i].url,
                        key: ValueKey((i, _retries)),
                        fit: BoxFit.fitWidth,
                        width: double.infinity,
                        errorBuilder: (_, _, _) => _RetryTile(
                          onRetry: () => setState(() => _retries++),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            AnimatedOpacity(
              duration: const Duration(milliseconds: 150),
              opacity: _sheet ? 0 : 1,
              child: GestureDetector(
                onTap: _openSheet,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(15, 12, 15, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Center(child: _Grabber()),
                      const SizedBox(height: 16),
                      Text(
                        image.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        [
                          if (image.size case final s?) fileSize(s),
                          if (image.uploadedAt case final d?)
                            shortDate(d, widget.now),
                          image.uploader.name,
                        ].join(' · '),
                        style: small,
                      ),
                      const SizedBox(height: 16),
                      Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var i = 0; i < widget.images.length; i++)
                              Container(
                                width: 5,
                                height: 5,
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 2,
                                ),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: i == _index
                                      ? Colors.white
                                      : c.textSubtle,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "PNG image", from the type or the name.
String imageKind(MediaFile f) {
  final ext = f.mime?.startsWith('image/') == true
      ? f.mime!.substring(6)
      : f.name.contains('.')
      ? f.name.split('.').last
      : '';
  final name = ext.toLowerCase() == 'jpg' ? 'jpeg' : ext.toLowerCase();
  return name.isEmpty ? 'Image' : '${name.toUpperCase()} image';
}

/// Frame `media ! files ! image-viewer ! info-sheet`. Pops true for "Open
/// task".
class _InfoSheet extends StatelessWidget {
  const _InfoSheet({required this.image, required this.task});

  final MediaFile image;
  final ImageTask task;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final muted = TextStyle(fontSize: 12, color: c.textMuted);
    final label = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w500,
      letterSpacing: 0.5,
      color: c.textSubtle,
    );
    Widget row(String k, String v) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Text(k, style: TextStyle(fontSize: 15, color: c.textMuted)),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              v,
              textAlign: TextAlign.end,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 15, color: c.textDefault),
            ),
          ),
        ],
      ),
    );
    final at = image.uploadedAt;
    return Container(
      decoration: BoxDecoration(
        color: c.surfaceBase,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      ),
      padding: EdgeInsets.fromLTRB(
        15,
        8,
        15,
        16 + MediaQuery.viewPaddingOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Center(child: _Grabber()),
          const SizedBox(height: 20),
          Text(image.name, style: TextStyle(fontSize: 17, color: c.textStrong)),
          const SizedBox(height: 4),
          Text(
            [
              if (image.size case final s?) fileSize(s),
              imageKind(image),
            ].join(' · '),
            style: muted,
          ),
          const SizedBox(height: 20),
          Text('TASK', style: label),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.fromLTRB(15, 12, 15, 12),
            decoration: BoxDecoration(
              color: c.surfaceRaised.withValues(alpha: 0.5),
              border: Border.all(color: c.borderDefault),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        task.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 15, color: c.textDefault),
                      ),
                      const SizedBox(height: 4),
                      Text([?task.code, task.place].join(' · '), style: muted),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: Text(
                    'Open task',
                    style: TextStyle(fontSize: 13, color: c.tintBlueText),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text('DETAILS', style: label),
          const SizedBox(height: 4),
          row('Uploaded by', image.uploader.name),
          if (at != null)
            row(
              'Uploaded',
              '${shortDate(at, at)}, ${at.year} · '
                  '${at.hour.toString().padLeft(2, '0')}:'
                  '${at.minute.toString().padLeft(2, '0')}',
            ),
          if ((image.width, image.height) case (final w?, final h?))
            row('Dimensions', '$w × $h'),
        ],
      ),
    );
  }
}

class _Grabber extends StatelessWidget {
  const _Grabber();

  @override
  Widget build(BuildContext context) => Container(
    width: 36,
    height: 4,
    decoration: BoxDecoration(
      color: AppColors.of(context).textSubtle,
      borderRadius: BorderRadius.circular(2),
    ),
  );
}

class _RoundButton extends StatelessWidget {
  const _RoundButton(this.icon, {required this.tooltip, required this.onTap});

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onTap,
    // The viewer is black in both themes, so this is the dark raised tone.
    style: IconButton.styleFrom(
      backgroundColor: const Color(0xFF262626),
      minimumSize: const Size(36, 36),
      fixedSize: const Size(36, 36),
      padding: EdgeInsets.zero,
    ),
    icon: Icon(icon, size: 24, color: Colors.white),
  );
}

class _RetryTile extends StatelessWidget {
  const _RetryTile({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 16 / 10,
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            "Couldn't load the image",
            style: TextStyle(fontSize: 15, color: Colors.white70),
          ),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    ),
  );
}
