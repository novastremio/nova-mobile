import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:nova_mobile/core/api/noor_api.dart';
import 'package:nova_mobile/core/data/catalog_repository.dart';
import 'package:nova_mobile/core/data/catalog_response_cache.dart';
import 'package:nova_mobile/features/shell/nova_catalog_refresh.dart';
import 'package:nova_mobile/core/models/addon.dart';
import 'package:nova_mobile/core/models/media_item.dart';
import 'package:nova_mobile/core/state/app_state.dart';
import 'package:nova_mobile/features/kids/kids_page.dart';
import 'package:nova_mobile/features/library/library_page.dart';
import 'package:nova_mobile/shared/widgets/poster_card.dart';
import 'package:nova_mobile/features/shell/glass_dock.dart';
import 'package:nova_mobile/features/shell/noor_dock_tabs.dart';
import 'package:nova_mobile/features/shell/nova_browse_widgets.dart';
import 'package:nova_mobile/features/shell/search_sheet.dart';

class _SearchRepository extends CatalogRepository {
  _SearchRepository(super.api);
  final Map<String, Completer<List<MediaItem>>> pending = {};
  @override
  Future<List<MediaItem>> catalog(
    String type,
    String id, {
    Map<String, dynamic> extras = const {},
    Addon? addon,
  }) =>
      pending
          .putIfAbsent(
              '${extras['search']}:$type', Completer<List<MediaItem>>.new)
          .future;
}

class _RefreshProbe extends StatefulWidget {
  const _RefreshProbe();
  @override
  State<_RefreshProbe> createState() => _RefreshProbeState();
}

class _RefreshProbeState extends State<_RefreshProbe>
    with NovaCatalogRefresh<_RefreshProbe> {
  int refreshes = 0;
  @override
  void refreshCachedCatalogs() => setState(() => refreshes++);
  @override
  Widget build(BuildContext context) => ListView.builder(
      itemCount: 50,
      itemBuilder: (_, index) =>
          SizedBox(height: 60, child: Text('refresh:$refreshes row:$index')));
}

void _emitRefresh() {
  CatalogResponseCache.instance.revision++;
  // ignore: invalid_use_of_protected_member
  CatalogResponseCache.instance.notifyListeners();
}

void main() {
  test('Kids requires an explicit allowlisted age certificate', () {
    MediaItem title(String? certificate) => MediaItem(
        id: 'test',
        type: 'movie',
        name: 'Family Adventure',
        certification: certificate,
        genres: const ['Family', 'Animation']);
    for (final certificate in [
      'G',
      ' PG ',
      'TV-Y',
      'TV-Y7',
      'TV-G',
      'TV-PG',
      'U',
      '0',
      '6',
      '7'
    ]) {
      expect(novaIsChildRated(title(certificate)), isTrue);
    }
    for (final certificate in [
      null,
      '',
      'NR',
      'R',
      'TV-MA',
      'PG-13',
      '12',
      'Unrated'
    ]) {
      expect(novaIsChildRated(title(certificate)), isFalse,
          reason:
              'Family genre alone must never classify an unrated/adult title as safe');
    }
  });

  test('NOVA dock preserves logical order and usable target height', () {
    expect(noorDockTabsFor(rtl: false).map((tab) => tab.id),
        ['home', 'anime', 'kids', 'library', 'settings']);
    expect(noorDockTabsFor(rtl: true).map((tab) => tab.id),
        noorDockTabsFor(rtl: false).map((tab) => tab.id));
    for (final size in [
      const Size(320, 700),
      const Size(400, 900),
      const Size(700, 360),
      const Size(800, 1000)
    ]) {
      final sizing = glassDockSizing(viewport: size);
      expect(sizing.tabHeight, greaterThanOrEqualTo(44));
      expect(sizing.barWidth, lessThanOrEqualTo(size.width));
    }
  });

  for (final direction in TextDirection.values) {
    for (final brightness in Brightness.values) {
      for (final width in [320.0, 900.0]) {
        testWidgets('browse layout $direction $brightness $width at 200%',
            (tester) async {
          tester.view.physicalSize = Size(width, 1000);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final api = NoorApi();
          final app = AppState(api, _SearchRepository(api))
            ..english = direction == TextDirection.ltr;
          await tester.pumpWidget(ChangeNotifierProvider<AppState>.value(
              value: app,
              child: MaterialApp(
                  theme: ThemeData(brightness: brightness),
                  home: MediaQuery(
                      data: MediaQueryData(
                          size: Size(width, 1000),
                          textScaler: const TextScaler.linear(2),
                          disableAnimations: true),
                      child: Directionality(
                          textDirection: direction,
                          child: const Scaffold(body: LibraryPage()))))));
          await tester.pump();
          expect(tester.takeException(), isNull);
          await tester.drag(
              find.byType(CustomScrollView), const Offset(0, -500));
          await tester.pump();
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
          app.dispose();
        });
      }
    }
  }

  testWidgets('dock mirrors physically once and labels stay visible',
      (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Widget host(TextDirection direction) => MaterialApp(
        home: Directionality(
            textDirection: direction,
            child: Scaffold(
                body: Align(
                    alignment: Alignment.bottomCenter,
                    child: GlassDock(
                        tabs: noorDockTabsFor(
                            rtl: direction == TextDirection.rtl),
                        activeId: 'home',
                        onTabSelected: (_) {},
                        reduceMotion: true)))));
    await tester.pumpWidget(host(TextDirection.ltr));
    await tester.pump();
    final ltrHome = tester.getCenter(find.byIcon(LucideIcons.house)).dx;
    final ltrSettings = tester.getCenter(find.byIcon(LucideIcons.settings)).dx;
    expect(ltrHome, lessThan(ltrSettings));
    expect(find.text('Home'), findsOneWidget);
    await tester.pumpWidget(host(TextDirection.rtl));
    await tester.pump();
    expect(tester.getCenter(find.byIcon(LucideIcons.house)).dx,
        greaterThan(tester.getCenter(find.byIcon(LucideIcons.settings)).dx));
    expect(find.text('الرئيسية'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('expanded Library dock keeps Search beside the five tabs',
      (tester) async {
    tester.view.physicalSize = const Size(320, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
            data: const MediaQueryData(
                size: Size(320, 844),
                textScaler: TextScaler.linear(2),
                disableAnimations: true),
            child: Scaffold(
                body: Align(
                    alignment: Alignment.bottomCenter,
                    child: GlassDock(
                      tabs: noorDockTabsFor(rtl: false),
                      activeId: 'library',
                      onTabSelected: (_) {},
                      onSearch: () {},
                      searchLabel: 'Search',
                      showSearchExpanded: true,
                      reduceMotion: true,
                    ))))));
    await tester.pump();
    expect(find.byIcon(LucideIcons.search), findsOneWidget);
    expect(find.byKey(const ValueKey('dock-tab-library')), findsOneWidget);
    final capsule = tester.getRect(
      find.byKey(const ValueKey('expanded-dock-capsule')),
    );
    final search = tester.getRect(
      find.byKey(const ValueKey('expanded-dock-search-button')),
    );
    expect(search.height, capsule.height);
    expect(search.center.dy, capsule.center.dy);
    expect(search.left - capsule.right, 8);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(MaterialApp(
        home: Directionality(
            textDirection: TextDirection.rtl,
            child: MediaQuery(
                data: const MediaQueryData(
                    size: Size(320, 844),
                    textScaler: TextScaler.linear(2),
                    disableAnimations: true),
                child: Scaffold(
                    body: Align(
                        alignment: Alignment.bottomCenter,
                        child: GlassDock(
                          tabs: noorDockTabsFor(rtl: true),
                          activeId: 'library',
                          onTabSelected: (_) {},
                          onSearch: () {},
                          searchLabel: 'بحث',
                          showSearchExpanded: true,
                          reduceMotion: true,
                        )))))));
    await tester.pump();
    expect(
      tester.getCenter(find.byIcon(LucideIcons.search)).dx,
      lessThan(
          tester.getCenter(find.byKey(const ValueKey('dock-tab-library'))).dx),
    );
    final rtlCapsule = tester.getRect(
      find.byKey(const ValueKey('expanded-dock-capsule')),
    );
    final rtlSearch = tester.getRect(
      find.byKey(const ValueKey('expanded-dock-search-button')),
    );
    expect(rtlSearch.height, rtlCapsule.height);
    expect(rtlSearch.center.dy, rtlCapsule.center.dy);
    expect(rtlCapsule.left - rtlSearch.right, 8);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Library pins its compact header and uses a poster grid',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = NoorApi();
    final app = AppState(api, _SearchRepository(api))..english = true;
    app.watchlist = [
      for (var i = 0; i < 9; i++)
        MediaItem(id: 'item-$i', type: 'movie', name: 'Film $i'),
    ];
    await tester.pumpWidget(ChangeNotifierProvider<AppState>.value(
        value: app,
        child: MaterialApp(home: const Scaffold(body: LibraryPage()))));
    await tester.pump();
    expect(find.byType(SliverAppBar), findsOneWidget);
    for (var index = 0; index < 3; index++) {
      expect(find.byKey(ValueKey('library-segment-$index')), findsOneWidget);
    }
    expect(find.byType(PopupMenuButton<String>), findsOneWidget);
    expect(find.byType(PosterCard), findsNWidgets(9));
    final title = tester.widget<Text>(find
        .byWidgetPredicate(
          (widget) =>
              widget is Text && (widget.data?.startsWith('Film ') ?? false),
        )
        .first);
    expect(title.maxLines, 1);
    final grid = tester.widget<SliverGrid>(find.byType(SliverGrid));
    expect(
      (grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount)
          .crossAxisCount,
      3,
    );
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.ancestor(
      of: find.text('Title'),
      matching: find.byType(CheckedPopupMenuItem<String>),
    ));
    await tester.pump();
    expect(app.webSettings['librarySort'], 'title');
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -520));
    await tester.pump();
    expect(find.text('My library'), findsOneWidget);
    for (var index = 0; index < 3; index++) {
      expect(find.byKey(ValueKey('library-segment-$index')), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    app.dispose();
  });

  testWidgets('Library keeps Arabic counts on one line at large text',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = NoorApi();
    final app = AppState(api, _SearchRepository(api))..english = false;
    app.watchlist = [
      for (var i = 0; i < 1000; i++)
        MediaItem(id: 'arabic-$i', type: 'movie', name: 'عنوان العمل $i'),
    ];
    await tester.pumpWidget(ChangeNotifierProvider<AppState>.value(
      value: app,
      child: MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            textScaler: TextScaler.linear(2),
          ),
          child: const Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: LibraryPage()),
          ),
        ),
      ),
    ));
    await tester.pump();

    final segment = tester.widget<Text>(find.text('قائمتي · 1000'));
    expect(segment.maxLines, 1);
    expect(segment.softWrap, isFalse);
    expect(
      find.ancestor(
        of: find.text('قائمتي · 1000'),
        matching: find.byType(FittedBox),
      ),
      findsNothing,
    );
    final grid = tester.widget<SliverGrid>(find.byType(SliverGrid));
    expect(
      (grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount)
          .crossAxisCount,
      lessThan(3),
    );
    expect(
      (tester.getCenter(find.byKey(const ValueKey('library-search-field'))) -
              tester
                  .getCenter(find.byKey(const ValueKey('library-sort-button'))))
          .dy,
      lessThan(1),
    );
    final bookmark = find.byWidgetPredicate((widget) {
      final key = widget.key;
      return key is ValueKey<String> &&
          key.value.startsWith('library-watchlist-bookmark-arabic-');
    });
    expect(bookmark, findsWidgets);
    expect(
      tester.getSize(bookmark.first),
      const Size(44, 44),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    app.dispose();
  });

  testWidgets(
      'cache refresh coalesces and defers hidden pages without resetting scroll',
      (tester) async {
    final visible = ValueNotifier(true);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: ValueListenableBuilder<bool>(
                valueListenable: visible,
                builder: (_, enabled, child) =>
                    TickerMode(enabled: enabled, child: child!),
                child: const _RefreshProbe()))));
    await tester.drag(find.byType(ListView), const Offset(0, -360));
    await tester.pumpAndSettle();
    final scroll =
        tester.state<ScrollableState>(find.byType(Scrollable)).position;
    final offset = scroll.pixels;
    _emitRefresh();
    _emitRefresh();
    _emitRefresh();
    await tester.pump(const Duration(milliseconds: 400));
    expect(
        tester.state<_RefreshProbeState>(find.byType(_RefreshProbe)).refreshes,
        1);
    expect(scroll.pixels, offset);
    visible.value = false;
    await tester.pump();
    _emitRefresh();
    await tester.pump(const Duration(milliseconds: 400));
    expect(
        tester.state<_RefreshProbeState>(find.byType(_RefreshProbe)).refreshes,
        1);
    visible.value = true;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(
        tester.state<_RefreshProbeState>(find.byType(_RefreshProbe)).refreshes,
        2);
    expect(scroll.pixels, offset);
    await tester.pumpWidget(const SizedBox());
    visible.dispose();
    _emitRefresh(); // Removed listeners cannot call disposed page state.
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
  });

  testWidgets('clearing search invalidates an older network response',
      (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = NoorApi();
    final repository = _SearchRepository(api);
    final app = AppState(api, repository)..english = true;
    await tester.pumpWidget(ChangeNotifierProvider<AppState>.value(
        value: app,
        child: const MaterialApp(home: Scaffold(body: SearchSheet()))));
    await tester.enterText(find.byType(TextField), 'slow query');
    await tester.pump(const Duration(milliseconds: 400));
    expect(repository.pending.length, 2);
    await tester.enterText(find.byType(TextField), '');
    for (final response in repository.pending.values) {
      response.complete(
          [const MediaItem(id: 'stale', type: 'movie', name: 'Stale result')]);
    }
    await tester.pump();
    expect(find.text('Stale result'), findsNothing);
    expect(find.byType(NovaBrowseDestination), findsWidgets);
    expect(find.byType(NovaBrowseSkeleton), findsNothing);
    await tester.pumpWidget(const SizedBox());
    app.dispose();
  });
}
