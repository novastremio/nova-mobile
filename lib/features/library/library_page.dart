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
  const LibraryPage({super.key});

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  int _tab = 0;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final posterStyle = watchPosterStyle(context);
    final app = context.watch<AppState>();
    final librarySort = app.webSettings['librarySort']?.toString() ?? 'recent';
    final media = MediaQuery.of(context);
    final scaledTitleSize = media.textScaler.scale(22);
    final toolbarHeight = math.max(kToolbarHeight, scaledTitleSize * 1.2 + 12);
    final watchlist = app.watchlist
        .where((item) => item.name.toLowerCase().contains(_query))
        .toList()
      ..sort((a, b) => switch (librarySort) {
            'title' => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
            'year' => (int.tryParse(b.releaseInfo ?? '') ?? 0)
                .compareTo(int.tryParse(a.releaseInfo ?? '') ?? 0),
            _ => 0,
          });
    final history = app.history
        .where((entry) => entry.item.name.toLowerCase().contains(_query))
        .toList()
      ..sort((a, b) => switch (librarySort) {
            'title' =>
              a.item.name.toLowerCase().compareTo(b.item.name.toLowerCase()),
            'year' => (int.tryParse(b.item.releaseInfo ?? '') ?? 0)
                .compareTo(int.tryParse(a.item.releaseInfo ?? '') ?? 0),
            _ => b.watchedAt.compareTo(a.watchedAt),
          });
    final textScale = media.textScaler.scale(14) / 14;
    final segmentHeight = math.max(48.0, (14 * textScale * 2.5) + 12);
    final showSearch = _tab != 2;
    final bodyFontSize = Theme.of(context).textTheme.bodyLarge?.fontSize ?? 16;
    final searchRowHeight =
        math.max(56.0, media.textScaler.scale(bodyFontSize) * 2 + 16);
    final controlsHeight =
        8.0 + segmentHeight + (showSearch ? 8 + searchRowHeight : 0) + 12;

    return CustomScrollView(primary: true, slivers: [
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
                  child: SegmentedButton<int>(
                    showSelectedIcon: false,
                    selected: {_tab},
                    onSelectionChanged: (selection) {
                      if (selection.isEmpty || selection.first == _tab) return;
                      setState(() => _tab = selection.first);
                    },
                    style: ButtonStyle(
                      minimumSize: WidgetStatePropertyAll(
                        Size(0, segmentHeight),
                      ),
                      padding: const WidgetStatePropertyAll(
                        EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                      ),
                      textStyle: WidgetStatePropertyAll(
                        Theme.of(context).textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ),
                    segments: [
                      ButtonSegment(
                        value: 0,
                        label: Text(
                          '${app.tr('message640')} · ${app.watchlist.length}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                        ),
                      ),
                      ButtonSegment(
                        value: 1,
                        label: Text(
                          '${app.tr('message641')} · ${app.history.length}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                        ),
                      ),
                      ButtonSegment(
                        value: 2,
                        label: Text(
                          '${app.tr('message642')} · ${app.customLists.length}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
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
                            onChanged: (value) => setState(
                              () => _query = value.trim().toLowerCase(),
                            ),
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
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        PopupMenuButton<String>(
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
                    preferredWidth: 104 * scale,
                    spacing: 12,
                    maxColumns: 7,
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
                  preferredWidth: 104 * scale,
                  spacing: 12,
                  maxColumns: 7,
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
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                  builder: (_) => MediaDetailPage(item: item)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(5),
            child: Material(
              color: NovaColors.ink.withValues(alpha: .68),
              shape: const CircleBorder(),
              child: IconButton(
                iconSize: 18,
                constraints:
                    const BoxConstraints.tightFor(width: 48, height: 48),
                tooltip: context.read<AppState>().tr('message648'),
                onPressed: () {
                  final app = context.read<AppState>();
                  app.toggleWatchlist(item);
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text(app.tr('message649')),
                      action: SnackBarAction(
                          label: app.tr('message618'),
                          onPressed: () => app.toggleWatchlist(item))));
                },
                icon: Icon(LucideIcons.bookmark,
                    color: NovaTheme.of(context).gold),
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
