import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Presentation-only protocol. Flutter remains the source of tab and route state.
class IosChromeCapabilities {
  const IosChromeCapabilities({
    required this.osMajor,
    required this.systemGlassAvailable,
    required this.nativeChromeAvailable,
    this.phoneIdiom = false,
  });

  final int osMajor;
  final bool systemGlassAvailable;
  final bool nativeChromeAvailable;
  final bool phoneIdiom;

  static const unsupported = IosChromeCapabilities(
    osMajor: 0,
    systemGlassAvailable: false,
    nativeChromeAvailable: false,
    phoneIdiom: false,
  );

  factory IosChromeCapabilities.fromMap(Map<Object?, Object?> value) =>
      IosChromeCapabilities(
        osMajor: value['osMajor'] is int ? value['osMajor'] as int : 0,
        systemGlassAvailable: value['systemGlassAvailable'] == true,
        nativeChromeAvailable: value['nativeChromeAvailable'] == true,
        phoneIdiom: value['phoneIdiom'] == true,
      );
}

class IosChromeTab {
  const IosChromeTab({
    required this.id,
    required this.label,
    this.enabled = true,
  });

  final String id;
  final String label;
  final bool enabled;

  Map<String, Object> toMap() => {
        'id': id,
        'label': label,
        'enabled': enabled,
      };
}

/// The only detail actions that the scene overlay may report to Flutter.
abstract final class IosDetailActionId {
  static const back = 'detail.back';
  static const share = 'detail.share';
  static const sources = 'detail.sources';
  static const list = 'detail.list';
  static const track = 'detail.track';

  static const all = {back, share, sources, list, track};
}

class IosDetailMenuAction {
  const IosDetailMenuAction({
    required this.id,
    required this.label,
    this.enabled = true,
  }) : assert(id == IosDetailActionId.sources ||
            id == IosDetailActionId.list ||
            id == IosDetailActionId.track);

  final String id;
  final String label;
  final bool enabled;

  Map<String, Object> toMap() => {
        'id': id,
        'label': label,
        'enabled': enabled,
      };
}

class IosDetailChrome {
  const IosDetailChrome({
    required this.backLabel,
    required this.shareLabel,
    required this.moreLabel,
    required this.menu,
    this.shareEnabled = true,
  });

  final String backLabel;
  final String shareLabel;
  final String moreLabel;
  final List<IosDetailMenuAction> menu;
  final bool shareEnabled;

  Map<String, Object> toMap() => {
        'backLabel': backLabel,
        'shareLabel': shareLabel,
        'moreLabel': moreLabel,
        'shareEnabled': shareEnabled,
        'menu': menu.map((action) => action.toMap()).toList(growable: false),
      };

  Set<String> get enabledActions => {
        IosDetailActionId.back,
        if (shareEnabled) IosDetailActionId.share,
        for (final action in menu)
          if (action.enabled) action.id,
      };
}

/// Library-only controls rendered in the iOS 26 scene overlay. Flutter keeps
/// ownership of the selected view, query, sort setting, and destinations.
class IosLibraryChrome {
  const IosLibraryChrome({
    required this.title,
    required this.segmentLabels,
    required this.selectedSegment,
    required this.searchPlaceholder,
    required this.searchQuery,
    required this.sortLabel,
    required this.sortValue,
    required this.sortOptions,
    required this.downloadLabel,
    required this.menuLabel,
    required this.openTorrentLabel,
    this.watchPartyLabel,
    required this.watchPartyVisible,
  });

  final String title;
  final List<String> segmentLabels;
  final int selectedSegment;
  final String searchPlaceholder;
  final String searchQuery;
  final String sortLabel;
  final String sortValue;
  final List<IosLibrarySortOption> sortOptions;
  final String downloadLabel;
  final String menuLabel;
  final String openTorrentLabel;
  final String? watchPartyLabel;
  final bool watchPartyVisible;

  Map<String, Object?> toMap() => {
        'title': title,
        'segmentLabels': segmentLabels,
        'selectedSegment': selectedSegment,
        'searchPlaceholder': searchPlaceholder,
        'searchQuery': searchQuery,
        'sortLabel': sortLabel,
        'sortValue': sortValue,
        'sortOptions': sortOptions.map((option) => option.toMap()).toList(),
        'downloadLabel': downloadLabel,
        'menuLabel': menuLabel,
        'openTorrentLabel': openTorrentLabel,
        'watchPartyLabel': watchPartyLabel,
        'watchPartyVisible': watchPartyVisible,
      };

  Set<String> get actionIds => {
        'library.segment',
        'library.query',
        'library.sort',
        'library.downloads',
        'library.openTorrent',
        if (watchPartyVisible) 'library.watchParty',
      };
}

class IosLibrarySortOption {
  const IosLibrarySortOption({required this.id, required this.label});

  final String id;
  final String label;

  Map<String, Object> toMap() => {'id': id, 'label': label};
}

class IosChromePresentation {
  const IosChromePresentation({
    required this.revision,
    required this.selectedId,
    required this.tabs,
    required this.visible,
    this.minimized = false,
    required this.locale,
    required this.rtl,
    required this.dark,
    required this.active,
    this.searchVisible = false,
    this.compactSearchVisible = false,
    this.expandedSearchVisible = false,
    this.searchLabel = '',
    this.partyJoinVisible = false,
    this.partyJoinLabel = '',
    this.detail,
    this.library,
  });

  final int revision;
  final String selectedId;
  final List<IosChromeTab> tabs;
  final bool visible;
  final bool minimized;
  final String locale;
  final bool rtl;
  final bool dark;
  final bool active;
  final bool searchVisible;
  final bool compactSearchVisible;
  final bool expandedSearchVisible;
  final String searchLabel;
  final bool partyJoinVisible;
  final String partyJoinLabel;
  final IosDetailChrome? detail;
  final IosLibraryChrome? library;

  Map<String, Object?> toMap() => {
        'revision': revision,
        'selectedId': selectedId,
        'tabs': tabs.map((tab) => tab.toMap()).toList(growable: false),
        'visible': visible,
        'minimized': minimized,
        'locale': locale,
        'rtl': rtl,
        'dark': dark,
        'active': active,
        'searchVisible': searchVisible,
        'compactSearchVisible': compactSearchVisible,
        'expandedSearchVisible': expandedSearchVisible,
        'searchLabel': searchLabel,
        'partyJoinVisible': partyJoinVisible,
        'partyJoinLabel': partyJoinLabel,
        'detail': detail?.toMap(),
        'library': library?.toMap(),
      };
}

/// MainShell owns this bridge and validates native intents before changing
/// Flutter navigation or route state.
class IosChromeBridge {
  IosChromeBridge({MethodChannel? channel, bool? isIOS})
      : _channel = channel ?? const MethodChannel('nova/ios_chrome/v1'),
        _isIOS =
            isIOS ?? (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS);

  final MethodChannel _channel;
  final bool _isIOS;
  bool _disposed = false;
  int _latestRevision = -1;
  bool _tabsVisible = false;
  Set<String> _enabledTabs = const {};
  bool _searchVisible = false;
  bool _partyJoinVisible = false;
  Set<String> _detailActions = const {};
  Set<String> _libraryActions = const {};
  IosChromeCapabilities? _capabilities;
  void Function(String id, int revision)? onSelectIntent;
  void Function(String id, int revision, Map<Object?, Object?>? payload)?
      onActionIntent;

  Future<IosChromeCapabilities> capabilities() async {
    if (!_isIOS || _disposed) return IosChromeCapabilities.unsupported;
    try {
      final result = await _channel.invokeMapMethod<Object?, Object?>(
        'getCapabilities',
      );
      _capabilities = result == null
          ? IosChromeCapabilities.unsupported
          : IosChromeCapabilities.fromMap(result);
      return _capabilities!;
    } on MissingPluginException {
      _capabilities = IosChromeCapabilities.unsupported;
      return IosChromeCapabilities.unsupported;
    } on PlatformException {
      _capabilities = IosChromeCapabilities.unsupported;
      return IosChromeCapabilities.unsupported;
    }
  }

  Future<bool> publish(IosChromePresentation state) async {
    if (!_isIOS ||
        _disposed ||
        _capabilities?.nativeChromeAvailable != true ||
        _capabilities!.systemGlassAvailable != true ||
        _capabilities!.osMajor < 26 ||
        state.revision <= _latestRevision) {
      return false;
    }
    try {
      _latestRevision = state.revision;
      _tabsVisible = state.visible && state.active;
      _enabledTabs = _tabsVisible
          ? {
              for (final tab in state.tabs)
                if (tab.enabled) tab.id
            }
          : const {};
      _searchVisible = state.visible &&
          state.active &&
          (state.searchVisible || state.compactSearchVisible);
      _partyJoinVisible =
          state.visible && state.active && state.partyJoinVisible;
      _detailActions = state.active && state.detail != null
          ? state.detail!.enabledActions
          : const {};
      final libraryVisible = state.visible &&
          state.active &&
          state.selectedId == 'library' &&
          state.library != null;
      _libraryActions = libraryVisible ? state.library!.actionIds : const {};
      await _channel.invokeMethod<void>('setPresentation', state.toMap());
      return true;
    } on MissingPluginException {
      _clearFailedRevision(state.revision);
      return false;
    } on PlatformException {
      _clearFailedRevision(state.revision);
      return false;
    }
  }

  void _clearFailedRevision(int revision) {
    if (revision != _latestRevision) return;
    _tabsVisible = false;
    _enabledTabs = const {};
    _searchVisible = false;
    _partyJoinVisible = false;
    _detailActions = const {};
    _libraryActions = const {};
  }

  void listenForIntents() {
    if (!_isIOS || _disposed || _capabilities?.nativeChromeAvailable != true) {
      return;
    }
    _channel.setMethodCallHandler((call) async {
      if (call.method != 'selectIntent' && call.method != 'actionIntent') {
        return;
      }
      final args = call.arguments;
      if (args is! Map) return;
      final id = args['id'];
      final revision = args['revision'];
      final rawPayload = args['payload'];
      if (id is String && revision is int && revision == _latestRevision) {
        if (call.method == 'selectIntent' &&
            _tabsVisible &&
            _enabledTabs.contains(id)) {
          onSelectIntent?.call(id, revision);
        } else if (call.method == 'actionIntent' &&
            id == 'search' &&
            _searchVisible) {
          onActionIntent?.call(id, revision, null);
        } else if (call.method == 'actionIntent' &&
            id == 'watchParty.join' &&
            _partyJoinVisible) {
          onActionIntent?.call(id, revision, null);
        } else if (call.method == 'actionIntent' &&
            _detailActions.contains(id)) {
          onActionIntent?.call(id, revision, null);
        } else if (call.method == 'actionIntent' &&
            _libraryActions.contains(id)) {
          final payload =
              rawPayload is Map ? Map<Object?, Object?>.from(rawPayload) : null;
          final valid = switch (id) {
            'library.segment' => payload?['index'] is int &&
                (payload!['index'] as int) >= 0 &&
                (payload['index'] as int) < 3,
            'library.query' => payload?['query'] is String,
            'library.sort' =>
              const {'recent', 'title', 'year'}.contains(payload?['value']),
            'library.downloads' ||
            'library.openTorrent' ||
            'library.watchParty' =>
              payload == null,
            _ => false,
          };
          if (valid) onActionIntent?.call(id, revision, payload);
        }
      }
    });
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    onSelectIntent = null;
    onActionIntent = null;
    _libraryActions = const {};
    if (!_isIOS) return;
    _channel.setMethodCallHandler(null);
    try {
      await _channel.invokeMethod<void>('dispose');
    } on MissingPluginException {
      // Existing Flutter chrome remains the safe fallback.
    } on PlatformException {
      // Existing Flutter chrome remains the safe fallback.
    }
  }
}
