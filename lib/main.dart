import 'dart:async';
import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/services.dart';
import 'account.dart';
import 'api.dart';
import 'auth_page.dart';
import 'friends_page.dart';
import 'about_page.dart';
import 'intro.dart';
import 'photo.dart';
import 'profile_page.dart';
import 'setup_guide.dart';
const _channel = MethodChannel('reel_counter/native');

TextStyle anton({
  double? fontSize,
  double? letterSpacing,
  Color? color,
}) =>
    TextStyle(
      fontFamily: 'Anton',
      fontSize: fontSize,
      letterSpacing: letterSpacing,
      color: color,
    );

TextStyle grotesk({
  double? fontSize,
  FontWeight? fontWeight,
  double? letterSpacing,
  Color? color,
}) =>
    TextStyle(
      fontFamily: 'SpaceGrotesk',
      fontSize: fontSize,
      fontWeight: fontWeight,
      letterSpacing: letterSpacing,
      color: color,
    );

TextStyle brush({double? fontSize, double? letterSpacing, Color? color}) =>
    TextStyle(
      fontFamily: 'PermanentMarker',
      fontSize: fontSize,
      letterSpacing: letterSpacing,
      color: color,
    );

TextStyle wide({
  double? fontSize,
  FontWeight? fontWeight,
  double? letterSpacing,
  Color? color,
}) =>
    TextStyle(
      fontFamily: 'Montserrat',
      fontSize: fontSize,
      fontWeight: fontWeight,
      letterSpacing: letterSpacing,
      color: color,
    );

// ---------------- Formatting ----------------

String formatDistance(double cm) {
  if (cm < 100) return '${cm.toStringAsFixed(0)} cm';
  final m = cm / 100;
  if (m < 1000) return '${m.toStringAsFixed(m < 10 ? 2 : 1)} m';
  final km = m / 1000;
  return '${km.toStringAsFixed(km < 10 ? 2 : 1)} km';
}

String formatDistanceShort(double cm) {
  if (cm < 100) return '${cm.round()}cm';
  final m = cm / 100;
  if (m < 1000) return '${m.toStringAsFixed(m < 10 ? 1 : 0)}m';
  final km = m / 1000;
  return '${km.toStringAsFixed(km < 10 ? 1 : 0)}km';
}

// ---------------- Themes ----------------

enum ThemeStyle { standard, cyber, forest, ocean }

class AppTheme {
  final String id;
  final String label;
  final ThemeData data;
  final Color reelBar;
  final Color distBar;
  final List<Color>? reelGradient; // optional gradient for the reel bars
  final List<Color>? distGradient; // optional gradient for the distance bars
  final ThemeStyle style;

  const AppTheme({
    required this.id,
    required this.label,
    required this.data,
    required this.reelBar,
    required this.distBar,
    required this.style,
    this.reelGradient,
    this.distGradient,
  });
}

// Cyber Night palette (electric blue and violet)
const _cNavy = Color(0xFF00033D);
const _cNavyDeep = Color(0xFF01021F);
const _cIndigo = Color(0xFF0600AB);
const _cBlue = Color(0xFF0033FF);
const _cViolet = Color(0xFF977DFF);
const _cPink = Color(0xFFFFCCF2);
const _cLight = Color(0xFFF2E6EE);
const _cDanger = Color(0xFFFF6B8A);

// Forest Lime palette
const _fCream = Color(0xFFFFFDEE);
const _fMint = Color(0xFFE2FBCE);
const _fLime = Color(0xFFE3EF26);
const _fTeal = Color(0xFF076653);
const _fDark = Color(0xFF0C342C);
const _fDeep = Color(0xFF06231D);
// Ocean palette
const _oIce = Color(0xFFC8F1FA);
const _oSky = Color(0xFF8EDDEE);
const _oCyan = Color(0xFF00B8D9);
const _oBlue = Color(0xFF0077B6);
const _oNavy = Color(0xFF02025E);
const _oDeep = Color(0xFF010140);

// Shared motion and input styling, applied on top of every theme.
// Pages slide in from the right and can be swiped back from the left edge.
const _motion = PageTransitionsTheme(builders: {
  TargetPlatform.android: CupertinoPageTransitionsBuilder(),
  TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
});

ThemeData _polish(ThemeData d) {
  final cs = d.colorScheme;
  final radius = BorderRadius.circular(16);
  return d.copyWith(
    pageTransitionsTheme: _motion,
    bottomSheetTheme: d.bottomSheetTheme.copyWith(
      showDragHandle: true,
      backgroundColor: cs.surface,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: cs.onSurface.withValues(alpha: 0.07),
      border: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide.none),
      enabledBorder:
          OutlineInputBorder(borderRadius: radius, borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: cs.primary, width: 1.5),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}

AppTheme _buildDefault() {
  final data = ThemeData(
    colorSchemeSeed: Colors.deepPurple,
    brightness: Brightness.dark,
    useMaterial3: true,
  );
  return AppTheme(
    id: 'default',
    label: 'Default',
    data: _polish(data),
    reelBar: data.colorScheme.primary,
    distBar: data.colorScheme.tertiary,
    style: ThemeStyle.standard,
  );
}

AppTheme _buildCyber() {
  const scheme = ColorScheme.dark(
    primary: _cViolet,
    onPrimary: _cNavy,
    secondary: _cPink,
    onSecondary: _cNavy,
    tertiary: _cPink,
    onTertiary: _cNavy,
    surface: _cNavy,
    onSurface: _cLight,
    error: _cDanger,
    onError: _cNavy,
    primaryContainer: _cIndigo,
    onPrimaryContainer: _cLight,
    errorContainer: Color(0xFF3A0F2A),
    onErrorContainer: _cLight,
  );
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: _cNavy,
  );
  final data = base.copyWith(
    textTheme: base.textTheme.apply(
      fontFamily: 'SpaceGrotesk',
      bodyColor: _cLight,
      displayColor: _cLight,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      foregroundColor: _cViolet,
      titleTextStyle: anton(fontSize: 24, letterSpacing: 2, color: _cLight),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: _cViolet,
        foregroundColor: _cNavy,
        shape: const StadiumBorder(),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: _cViolet,
        side: BorderSide(color: _cViolet.withValues(alpha: 0.6), width: 1),
        shape: const StadiumBorder(),
      ),
    ),
  );
  return AppTheme(
    id: 'neon', // keeps your saved choice working
    label: 'Cyber Night',
    data: _polish(data),
    reelBar: _cViolet,
    distBar: _cPink,
    reelGradient: const [_cViolet, _cBlue],
    distGradient: const [_cPink, _cViolet],
    style: ThemeStyle.cyber,
  );
}

AppTheme _buildForest() {
  const scheme = ColorScheme.dark(
    primary: _fLime,
    onPrimary: _fDeep,
    secondary: _fMint,
    onSecondary: _fDeep,
    tertiary: _fMint,
    onTertiary: _fDeep,
    surface: _fDark,
    onSurface: _fMint,
    error: Color(0xFFFF8A70),
    onError: _fDeep,
    primaryContainer: _fTeal,
    onPrimaryContainer: _fCream,
    errorContainer: Color(0xFF4A2220),
    onErrorContainer: _fCream,
  );
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: _fDeep,
  );
  final data = base.copyWith(
    textTheme: base.textTheme.apply(
      fontFamily: 'SpaceGrotesk',
      bodyColor: _fMint,
      displayColor: _fCream,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      foregroundColor: _fLime,
      titleTextStyle: grotesk(
          fontSize: 22, fontWeight: FontWeight.bold, color: _fCream),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: _fLime,
        foregroundColor: _fDeep,
        shape: const StadiumBorder(),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: _fLime,
        side: BorderSide(color: _fLime.withValues(alpha: 0.6), width: 1),
        shape: const StadiumBorder(),
      ),
    ),
  );
  return AppTheme(
    id: 'forest',
    label: 'Forest Lime',
    data: _polish(data),
    reelBar: _fLime,
    distBar: _fMint,
    style: ThemeStyle.forest,
  );
}



AppTheme _buildOcean() {
  const scheme = ColorScheme.dark(
    primary: _oCyan,
    onPrimary: _oDeep,
    secondary: _oSky,
    onSecondary: _oDeep,
    tertiary: _oSky,
    onTertiary: _oDeep,
    surface: _oNavy,
    onSurface: _oIce,
    error: Color(0xFFFF8A9B),
    onError: _oDeep,
    primaryContainer: _oBlue,
    onPrimaryContainer: _oIce,
    errorContainer: Color(0xFF4A1230),
    onErrorContainer: _oIce,
  );
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: _oDeep,
  );
  final data = base.copyWith(
    textTheme: base.textTheme.apply(
      fontFamily: 'Montserrat',
      bodyColor: _oIce,
      displayColor: _oIce,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      foregroundColor: _oSky,
      titleTextStyle: brush(fontSize: 26, color: _oIce),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: _oCyan,
        foregroundColor: _oDeep,
        shape: const StadiumBorder(),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: _oCyan,
        side: BorderSide(color: _oCyan.withValues(alpha: 0.6), width: 1),
        shape: const StadiumBorder(),
      ),
    ),
  );
  return AppTheme(
    id: 'ocean',
    label: 'Ocean Gradient',
    data: _polish(data),
    reelBar: _oCyan,
    distBar: _oSky,
    reelGradient: const [_oIce, _oCyan],
    distGradient: const [_oSky, _oBlue],
    style: ThemeStyle.ocean,
  );
}

final List<AppTheme> appThemes = [
  _buildDefault(),
  _buildCyber(),
  _buildForest(),
  _buildOcean(),
];

// ---------------- App ----------------

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // On log out, forget who was logged in and delete friends' photos.
  Api.instance.logoutHooks.add(() async {
    Account.instance.clear();
    await PhotoCache.instance.clear();
  });
  await Api.instance.load();
  runApp(const ReelCounterApp());
}

/// Asks for a daily limit from 1 to 1000. Null if cancelled.
Future<int?> askDailyLimit(BuildContext context, int current) =>
    showDialog<int>(
        context: context, builder: (_) => _LimitDialog(current: current));

class _LimitDialog extends StatefulWidget {
  final int current;
  const _LimitDialog({required this.current});

  @override
  State<_LimitDialog> createState() => _LimitDialogState();
}

class _LimitDialogState extends State<_LimitDialog> {
  // Owned here, so it lives exactly as long as the dialog (including its
  // closing animation).
  late final _text = TextEditingController(text: '${widget.current}')
    ..selection = TextSelection(
        baseOffset: 0, extentOffset: '${widget.current}'.length);
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() {
    final v = int.tryParse(_text.text.trim());
    if (v == null || v < 1 || v > 1000) {
      setState(() => _error = 'Enter a number from 1 to 1000');
      return;
    }
    Navigator.pop(context, v);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Daily limit'),
      content: TextField(
        controller: _text,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(4),
        ],
        onSubmitted: (_) => _save(),
        decoration: InputDecoration(
          suffixText: 'reels a day',
          errorText: _error,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}

class ReelCounterApp extends StatefulWidget {
  const ReelCounterApp({super.key});

  @override
  State<ReelCounterApp> createState() => _ReelCounterAppState();
}

class _ReelCounterAppState extends State<ReelCounterApp> {
  AppTheme _theme = appThemes.first;
  // The opening animation plays once per app start, not when coming back
  // from the background (this state survives that).
  bool _introDone = false;
  final _navigator = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    _loadTheme();
    Api.instance.loggedIn.addListener(_onLogin);
  }

  @override
  void dispose() {
    Api.instance.loggedIn.removeListener(_onLogin);
    super.dispose();
  }

  // Logging out (or the login expiring) closes any open screens, so the
  // login page isn't hidden behind Friends or Profile.
  void _onLogin() {
    if (!Api.instance.loggedIn.value) {
      _navigator.currentState?.popUntil((r) => r.isFirst);
    }
  }

  Future<void> _loadTheme() async {
    try {
      final id = await _channel.invokeMethod<String>('getTheme');
      final found = appThemes.where((t) => t.id == id);
      if (found.isNotEmpty && mounted) setState(() => _theme = found.first);
    } on PlatformException catch (e) {
      debugPrint('getTheme failed: $e');
    }
  }

  Future<void> _setTheme(AppTheme t) async {
    setState(() => _theme = t);
    try {
      await _channel.invokeMethod('setTheme', {'id': t.id});
    } on PlatformException catch (e) {
      debugPrint('setTheme failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigator,
      title: 'Reelpoka',
      debugShowCheckedModeBanner: false,
      theme: _theme.data,
      themeAnimationDuration: const Duration(milliseconds: 400),
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 450),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        child: _introDone
            ? ValueListenableBuilder<bool>(
                key: const ValueKey('app'),
                valueListenable: Api.instance.loggedIn,
                builder: (_, loggedIn, _) => AnimatedSwitcher(
                  duration: const Duration(milliseconds: 450),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  child: loggedIn
                      ? HomePage(
                          key: const ValueKey('home'),
                          theme: _theme,
                          onThemeChanged: _setTheme,
                        )
                      : const AuthPage(key: ValueKey('auth')),
                ),
              )
            : IntroScreen(
                key: const ValueKey('intro'),
                onDone: () => setState(() => _introDone = true),
              ),
      ),
    );
  }
}

class HomePage extends StatefulWidget {
  final AppTheme theme;
  final ValueChanged<AppTheme> onThemeChanged;
  const HomePage({super.key, required this.theme, required this.onThemeChanged});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  int _count = 0;
  int _limit = 50;
  bool _limitEnabled = false;
  bool _serviceEnabled = true; // assume on until checked, so the banner doesn't flash
  List<int> _history = List.filled(7, 0);
  List<double> _distHistory = List.filled(7, 0.0);
  double _distToday = 0;
  double _distWeek = 0;
  double _distTotal = 0;
  Timer? _timer;
  int _requests = 0; // friend requests waiting, shown on the Friends button

  // ---- server sync ----
  String? _syncedDay;
  int? _syncedCount;
  double? _syncedDist;
  DateTime _lastSyncTry = DateTime.fromMillisecondsSinceEpoch(0);
  bool _syncing = false;
  bool _syncFailed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh(forceSync: true);
    _loadMe();
    _loadRequests();
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _refresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refresh(forceSync: true);
      _loadRequests();
    }
  }

  Future<void> _refresh({bool forceSync = false}) async {
    try {
      final count = await _channel.invokeMethod<int>('getTodayCount') ?? 0;
      final limit = await _channel.invokeMethod<int>('getLimit') ?? 50;
      final limitEnabled =
          await _channel.invokeMethod<bool>('getLimitEnabled') ?? false;
      final enabled =
          await _channel.invokeMethod<bool>('isServiceEnabled') ?? false;
      final raw =
          await _channel.invokeListMethod<int>('getHistory', {'days': 7});
      final distRaw = await _channel
          .invokeListMethod<double>('getDistanceHistory', {'days': 7});
      final dist =
          await _channel.invokeMapMethod<String, dynamic>('getDistanceStats');
      if (!mounted) return;
      // This runs every 2 seconds. Rebuild only when something changed, so
      // scrolling and animations aren't interrupted for nothing.
      final same = count == _count &&
          limit == _limit &&
          limitEnabled == _limitEnabled &&
          enabled == _serviceEnabled &&
          (raw == null || raw.length != 7 || listEquals(raw, _history)) &&
          (distRaw == null ||
              distRaw.length != 7 ||
              listEquals(distRaw, _distHistory)) &&
          (dist == null ||
              ((dist['today'] as num?)?.toDouble() ?? 0) == _distToday &&
                  ((dist['week'] as num?)?.toDouble() ?? 0) == _distWeek &&
                  ((dist['total'] as num?)?.toDouble() ?? 0) == _distTotal);
      if (same) {
        _sync(force: forceSync);
        return;
      }
      setState(() {
        _count = count;
        _limit = limit;
        _limitEnabled = limitEnabled;
        _serviceEnabled = enabled;
        if (raw != null && raw.length == 7) _history = raw;
        if (distRaw != null && distRaw.length == 7) _distHistory = distRaw;
        if (dist != null) {
          _distToday = (dist['today'] as num?)?.toDouble() ?? 0;
          _distWeek = (dist['week'] as num?)?.toDouble() ?? 0;
          _distTotal = (dist['total'] as num?)?.toDouble() ?? 0;
        }
      });
      _sync(force: forceSync);
    } on PlatformException catch (e) {
      debugPrint('Native call failed: $e');
    }
  }

  Future<void> _sync({bool force = false}) async {
    if (_syncing) return;
    final now = DateTime.now();
    final day = dateKey(now);
    final changed = _syncedDay != day ||
        _syncedCount != _count ||
        _syncedDist == null ||
        (_distToday - _syncedDist!).abs() >= 100; // 1 m
    if (!force && !changed) return;
    if (!force && now.difference(_lastSyncTry).inSeconds < 20) return;

    _syncing = true;
    _lastSyncTry = now;
    final count = _count;
    final dist = _distToday;
    try {
      await Api.instance.syncToday(count, dist);
      _syncedDay = day;
      _syncedCount = count;
      _syncedDist = dist;
      if (mounted && _syncFailed) setState(() => _syncFailed = false);
    } on ApiException catch (e) {
      debugPrint('sync failed: $e');
      if (mounted && !_syncFailed) setState(() => _syncFailed = true);
    } finally {
      _syncing = false;
    }
  }

  Future<void> _loadMe() async {
    try {
      await Account.instance.load();
    } on ApiException catch (e) {
      debugPrint('me failed: $e');
    }
  }

  Future<void> _loadRequests() async {
    try {
      final n = (await Api.instance.incomingRequests()).length;
      if (mounted && n != _requests) setState(() => _requests = n);
    } on ApiException catch (e) {
      debugPrint('requests failed: $e');
    }
  }

  Future<void> _toggleLimit(bool value) async {
    HapticFeedback.selectionClick();
    setState(() => _limitEnabled = value);
    try {
      await _channel.invokeMethod('setLimitEnabled', {'enabled': value});
    } on PlatformException catch (e) {
      debugPrint('setLimitEnabled failed: $e');
    }
  }

  Future<void> _changeLimit(int delta) => _setLimit(_limit + delta);

  Future<void> _typeLimit() async {
    final v = await askDailyLimit(context, _limit);
    if (v != null) await _setLimit(v);
  }

  Future<void> _setLimit(int value) async {
    final newLimit = value.clamp(1, 1000).toInt();
    if (newLimit == _limit) return;
    HapticFeedback.selectionClick();
    setState(() => _limit = newLimit);
    try {
      await _channel.invokeMethod('setLimit', {'limit': newLimit});
    } on PlatformException catch (e) {
      debugPrint('setLimit failed: $e');
    }
  }

  Future<void> _openSetupGuide() async {
    await _open(const SetupGuidePage());
    _refresh(); // hide the banner straight away if it's on now
  }

  Future<void> _open(Widget page) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  Future<void> _openFriends() async {
    await _open(const FriendsPage());
    _loadRequests(); // you may have accepted some
  }

  void _openProfile() => _open(ProfilePage(
        onAbout: () => _open(const AboutPage()),
        onLogout: Api.instance.logout,
      ));

  // ---------- Theme picker ----------

  Future<void> _pickTheme() {
    return showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
              child: Text('Theme', style: Theme.of(ctx).textTheme.titleLarge),
            ),
            for (final t in appThemes)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                leading: _Swatch(a: t.reelBar, b: t.distBar),
                title: Text(t.label),
                trailing: t.id == widget.theme.id
                    ? const Icon(Icons.check_rounded)
                    : null,
                onTap: () {
                  HapticFeedback.selectionClick();
                  widget.onThemeChanged(t);
                  Navigator.pop(ctx);
                },
              ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  // ---------- Themed building blocks ----------

  ThemeStyle get _style => widget.theme.style;

  Widget _panel({required Widget child}) {
    switch (_style) {
      case ThemeStyle.standard:
        return Card(
          margin: EdgeInsets.zero,
          child: Padding(padding: const EdgeInsets.all(18), child: child),
        );
      case ThemeStyle.cyber:
        return Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [_cIndigo, _cNavy],
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: _cViolet.withValues(alpha: 0.35),
              width: 1,
            ),
          ),
          child: child,
        );
      case ThemeStyle.forest:
        return Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: _fTeal.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(24),
          ),
          child: child,
        );
      case ThemeStyle.ocean:
        return Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [_oBlue, _oNavy],
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: _oSky.withValues(alpha: 0.35),
              width: 1,
            ),
          ),
          child: child,
        );
    }
  }

  Widget _heading(String text) {
    switch (_style) {
      case ThemeStyle.cyber:
        return Text(
          text,
          style: anton(fontSize: 18, letterSpacing: 0.8, color: _cViolet),
        );
      case ThemeStyle.forest:
        return Text(
          text,
          style: grotesk(
              fontSize: 18, fontWeight: FontWeight.bold, color: _fLime),
        );
      case ThemeStyle.standard:
        return Text(text, style: Theme.of(context).textTheme.titleMedium);
      case ThemeStyle.ocean:
        return Text(text, style: brush(fontSize: 20, color: _oSky));
    }
  }

  BoxDecoration _background() {
    switch (_style) {
      case ThemeStyle.cyber:
        return const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [_cNavy, _cNavyDeep],
          ),
        );
      case ThemeStyle.forest:
        return const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [_fDark, _fDeep],
          ),
        );
      case ThemeStyle.standard:
        return BoxDecoration(
          color: Theme.of(context).scaffoldBackgroundColor,
        );
      case ThemeStyle.ocean:
        return const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [_oNavy, _oDeep],
          ),
        );
    }
  }

  // Big counter. It rolls up to the new value whenever the count changes.
  // In Cyber Night it gets a vertical gradient (unless the limit is hit).
  Widget _countWidget(TextStyle? style, bool reached) {
    final text = TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: _count.toDouble()),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (_, v, _) => Text('${v.round()}', style: style),
    );
    if (_style == ThemeStyle.cyber && !reached) {
      return ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (rect) => const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_cLight, _cViolet],
        ).createShader(rect),
        child: text,
      );
    }
    return text;
  }

  // The count, wrapped in a progress ring while a daily limit is set.
  Widget _hero(TextStyle? countStyle, bool reached, Color? trackColor) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final number = FittedBox(
      fit: BoxFit.scaleDown,
      child: _countWidget(countStyle, reached),
    );

    if (!_limitEnabled) {
      return Column(
        key: const ValueKey('plain'),
        children: [
          number,
          Text('reels today', style: tt.titleMedium),
        ],
      );
    }

    final progress = (_count / _limit).clamp(0.0, 1.0).toDouble();
    return SizedBox(
      key: const ValueKey('ring'),
      width: 264,
      height: 264,
      child: Stack(
        fit: StackFit.expand,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: progress),
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            builder: (_, v, _) => CircularProgressIndicator(
              value: v,
              strokeWidth: 14,
              strokeCap: StrokeCap.round,
              color: reached ? cs.error : widget.theme.reelBar,
              backgroundColor:
                  trackColor ?? cs.onSurface.withValues(alpha: 0.08),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(40, 36, 40, 44),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(child: number),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: Text(
                    reached ? 'limit reached' : 'of $_limit today',
                    key: ValueKey(reached ? 'r' : '$_limit'),
                    style: tt.titleSmall?.copyWith(
                      color: reached ? cs.error : null,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _limitStepper() {
    final tt = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        children: [
          Row(
            children: [
              _StepButton(
                icon: Icons.remove_rounded,
                onTap: () => _changeLimit(-1),
                onHold: () => _changeLimit(-10),
              ),
              Expanded(
                child: Center(
                  child: Tooltip(
                    message: 'Type a limit',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: _typeLimit,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 4),
                        child: _SlideNumber(
                          value: _limit,
                          style: tt.headlineMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              _StepButton(
                icon: Icons.add_rounded,
                onTap: () => _changeLimit(1),
                onHold: () => _changeLimit(10),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text('Tap the number to type it. Hold − or + to change by 10.',
              textAlign: TextAlign.center, style: tt.bodySmall),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final t = widget.theme;
    final reached = _limitEnabled && _count >= _limit;
    final total = _history.fold<int>(0, (a, b) => a + b);
    final avg = (total / 7).round();
    const fast = Duration(milliseconds: 280);

    final TextStyle? countStyle = switch (_style) {
      ThemeStyle.cyber =>
        anton(fontSize: 112, color: reached ? cs.error : _cLight),
      ThemeStyle.forest => grotesk(
          fontSize: 104,
          fontWeight: FontWeight.bold,
          color: reached ? cs.error : _fCream,
        ),
      ThemeStyle.standard => textTheme.displayLarge?.copyWith(
          fontSize: 96,
          fontWeight: FontWeight.bold,
          color: reached ? cs.error : null,
        ),
      ThemeStyle.ocean => wide(
          fontSize: 104,
          fontWeight: FontWeight.w800,
          color: reached ? cs.error : _oIce,
        ),
    };

    final TextStyle? distStyle = switch (_style) {
      ThemeStyle.cyber => anton(fontSize: 34, color: t.distBar),
      ThemeStyle.forest => grotesk(
          fontSize: 34, fontWeight: FontWeight.bold, color: t.distBar),
      ThemeStyle.standard => textTheme.headlineMedium
          ?.copyWith(fontWeight: FontWeight.bold, color: t.distBar),
      ThemeStyle.ocean =>
        wide(fontSize: 34, fontWeight: FontWeight.w800, color: t.distBar),
    };

    final Color? trackColor = switch (_style) {
      ThemeStyle.cyber => _cIndigo,
      ThemeStyle.forest => _fTeal.withValues(alpha: 0.5),
      ThemeStyle.standard => null,
      ThemeStyle.ocean => _oBlue.withValues(alpha: 0.5),
    };

    return Scaffold(
      appBar: AppBar(
        title: Text(_style == ThemeStyle.cyber ? 'REELPOKA' : 'Reelpoka'),
        actions: [
          IconButton(
            tooltip: 'Theme',
            icon: const Icon(Icons.palette_rounded),
            onPressed: _pickTheme,
          ),
          IconButton(
            tooltip: _requests > 0
                ? 'Friends, $_requests new request${_requests == 1 ? '' : 's'}'
                : 'Friends',
            icon: Badge(
              isLabelVisible: _requests > 0,
              label: Text('$_requests'),
              child: const Icon(Icons.people_alt_rounded),
            ),
            onPressed: _openFriends,
          ),
          ValueListenableBuilder<Me?>(
            valueListenable: Account.instance.me,
            builder: (_, me, _) => Padding(
              padding: const EdgeInsets.only(right: 10),
              child: IconButton(
                tooltip: 'Profile',
                onPressed: _openProfile,
                icon: me == null
                    ? const Icon(Icons.account_circle_rounded, size: 34)
                    : Hero(
                        tag: myPhotoHeroTag,
                        child: ProfilePhoto(
                          userId: me.id,
                          version: me.photo,
                          name: me.username,
                          radius: 17,
                          fullResolution: true,
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
      body: AnimatedContainer(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOut,
        decoration: _background(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics()),
          children: [
            AnimatedSize(
              duration: fast,
              curve: Curves.easeOutCubic,
              child: _serviceEnabled
                  ? const SizedBox(width: double.infinity)
                  : Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      color: cs.errorContainer,
                      child: ListTile(
                        leading: const Icon(Icons.visibility_off_rounded),
                        title: const Text('Counting is paused'),
                        subtitle: const Text(
                            "One switch in Settings. We'll show you how."),
                        onTap: _openSetupGuide,
                        trailing: FilledButton(
                          onPressed: _openSetupGuide,
                          child: const Text('Turn on'),
                        ),
                      ),
                    ),
            ),
            const SizedBox(height: 16),
            Center(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                switchInCurve: Curves.easeOutBack,
                transitionBuilder: (c, a) => FadeTransition(
                  opacity: a,
                  child: ScaleTransition(
                      scale: Tween(begin: 0.9, end: 1.0).animate(a),
                      child: c),
                ),
                child: _hero(countStyle, reached, trackColor),
              ),
            ),
            AnimatedSize(
              duration: fast,
              curve: Curves.easeOutCubic,
              child: Column(
                children: [
                  if (reached)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                          'Reels stay blocked until midnight.',
                          style: TextStyle(color: cs.error)),
                    ),
                  if (_syncFailed)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.cloud_off_rounded,
                              size: 16, color: cs.error),
                          const SizedBox(width: 6),
                          Text('Offline. Friends see your last synced numbers.',
                              style: textTheme.bodySmall
                                  ?.copyWith(color: cs.error)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 28),

            // Reels chart
            _panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _heading('This week'),
                      Text('$avg a day on average',
                          style: textTheme.bodySmall),
                    ],
                  ),
                  const SizedBox(height: 16),
                  WeeklyBarChart(
                    values: _history.map((e) => e.toDouble()).toList(),
                    color: t.reelBar,
                    gradient: t.reelGradient,
                    label: (v) => v.round().toString(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Distance chart
            _panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _heading('Scrolled today'),
                  const SizedBox(height: 6),
                  Text(formatDistance(_distToday), style: distStyle),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _DistanceStat(
                            label: 'Last 7 days', value: _distWeek),
                      ),
                      Expanded(
                        child: _DistanceStat(
                            label: 'All time', value: _distTotal),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  WeeklyBarChart(
                    values: _distHistory,
                    color: t.distBar,
                    gradient: t.distGradient,
                    label: formatDistanceShort,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Limit
            _panel(
              child: Column(
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Daily limit'),
                    subtitle: AnimatedSwitcher(
                      duration: fast,
                      child: Text(
                        _limitEnabled
                            ? 'Reels are blocked after $_limit a day'
                            : 'Reels are counted, never blocked',
                        key: ValueKey(_limitEnabled),
                      ),
                    ),
                    value: _limitEnabled,
                    onChanged: _toggleLimit,
                  ),
                  AnimatedSize(
                    duration: fast,
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topCenter,
                    child: _limitEnabled
                        ? _limitStepper()
                        : const SizedBox(width: double.infinity),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Two overlapping dots showing a theme's reel and distance colours.
class _Swatch extends StatelessWidget {
  final Color a;
  final Color b;
  const _Swatch({required this.a, required this.b});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 34,
        height: 22,
        child: Stack(
          children: [
            Positioned(left: 12, child: CircleAvatar(radius: 11, backgroundColor: b)),
            CircleAvatar(radius: 11, backgroundColor: a),
          ],
        ),
      );
}

// Round + / - button: tap for one step, hold for a big step.
class _StepButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final VoidCallback onHold;
  const _StepButton(
      {required this.icon, required this.onTap, required this.onHold});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.primary.withValues(alpha: 0.16),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        onLongPress: onHold,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Icon(icon, color: cs.primary),
        ),
      ),
    );
  }
}

// A number that slides up when it grows and down when it shrinks.
class _SlideNumber extends StatefulWidget {
  final int value;
  final TextStyle? style;
  const _SlideNumber({required this.value, this.style});

  @override
  State<_SlideNumber> createState() => _SlideNumberState();
}

class _SlideNumberState extends State<_SlideNumber> {
  bool _up = true;

  @override
  void didUpdateWidget(_SlideNumber old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) _up = widget.value > old.value;
  }

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, anim) {
          final incoming = child.key == ValueKey(widget.value);
          final dir = _up ? 1.0 : -1.0;
          final from = Offset(0, incoming ? dir * 0.6 : -dir * 0.6);
          return FadeTransition(
            opacity: anim,
            child: SlideTransition(
              position: Tween(begin: from, end: Offset.zero).animate(anim),
              child: child,
            ),
          );
        },
        child: Text('${widget.value}',
            key: ValueKey(widget.value), style: widget.style),
      ),
    );
  }
}

class _DistanceStat extends StatelessWidget {
  final String label;
  final double value;
  const _DistanceStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(formatDistance(value),
            style: t.titleLarge?.copyWith(fontWeight: FontWeight.w600)),
        Text(label, style: t.bodySmall),
      ],
    );
  }
}

/// One bar per day, oldest on the left, today on the right.
/// Bars grow from the baseline when the screen opens and glide to new values.
/// If [gradient] is given, bars are filled with that vertical gradient.
class WeeklyBarChart extends StatelessWidget {
  final List<double> values;
  final Color color;
  final List<Color>? gradient;
  final String Function(double) label;

  const WeeklyBarChart({
    super.key,
    required this.values,
    required this.color,
    required this.label,
    this.gradient,
  });

  static const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _chartHeight = 140.0;

  @override
  Widget build(BuildContext context) {
    final small =
        Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 10.5);
    final maxV = values.fold<double>(0, (m, v) => v > m ? v : m);
    final scale = maxV == 0 ? 1.0 : maxV;
    final now = DateTime.now();
    final g = gradient;

    return SizedBox(
      height: _chartHeight + 56,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: List.generate(values.length, (i) {
          final daysAgo = values.length - 1 - i;
          final date = now.subtract(Duration(days: daysAgo));
          final isToday = daysAgo == 0;
          final barH =
              values[i] <= 0 ? 3.0 : (values[i] / scale) * _chartHeight;

          return Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(label(values[i]), style: small),
                const SizedBox(height: 4),
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: barH),
                  // Left to right, a few ms apart, so the week sweeps in.
                  duration: Duration(milliseconds: 550 + i * 70),
                  curve: Curves.easeOutCubic,
                  builder: (_, h, _) => Container(
                    height: h,
                    margin: const EdgeInsets.symmetric(horizontal: 5),
                    decoration: BoxDecoration(
                      color: g == null
                          ? (isToday ? color : color.withValues(alpha: 0.45))
                          : null,
                      gradient: g == null
                          ? null
                          : LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: isToday
                                  ? g
                                  : g
                                      .map((c) => c.withValues(alpha: 0.5))
                                      .toList(),
                            ),
                      borderRadius:
                          const BorderRadius.vertical(top: Radius.circular(8)),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _days[date.weekday - 1],
                  style: small?.copyWith(
                    fontWeight: isToday ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }
}
