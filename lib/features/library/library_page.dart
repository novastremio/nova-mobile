import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nova_mobile/l10n/nova_strings.dart';
import 'package:nova_mobile/shared/widgets/nova_dialog.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/models/media_item.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/horse_theme.dart';
import '../../core/torrent/torrent_models.dart';
import '../../core/torrent/torrent_service.dart';
import '../../shared/widgets/poster_layout.dart';
import '../../shared/widgets/poster_card.dart';
import '../shell/noor_dock_tabs.dart';
import '../downloads/downloads_page.dart';
import '../player/playback_entry_page.dart';
import '../torrent/magnet_opener.dart';
import 'custom_lists_page.dart';
import '../media/media_detail_page.dart';
import '../shared_collections/shared_collections_panel.dart';
import '../watch_party/watch_party_page.dart';

class LibraryPage extends StatefulWidget {
  const LibraryPage({
    super.key,
    this.controller,
    this.nativeControlsVisible = false,
  });

  final LibraryChromeController? controller;
  final bool nativeControlsVisible;

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class LibraryChromeController extends ChangeNotifier {
  int selectedTab = 0;
  String query = '';

  void selectTab(int value) {
    if (value < 0 || value > 2 || selectedTab == value) return;
    selectedTab = value;
    notifyListeners();
  }

  void setQuery(String value) {
    if (query == value) return;
    query = value;
    notifyListeners();
  }
}

class _LibraryPageState extends State<LibraryPage> {
  int _localTab = 0;
  String _localQuery = '';

  int get _tab => widget.controller?.selectedTab ?? _localTab;
  String get _query => widget.controller?.query ?? _localQuery;

  @override
  void initState() {
    super.initState();
    widget.controller?.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(covariant LibraryPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_onControllerChanged);
      widget.controller?.addListener(_onControllerChanged);
    }
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  void _selectTab(int value) {
    final controller = widget.controller;
    if (controller != null) {
      controller.selectTab(value);
    } else if (_localTab != value) {
      setState(() => _localTab = value);
    }
  }

  void _setQuery(String value) {
    final controller = widget.controller;
    if (controller != null) {
      controller.setQuery(value);
    } else {
      setState(() => _localQuery = value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final posterStyle = watchPosterStyle(context);
    final app = context.watch<AppState>();
    final librarySort = app.webSettings['librarySort']?.toString() ?? 'recent';
    final media = MediaQuery.of(context);
    final scaledTitleSize = media.textScaler.scale(22);
    final toolbarHeight = math.max(kToolbarHeight, scaledTitleSize * 1.2 + 12);
    final query = _query.trim().toLowerCase();
    final watchlist = app.watchlist
        .where((item) => item.name.toLowerCase().contains(query))
        .toList()
      ..sort((a, b) => switch (librarySort) {
            'title' => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
            'year' => (int.tryParse(b.releaseInfo ?? '') ?? 0)
                .compareTo(int.tryParse(a.releaseInfo ?? '') ?? 0),
            _ => 0,
          });
    final history = app.history
        .where((entry) => entry.item.name.toLowerCase().contains(query))
        .toList()
      ..sort((a, b) => switch (librarySort) {
            'title' =>
              a.item.name.toLowerCase().compareTo(b.item.name.toLowerCase()),
            'year' => (int.tryParse(b.item.releaseInfo ?? '') ?? 0)
                .compareTo(int.tryParse(a.item.releaseInfo ?? '') ?? 0),
            _ => b.watchedAt.compareTo(a.watchedAt),
          });
    final segmentHeight = 48.0;
    final showSearch = _tab != 2;
    final bodyFontSize = Theme.of(context).textTheme.bodyLarge?.fontSize ?? 16;
    final searchRowHeight =
        math.max(56.0, media.textScaler.scale(bodyFontSize) * 2 + 16);
    final controlsHeight =
        8.0 + segmentHeight + (showSearch ? 8 + searchRowHeight : 0) + 12;

    return CustomScrollView(primary: true, slivers: [
      if (widget.nativeControlsVisible)
        SliverToBoxAdapter(
          child: SizedBox(
            height: _nativeControlsHeight(
              MediaQuery.textScalerOf(context),
              showSearch: showSearch,
            ),
          ),
        )
      else ...[
        SliverAppBar(
          primary: true,
          pinned: true,
          automaticallyImplyLeading: false,
          toolbarHeight: toolbarHeight,
          titleSpacing: 20,
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          surfaceTintColor: Colors.transparent,
          title: Text(
            app.tr('message637'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          actions: [
            IconButton(
              tooltip: app.tr('downloads'),
              constraints: const BoxConstraints.tightFor(width: 48, height: 48),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const DownloadsPage()),
              ),
              icon: const Icon(LucideIcons.download),
            ),
            PopupMenuButton<_LibraryAction>(
              tooltip: app.tr('message141'),
              constraints: const BoxConstraints(minWidth: 200),
              onSelected: (action) {
                switch (action) {
                  case _LibraryAction.watchParty:
                    unawaited(openWatchParty(context));
                  case _LibraryAction.openTorrent:
                    unawaited(openMagnetFlow(context));
                }
              },
              itemBuilder: (context) => [
                if (!app.kidsSession)
                  PopupMenuItem(
                    value: _LibraryAction.watchParty,
                    child: _LibraryMenuItem(
                      icon: LucideIcons.usersRound,
                      label: app.tr('partyTitle'),
                    ),
                  ),
                PopupMenuItem(
                  value: _LibraryAction.openTorrent,
                  child: _LibraryMenuItem(
                    icon: LucideIcons.magnet,
                    label: app.tr('message639'),
                  ),
                ),
              ],
              icon: const Icon(LucideIcons.ellipsis),
            ),
            const SizedBox(width: 8),
          ],
        ),
        SliverPersistentHeader(
          pinned: true,
          delegate: _LibraryControlsDelegate(
            extent: controlsHeight,
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: segmentHeight,
                    child: _LibrarySegments(
                      selected: _tab,
                      labels: [
                        '${app.tr('message640')} · ${app.watchlist.length}',
                        '${app.tr('message641')} · ${app.history.length}',
                        '${app.tr('message642')} · ${app.customLists.length}',
                      ],
                      onSelected: _selectTab,
                    ),
                  ),
                  if (showSearch) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      height: searchRowHeight,
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              key: const ValueKey('library-search-field'),
                              onChanged: _setQuery,
                              textInputAction: TextInputAction.search,
                              decoration: InputDecoration(
                                isDense: true,
                                filled: true,
                                fillColor: Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerLow,
                                prefixIcon: const Icon(LucideIcons.search),
                                hintText: app.tr('message643'),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(18),
                                  borderSide: BorderSide.none,
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(18),
                                  borderSide: BorderSide.none,
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(18),
                                  borderSide: BorderSide(
                                    color:
                                        Theme.of(context).colorScheme.primary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          PopupMenuButton<String>(
                            key: const ValueKey('library-sort-button'),
                            tooltip: app.tr('message438'),
                            initialValue: librarySort,
                            onSelected: (value) => context
                                .read<AppState>()
                                .setSetting('librarySort', value),
                            itemBuilder: (context) => [
                              for (final option in [
                                ('recent', app.tr('message439')),
                                ('title', app.tr('message440')),
                                ('year', app.tr('message441')),
                              ])
                                CheckedPopupMenuItem<String>(
                                  value: option.$1,
                                  checked: librarySort == option.$1,
                                  child: Text(option.$2),
                                ),
                            ],
                            icon: const Icon(LucideIcons.listFilter),
                            style: IconButton.styleFrom(
                              minimumSize: const Size(48, 48),
                              backgroundColor: Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerLow,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
      if (_tab == 0) ...[
        if (watchlist.isEmpty)
          SliverFillRemaining(
              hasScrollBody: false,
              child: _EmptyLibrary(
                  icon: LucideIcons.bookmark,
                  title: _query.isEmpty
                      ? app.tr('message104')
                      : app.tr('message644'),
                  body: app.tr('message645')))
        else
          SliverPadding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 24),
              sliver: SliverLayoutBuilder(builder: (context, constraints) {
                final scale = _libraryGridScale(context);
                final metrics = PosterGridMetrics(
                    context, constraints.crossAxisExtent,
                    preferredWidth: 110 * scale,
                    spacing: 12,
                    maxColumns: 3,
                    titleLines: 1,
                    style: posterStyle);

                return SliverGrid.builder(
                    itemCount: watchlist.length,
                    gridDelegate: metrics.delegate,
                    itemBuilder: (_, i) => _WatchlistCard(item: watchlist[i]));
              })),
      ] else if (_tab == 1) ...[
        if (history.isEmpty)
          SliverFillRemaining(
              hasScrollBody: false,
              child: _EmptyLibrary(
                  icon: LucideIcons.history,
                  title: app.tr('message646'),
                  body: app.tr('message647')))
        else
          SliverPadding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 24),
              sliver: SliverLayoutBuilder(builder: (context, constraints) {
                final scale = _libraryGridScale(context);
                final metrics = PosterGridMetrics(
                  context,
                  constraints.crossAxisExtent,
                  preferredWidth: 110 * scale,
                  spacing: 12,
                  maxColumns: 3,
                  titleLines: 1,
                  style: posterStyle,
                );
                final dateHeight =
                    (Theme.of(context).textTheme.bodySmall?.fontSize ?? 12) *
                        MediaQuery.textScalerOf(context).scale(14) /
                        14 *
                        1.3;
                final progressHeight =
                    history.any((entry) => (entry.durationMs as num) > 0)
                        ? 11.0
                        : 0.0;
                return SliverGrid.builder(
                  itemCount: history.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: metrics.columns,
                    mainAxisExtent:
                        metrics.extent + dateHeight + 8 + progressHeight,
                    crossAxisSpacing: metrics.spacing,
                    mainAxisSpacing: 24,
                  ),
                  itemBuilder: (_, i) => _HistoryPosterCard(entry: history[i]),
                );
              })),
      ] else ...[
        if (Supabase.instance.isInitialized &&
            Supabase.instance.client.auth.currentUser != null)
          const SharedCollectionsPanel(),
        const CustomListsPanel(),
      ],
      SliverToBoxAdapter(
          child: SizedBox(height: glassDockContentClearance(context))),
    ]);
  }
}

double _nativeControlsHeight(TextScaler textScaler,
    {required bool showSearch}) {
  final segmentHeight = math.max(44.0, textScaler.scale(13) * 1.2 + 16);
  final searchHeight = math.max(48.0, textScaler.scale(17) * 1.2 + 16);
  return 8 + 44 + 8 + segmentHeight + (showSearch ? 8 + searchHeight : 0) + 12;
}

double _libraryGridScale(BuildContext context) {
  final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
  return math.max(1, textScale / 1.3);
}

enum _LibraryAction { watchParty, openTorrent }

class _LibraryMenuItem extends StatelessWidget {
  const _LibraryMenuItem({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Icon(icon, size: 20),
          const SizedBox(width: 12),
          Expanded(child: Text(label)),
        ],
      );
}

class _LibrarySegments extends StatelessWidget {
  const _LibrarySegments({
    required this.selected,
    required this.labels,
    required this.onSelected,
  });

  final int selected;
  final List<String> labels;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final borderRadius = BorderRadius.circular(24);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: borderRadius,
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var index = 0; index < labels.length; index++)
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      minWidth: constraints.maxWidth / labels.length,
                    ),
                    child: Semantics(
                      button: true,
                      selected: selected == index,
                      label: labels[index],
                      child: Material(
                        color: selected == index
                            ? theme.colorScheme.primary
                            : Colors.transparent,
                        child: InkWell(
                          key: ValueKey('library-segment-$index'),
                          onTap: () => onSelected(index),
                          child: SizedBox(
                            height: 48,
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              child: Center(
                                child: Text(
                                  labels[index],
                                  maxLines: 1,
                                  softWrap: false,
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: selected == index
                                        ? theme.colorScheme.onPrimary
                                        : theme.colorScheme.onSurface,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LibraryControlsDelegate extends SliverPersistentHeaderDelegate {
  const _LibraryControlsDelegate({required this.extent, required this.child});

  final double extent;
  final Widget child;

  @override
  double get minExtent => extent;

  @override
  double get maxExtent => extent;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) =>
      Material(
        color: Theme.of(context).scaffoldBackgroundColor,
        elevation: overlapsContent ? 2 : 0,
        child: child,
      );

  @override
  bool shouldRebuild(covariant _LibraryControlsDelegate oldDelegate) =>
      extent != oldDelegate.extent || child != oldDelegate.child;
}

class _WatchlistCard extends StatelessWidget {
  const _WatchlistCard({required this.item});
  final MediaItem item;
  @override
  Widget build(BuildContext context) => Stack(
        alignment: AlignmentDirectional.topEnd,
        children: [
          PosterCard(
            item: item,
            width: double.infinity,
            maxTitleLines: 1,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                  builder: (_) => MediaDetailPage(item: item)),
            ),
          ),
          PositionedDirectional(
            top: 0,
            end: 0,
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: SizedBox.square(
                key: ValueKey('library-watchlist-bookmark-${item.id}'),
                dimension: 44,
                child: Semantics(
                  button: true,
                  label: context.read<AppState>().tr('message648'),
                  child: Tooltip(
                    message: context.read<AppState>().tr('message648'),
                    child: InkResponse(
                      radius: 22,
                      onTap: () {
                        final app = context.read<AppState>();
                        app.toggleWatchlist(item);
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text(app.tr('message649')),
                            action: SnackBarAction(
                                label: app.tr('message618'),
                                onPressed: () => app.toggleWatchlist(item))));
                      },
                      child: Center(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: NovaColors.ink.withValues(alpha: .72),
                            shape: BoxShape.circle,
                          ),
                          child: SizedBox.square(
                            dimension: 28,
                            child: Icon(LucideIcons.bookmark,
                                size: 14, color: NovaTheme.of(context).gold),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
}

/// Re-opens a torrent history entry straight from the engine: the files
/// kept on disk make this an instant resume (no metadata round-trip).
Future<void> _openTorrentHistoryEntry(
  BuildContext context,
  MediaItem item,
  dynamic entry,
) async {
  final app = context.read<AppState>();
  final english = app.english;
  final messenger = ScaffoldMessenger.of(context);
  final hash = item.id.substring('torrent:'.length).toLowerCase();
  if (hash.isEmpty) return;

  final navigator = Navigator.of(context, rootNavigator: true);
  var cancelled = false;
  unawaited(showNovaDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => NovaGlassDialog(
      backgroundColor: NovaTheme.of(context).surface,
      content: Row(
        children: [
          const SizedBox.square(
            dimension: 22,
            child: CircularProgressIndicator(strokeWidth: 2.4),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              NovaStrings.lookup(english, 'message650'),
              style: Theme.of(dialogContext).textTheme.bodyMedium,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () {
            cancelled = true;
            Navigator.of(dialogContext).pop();
          },
          child: Text(NovaStrings.lookup(english, 'cancel')),
        ),
      ],
    ),
  ));
  PreparedTorrent? prepared;
  try {
    prepared = await TorrentService.instance.prepare(
      infoHash: hash,
      magnet: TorrentService.magnetFor(hash, dn: item.name),
      displayName: item.name,
    );
    if (cancelled) {
      unawaited(prepared.stop());
      return;
    }
    final positionMs = (entry.positionMs as num?)?.toInt() ?? 0;
    if (!context.mounted) {
      unawaited(prepared.stop());
      return;
    }
    // Final local so the route-builder closure sees a promoted value.
    final torrent = prepared;
    navigator.pop();
    await navigator.push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => PlaybackEntryPage(
          item: item,
          url: torrent.url,
          torrent: torrent,
          streamName: item.name,
          videoId: item.id,
          initialPositionMs: positionMs > 5000 ? positionMs : null,
        ),
      ),
    );
  } on TorrentException catch (error) {
    if (navigator.canPop()) navigator.pop();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          NovaStrings.lookup(english, 'message651', {'p0': error.message}),
        ),
      ),
    );
  } catch (_) {
    if (navigator.canPop()) navigator.pop();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          NovaStrings.lookup(english, 'message652'),
        ),
      ),
    );
  }
}

class _HistoryPosterCard extends StatelessWidget {
  const _HistoryPosterCard({required this.entry});

  final dynamic entry;

  @override
  Widget build(BuildContext context) {
    final item = entry.item as MediaItem;
    final hasProgress = (entry.durationMs as num) > 0;
    final progress = hasProgress
        ? ((entry.positionMs as num) / (entry.durationMs as num))
            .clamp(0.0, 1.0)
        : 0.0;
    final date = DateTime.fromMillisecondsSinceEpoch(entry.watchedAt as int);
    final isTorrent = item.id.startsWith('torrent:');
    final mediaType = context.read<AppState>().tr(
          item.type == 'series' ? 'message129' : 'message128',
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Stack(
          children: [
            PosterCard(
              item: item,
              width: double.infinity,
              maxTitleLines: 1,
              onTap: () => isTorrent
                  ? unawaited(_openTorrentHistoryEntry(context, item, entry))
                  : Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => MediaDetailPage(item: item),
                      ),
                    ),
            ),
            if (isTorrent)
              PositionedDirectional(
                top: 6,
                end: 6,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: NovaColors.ink.withValues(alpha: .76),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Icon(
                      LucideIcons.zap,
                      color: NovaTheme.of(context).gold,
                      size: 16,
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (hasProgress) ...[
          const SizedBox(height: 5),
          LinearProgressIndicator(
            value: progress,
            minHeight: 3,
            backgroundColor: NovaTheme.of(context).line,
            color: NovaTheme.of(context).gold,
          ),
        ],
        Padding(
          padding: EdgeInsetsDirectional.only(top: hasProgress ? 4 : 6),
          child: Text(
            '$mediaType · ${MaterialLocalizations.of(context).formatMediumDate(date)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
  }
}

class _EmptyLibrary extends StatelessWidget {
  const _EmptyLibrary({
    required this.icon,
    required this.title,
    required this.body,
  });
  final IconData icon;
  final String title;
  final String body;
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(30),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: NovaTheme.of(context).surface,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Icon(icon, color: NovaTheme.of(context).gold, size: 27),
              ),
              const SizedBox(height: 15),
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 5),
              Text(
                body,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      );
}
