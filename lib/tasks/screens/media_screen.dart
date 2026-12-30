import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../widgets/back_pill.dart';
import '../../widgets/loading.dart';
import '../../core/file_access.dart';
import '../../core/theme/app_colors.dart';
import '../../core/toast.dart';
import '../models.dart';
import '../task_rules.dart';
import '../tasks_api.dart';
import 'home_view.dart';
import 'image_viewer.dart';
import 'tab_top.dart';

/// The Media tab (B25), frames `media ! default`, `media ! project` and
/// `media ! files`: folders, then a folder's task folders, then a task's
/// files. The open folder and task are UI state; the nav bar stays below.
class MediaTab extends StatefulWidget {
  const MediaTab({super.key, required this.onHome, this.now, this.download});

  final VoidCallback onHome;

  /// For tests; the clock otherwise.
  final DateTime? now;

  /// For tests; the viewer saves to the gallery otherwise.
  final Future<void> Function(MediaFile)? download;

  @override
  State<MediaTab> createState() => _MediaTabState();
}

class _MediaTabState extends State<MediaTab> {
  MediaFolder? _folder;
  TaskFolder? _task;

  void _back() => setState(() => _task == null ? _folder = null : _task = null);

  @override
  Widget build(BuildContext context) {
    final api = context.read<TasksApi>();
    final now = widget.now ?? DateTime.now();
    final folder = _folder;
    final task = _task;
    final page = switch ((folder, task)) {
      (null, _) => _FoldersPage(
        onHome: widget.onHome,
        load: api.mediaFolders,
        now: now,
        onOpen: (f) => setState(() => _folder = f),
      ),
      (final f?, null) => _TaskFoldersPage(
        key: ValueKey(f.id * 2 + f.kind.index),
        folder: f,
        load: () => api.taskFolders(f),
        now: now,
        onBack: _back,
        onOpen: (t) => setState(() => _task = t),
      ),
      (final f?, final t?) => _FilesPage(
        key: ValueKey(t.taskId),
        folder: f,
        task: t,
        load: () => api.mediaFiles(t.taskId),
        now: now,
        onBack: _back,
        onOpenImage: (images, i) => openImageViewer(
          context,
          api: api,
          images: images,
          index: i,
          task: (id: t.taskId, code: t.code, name: t.name, place: f.name),
          now: widget.now,
          download: widget.download,
        ),
      ),
    };
    return PopScope(
      canPop: folder == null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _back();
      },
      child: ColoredBox(
        color: AppColors.of(context).surfaceBase,
        child: SafeArea(bottom: false, child: page),
      ),
    );
  }
}

class _FoldersPage extends StatefulWidget {
  const _FoldersPage({
    required this.onHome,
    required this.load,
    required this.now,
    required this.onOpen,
  });

  final VoidCallback onHome;
  final Future<({List<MediaFolder> projects, List<MediaFolder> divisions})>
  Function()
  load;
  final DateTime now;
  final ValueChanged<MediaFolder> onOpen;

  @override
  State<_FoldersPage> createState() => _FoldersPageState();
}

class _FoldersPageState extends State<_FoldersPage> {
  var _divisions = false;
  var _query = '';

  @override
  Widget build(BuildContext context) => _Page(
    top: TabTop(title: 'Media', onHome: widget.onHome),
    onSearch: (q) => setState(() => _query = q),
    chips: _Chips(
      labels: const ['Projects', 'Divisions'],
      selected: _divisions ? 1 : 0,
      onSelect: (i) => setState(() => _divisions = i == 1),
    ),
    body: _Loader(
      load: widget.load,
      builder: (all) {
        final folders = _matching(
          _divisions ? all.divisions : all.projects,
          _query,
          (f) => f.name,
        );
        return _List(
          summary: _count(
            folders.length,
            '${_divisions ? 'DIVISION' : 'PROJECT'} FOLDER',
          ).toUpperCase(),
          empty: _query.isEmpty
              ? 'No ${_divisions ? 'division' : 'project'} folders yet'
              : 'No folder matches “${_query.trim()}”',
          children: [
            for (final f in folders)
              _FolderRow(
                title: f.name,
                subtitle: [?f.division, _count(f.files, 'file')].join(' · '),
                date: f.lastUpdated,
                now: widget.now,
                onTap: () => widget.onOpen(f),
              ),
          ],
        );
      },
    ),
  );
}

class _TaskFoldersPage extends StatefulWidget {
  const _TaskFoldersPage({
    super.key,
    required this.folder,
    required this.load,
    required this.now,
    required this.onBack,
    required this.onOpen,
  });

  final MediaFolder folder;
  final Future<List<TaskFolder>> Function() load;
  final DateTime now;
  final VoidCallback onBack;
  final ValueChanged<TaskFolder> onOpen;

  @override
  State<_TaskFoldersPage> createState() => _TaskFoldersPageState();
}

class _TaskFoldersPageState extends State<_TaskFoldersPage> {
  var _query = '';

  @override
  Widget build(BuildContext context) => _Page(
    top: _FolderTop(
      back: BackPill(widget.onBack, label: 'MEDIA'),
      title: widget.folder.name,
    ),
    onSearch: (q) => setState(() => _query = q),
    body: _Loader(
      load: widget.load,
      builder: (all) {
        final tasks = _matching(all, _query, (t) => '${t.code} ${t.name}');
        return _List(
          summary: _count(tasks.length, 'TASK FOLDER').toUpperCase(),
          empty: _query.isEmpty
              ? 'No task folders yet'
              : 'No task matches “${_query.trim()}”',
          children: [
            for (final t in tasks)
              _FolderRow(
                title: t.name,
                subtitle: [?t.code, _count(t.files, 'file')].join(' · '),
                date: t.lastUpdated,
                now: widget.now,
                onTap: () => widget.onOpen(t),
              ),
          ],
        );
      },
    ),
  );
}

class _FilesPage extends StatefulWidget {
  const _FilesPage({
    super.key,
    required this.folder,
    required this.task,
    required this.load,
    required this.now,
    required this.onBack,
    required this.onOpenImage,
  });

  final MediaFolder folder;
  final TaskFolder task;
  final Future<List<MediaFile>> Function() load;
  final DateTime now;
  final VoidCallback onBack;

  /// Opens the viewer over [images] at the tapped one.
  final void Function(List<MediaFile> images, int index) onOpenImage;

  @override
  State<_FilesPage> createState() => _FilesPageState();
}

class _FilesPageState extends State<_FilesPage> {
  /// All, Images or Documents. As in the web app, a link shows only under
  /// All (A5).
  var _chip = 0;
  var _query = '';

  @override
  Widget build(BuildContext context) => _Page(
    top: _FolderTop(
      back: BackPill(widget.onBack, label: widget.folder.name.toUpperCase()),
      title: widget.task.name,
    ),
    onSearch: (q) => setState(() => _query = q),
    chips: _Chips(
      labels: const ['All', 'Images', 'Documents'],
      selected: _chip,
      onSelect: (i) => setState(() => _chip = i),
    ),
    body: _Loader(
      load: widget.load,
      builder: (all) {
        final files = _matching(
          [
            for (final f in all)
              if (_chip == 0 ||
                  f.type == [MediaType.image, MediaType.document][_chip - 1])
                f,
          ],
          _query,
          (f) => f.name,
        );
        // The viewer swipes through this chip's images (0026).
        final images = imagesIn(files);
        return _List(
          summary: _count(files.length, 'FILE').toUpperCase(),
          empty: _query.isNotEmpty
              ? 'No file matches “${_query.trim()}”'
              : const [
                  'No files here yet',
                  'No images here',
                  'No documents here',
                ][_chip],
          grid: true,
          children: [
            for (final f in files)
              FileCell(
                f,
                now: widget.now,
                onTap: f.type == MediaType.image
                    ? () => widget.onOpenImage(images, images.indexOf(f))
                    : () => openOutside(context, f, up: aboveNavBar),
              ),
          ],
        );
      },
    ),
  );
}

/// Hands a document or link to the phone. [up] lifts the toast when no app
/// takes it.
Future<void> openOutside(
  BuildContext context,
  MediaFile f, {
  double up = 0,
}) async {
  final Uri address;
  try {
    address = await addressForOtherApps(f.url);
  } catch (_) {
    if (context.mounted) {
      showToast(context, "Couldn't open ${f.name}", error: true, up: up);
    }
    return;
  }
  final ok = await launchUrl(address, mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) {
    showToast(context, 'No app can open ${f.name}', error: true, up: up);
  }
}

/// The images among [files], in grid order: what the viewer swipes through.
List<MediaFile> imagesIn(List<MediaFile> files) => [
  for (final f in files)
    if (f.type == MediaType.image) f,
];

List<T> _matching<T>(List<T> items, String query, String Function(T) text) {
  final q = query.trim().toLowerCase();
  return q.isEmpty
      ? items
      : [
          for (final i in items)
            if (text(i).toLowerCase().contains(q)) i,
        ];
}

String _count(int n, String noun) => '$n $noun${n == 1 ? '' : 's'}';

/// "8.3 KB", "142 KB", "1.2 MB".
String fileSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  final (n, unit) = bytes < 1024 * 1024
      ? (bytes / 1024, 'KB')
      : (bytes / (1024 * 1024), 'MB');
  return '${n < 10 ? n.toStringAsFixed(1) : n.round()} $unit';
}

/// A folder's back pill and name.
class _FolderTop extends StatelessWidget {
  const _FolderTop({required this.back, required this.title});

  final Widget back;
  final String title;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Container(
        height: 60,
        padding: const EdgeInsets.fromLTRB(15, 8, 15, 14),
        alignment: Alignment.centerLeft,
        child: back,
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(15, 18, 15, 12),
        child: Text(
          title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w500,
            letterSpacing: -1,
            color: AppColors.of(context).textStrong,
          ),
        ),
      ),
    ],
  );
}

/// [top], the search bar and chips over [body].
class _Page extends StatelessWidget {
  const _Page({
    required this.top,
    required this.onSearch,
    this.chips,
    required this.body,
  });

  final Widget top;
  final ValueChanged<String> onSearch;
  final Widget? chips;
  final Widget body;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      top,
      SearchPill(hint: 'Search', onChanged: onSearch),
      ?chips,
      Expanded(child: body),
    ],
  );
}

/// The `filter-strip` chips.
class _Chips extends StatelessWidget {
  const _Chips({
    required this.labels,
    required this.selected,
    required this.onSelect,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(15, 4, 15, 8),
    child: Row(
      spacing: 4,
      children: [
        for (final (i, label) in labels.indexed)
          FilterPill(label, selected: i == selected, onTap: () => onSelect(i)),
      ],
    ),
  );
}

/// Loads once; loading shows skeleton rows, a failure shows Retry.
class _Loader<T> extends StatefulWidget {
  const _Loader({required this.load, required this.builder});

  final Future<T> Function() load;
  final Widget Function(T) builder;

  @override
  State<_Loader<T>> createState() => _LoaderState<T>();
}

class _LoaderState<T> extends State<_Loader<T>> {
  late Future<T> _future = widget.load();

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
    future: _future,
    builder: (context, snap) => switch (snap) {
      // Asking again shows the skeleton, not the last failure.
      _ when snap.connectionState != ConnectionState.done => const RowsSkeleton(
        key: Key('media-skeleton'),
      ),
      AsyncSnapshot(hasData: true, :final data) => widget.builder(data as T),
      _ => Align(
        alignment: Alignment.topCenter,
        child: RetryBanner(
          message: "Couldn't load media",
          onRetry: () => setState(() {
            _future = widget.load();
          }),
        ),
      ),
    },
  );
}

/// "3 PROJECT FOLDERS" over rows or a two-column grid; [empty] when none.
class _List extends StatelessWidget {
  const _List({
    required this.summary,
    required this.empty,
    required this.children,
    this.grid = false,
  });

  final String summary;
  final String empty;
  final List<Widget> children;
  final bool grid;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final head = Padding(
      padding: const EdgeInsets.fromLTRB(15, 14, 15, 10),
      child: Text(
        summary,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          letterSpacing: 0.5,
          color: c.textMuted,
        ),
      ),
    );
    if (children.isEmpty) return EmptyPage(empty);
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(child: head),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(15, 0, 15, 16),
          // A grid in rows of two, so a two-line name makes its row taller.
          sliver: SliverList.list(
            children: grid
                ? [
                    for (var i = 0; i < children.length; i += 2)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: children[i]),
                            const SizedBox(width: 12),
                            Expanded(
                              child: i + 1 < children.length
                                  ? children[i + 1]
                                  : const SizedBox(),
                            ),
                          ],
                        ),
                      ),
                  ]
                : children,
          ),
        ),
      ],
    );
  }
}

class _FolderRow extends StatelessWidget {
  const _FolderRow({
    required this.title,
    required this.subtitle,
    required this.date,
    required this.now,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final DateTime? date;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final small = TextStyle(fontSize: 12, color: c.textMuted);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: c.tintAmberBg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                Icons.folder_outlined,
                size: 20,
                color: c.tintAmberText,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 15, color: c.textDefault),
                  ),
                  const SizedBox(height: 4),
                  Text(subtitle, style: small),
                ],
              ),
            ),
            if (date case final d?) ...[
              const SizedBox(width: 12),
              Text(shortDate(d, now), style: small),
            ],
          ],
        ),
      ),
    );
  }
}

/// A file's tile: the image or an icon, its name, then its size and, with
/// [now], its date. Also a document in a comment (v2-B36).
class FileCell extends StatelessWidget {
  const FileCell(this.file, {super.key, this.now, required this.onTap});

  final MediaFile file;
  final DateTime? now;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final icon = Center(
      child: Icon(
        file.type == MediaType.link
            ? Icons.link
            : Icons.insert_drive_file_outlined,
        color: c.iconDefault,
      ),
    );
    final meta = [
      if (file.size case final s?) fileSize(s),
      if ((file.uploadedAt, now) case (final d?, final now?)) shortDate(d, now),
    ].join(' · ');
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 192 / 118,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: ColoredBox(
                color: c.surfaceRaised,
                child: file.type == MediaType.image
                    ? Image.network(
                        file.url,
                        headers: fileHeaders(file.url),
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Center(
                          child: Icon(
                            Icons.broken_image_outlined,
                            color: c.iconDefault,
                          ),
                        ),
                      )
                    : icon,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            file.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13, color: c.textDefault),
          ),
          const SizedBox(height: 4),
          Text(meta, style: TextStyle(fontSize: 12, color: c.textMuted)),
        ],
      ),
    );
  }
}
