import 'dart:async';
import 'dart:ui' show PlatformDispatcher;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/gestures.dart' show HitTestResult;
import 'package:flutter/rendering.dart' show SemanticsAnnotationsMixin;
import 'package:material_ui/material_ui.dart';
import 'app_state.dart';
import 'services/app_info.dart';
import 'services/auth.dart';
import 'services/cloud.dart';
import 'services/preload.dart';
import 'services/music/music.dart';
import 'services/push.dart';
import 'services/sound/sound.dart';
import 'ui/screen_music.dart';
import 'drive/city_exam.dart';
import 'drive/plateau.dart';
import 'content/lessons.dart';
import 'ui/competition_page.dart';
import 'ui/music_page.dart';
import 'ui/ads_page.dart';
import 'ui/agences_page.dart';
import 'ui/city_plan_page.dart';
import 'ui/code_course_page.dart';
import 'ui/courses_page.dart';
import 'ui/pro_page.dart';
import 'ui/trips_page.dart';
import 'ui/world_map_page.dart';
import 'world/regions.dart';
import 'world/road_trip.dart';
import 'ui/drive_page.dart';
import 'ui/gamification.dart';
import 'ui/common.dart' show Duo;
import 'ui/home_page.dart';
import 'ui/garage_page.dart';
import 'ui/subscribe_page.dart';
import 'ui/settings_page.dart';
import 'ui/languages_page.dart';
import 'ui/login_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Never let one error close the app or blank the screen: log it, keep
  // going, and draw a small notice in place of a widget that failed.
  FlutterError.onError = (d) {
    FlutterError.presentError(d);
  };
  PlatformDispatcher.instance.onError = (e, st) {
    debugPrint('Uncaught: $e\n$st');
    return true;
  };
  ErrorWidget.builder = (d) => const ColoredBox(
    color: Color(0xFF0B0F1A),
    child: Center(child: Icon(Icons.refresh_rounded, color: Colors.white24)),
  );
  await AppState.instance.load();
  // Never stay on the splash: past a few seconds, start without them.
  await AuthService.instance.init().timeout(const Duration(seconds: 8), onTimeout: () {});
  await AppInfo.instance.init().timeout(const Duration(seconds: 3), onTimeout: () {});
  runApp(const PermisApp());
  // The opening jingle (phones: a browser waits for the first tap).
  if (!kIsWeb) Sound.instance.intro();
  // Prepare the 3D engine, the sounds and the chosen city in the
  // background, and again whenever the learner picks another city.
  Preloader.warmUp();
  unawaited(PushService.instance.init());
  // Leaving the app (another tab, home button): send the progress now.
  AppLifecycleListener(
    onHide: () => unawaited(CloudSync.instance.flush()),
    onPause: () => unawaited(CloudSync.instance.flush()),
  );
  AppState.instance.addListener(Preloader.warmUp);
  // The player's own songs replace the game's music while they play.
  MusicPlayer.instance.addListener(() => Sound.instance.radio = MusicPlayer.instance.playing);
}

class PermisApp extends StatelessWidget {
  const PermisApp({super.key});

  /// `?city=<id>` picks the city for the drive.
  static Mission _mission(MissionKind k) => Mission(
    k,
    city: cityById(
      Uri.base.queryParameters['city'] ?? AppState.instance.cityId,
    ),
  );

  /// `?stage=code|plateau|city|free|taxi|trip` opens a step directly (handy for tests).
  Widget _home() {
    return switch (Uri.base.queryParameters['stage']) {
      'code' => const CodeCoursePage(),
      'plateau' => DrivePage(course: PlateauCourse()),
      'city' => DrivePage(
        course: CityCourse(mission: _mission(MissionKind.exam)),
      ),
      'free' => DrivePage(
        course: CityCourse(mission: _mission(MissionKind.free)),
        practice: true,
      ),
      'taxi' => DrivePage(
        course: CityCourse(mission: _mission(MissionKind.taxi)),
      ),
      // `?leg=<n>` (0-based) picks which leg of the first corridor to drive,
      // e.g. ?stage=trip&leg=3 for the Ngamandzambala toll.
      'trip' => DrivePage(
        course: CityCourse(
          mission: Mission(
            MissionKind.trip,
            busAgency: Uri.base.queryParameters['agence'],
            leg: TripLeg(
              corridors.first,
              (int.tryParse(Uri.base.queryParameters['leg'] ?? '') ?? 0).clamp(
                0,
                corridors.first.stops.length - 2,
              ),
            ),
          ),
        ),
      ),
      'map' => const WorldMapPage(),
      'agences' => const AgencesPage(),
      'plan' => CityPlanPage(
        city: cityById(
          Uri.base.queryParameters['city'] ?? AppState.instance.cityId,
        ),
      ),
      'trips' => const TripsPage(),
      'courses' => const CoursesPage(),
      'lesson' => LessonPage(lesson: lessons.first),
      'pro' => const ProPage(),
      'competition' => const CompetitionPage(),
      'music' => const MusicPage(),
      'home' => const HomePage(),
      'garage' => const GaragePage(),
      'langues' => const LanguagesPage(),
      'login' => const LoginPage(),
      'pro-offre' => const SubscribePage(),
      'reglages' => const SettingsPage(),
      'ads' => const AdsPage(),
      _ => const AuthGate(),
    };
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Mopila',
    debugShowCheckedModeBanner: false,
    theme: _duoTheme(),
    builder: (context, child) => TapSounds(child: RewardOverlay(child: child!)),
    navigatorObservers: [_PageSounds(), musicRoutes],
    home: _home(),
  );
}

ThemeData _duoTheme() {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: Duo.green,
        brightness: Brightness.dark,
      ).copyWith(
        primary: Duo.green,
        onPrimary: Colors.white,
        secondary: Duo.blue,
        // Tonal buttons and chips: a clear night blue instead of the generated
        // greyish green, which looked disabled.
        secondaryContainer: const Color(0xFF1F3A5F),
        onSecondaryContainer: Colors.white,
        primaryContainer: const Color(0xFF0E5A36),
        onPrimaryContainer: Colors.white,
        surface: Duo.card,
        surfaceContainerHighest: const Color(0xFF1B2D48),
        error: Duo.red,
      );
  const shape = StadiumBorder();
  // Every text light on the dark screens (some widgets fell back to black
  // text, unreadable on the night-blue background).
  final text = Typography.material2021(platform: defaultTargetPlatform).white
      .apply(bodyColor: Colors.white, displayColor: Colors.white);
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme.copyWith(
      onSurface: Colors.white,
      onSurfaceVariant: const Color(0xFFC9D4E5),
    ),
    textTheme: text,
    primaryTextTheme: text,
    listTileTheme: const ListTileThemeData(
      textColor: Colors.white,
      iconColor: Colors.white,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      labelStyle: TextStyle(color: Colors.white70),
      hintStyle: TextStyle(color: Colors.white54),
      helperStyle: TextStyle(color: Colors.white60),
    ),
    popupMenuTheme: const PopupMenuThemeData(
      color: Duo.card,
      textStyle: TextStyle(color: Colors.white),
    ),
    tooltipTheme: const TooltipThemeData(
      textStyle: TextStyle(color: Colors.white, fontSize: 12.5),
      decoration: BoxDecoration(
        color: Color(0xEE14233B),
        borderRadius: BorderRadius.all(Radius.circular(8)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: const Color(0xFF4FC3F7)),
    ),
    checkboxTheme: CheckboxThemeData(
      side: const BorderSide(color: Colors.white70, width: 2),
      checkColor: WidgetStateProperty.all(Colors.white),
    ),
    scaffoldBackgroundColor: Duo.bg,
    canvasColor: Duo.bg,
    appBarTheme: const AppBarTheme(
      backgroundColor: Duo.bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: true,
      titleTextStyle: TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.w900,
        color: Colors.white,
      ),
    ),
    cardTheme: CardThemeData(
      color: Duo.card,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Duo.line, width: 2),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(
          fontWeight: FontWeight.w900,
          letterSpacing: .6,
        ),
        minimumSize: const Size(48, 48),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        side: const BorderSide(color: Duo.line, width: 2),
        textStyle: const TextStyle(fontWeight: FontWeight.w900),
        minimumSize: const Size(48, 48),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Duo.card,
      side: const BorderSide(color: Duo.line, width: 2),
      shape: const StadiumBorder(),
      // Without a colour the chips' text fell back to black on night blue.
      labelStyle: const TextStyle(
        fontWeight: FontWeight.w800,
        color: Colors.white,
      ),
      secondaryLabelStyle: const TextStyle(
        fontWeight: FontWeight.w800,
        color: Colors.white,
      ),
      selectedColor: const Color(0xFF1F3A5F),
      checkmarkColor: Colors.white,
      iconTheme: const IconThemeData(color: Colors.white, size: 18),
    ),
    dialogTheme: DialogThemeData(
      titleTextStyle: const TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w900,
        color: Colors.white,
      ),
      contentTextStyle: const TextStyle(
        fontSize: 15,
        color: Colors.white,
        height: 1.4,
      ),
      backgroundColor: Duo.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Duo.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: Duo.card,
      contentTextStyle: const TextStyle(
        fontWeight: FontWeight.w700,
        color: Colors.white,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: Duo.green,
      linearTrackColor: Duo.line,
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
    ),
    dividerColor: Duo.line,
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(shape: shape),
    ),
  );
}

/// A short whoosh when a page slides in or out (not for dialogs and sheets,
/// which have their own sounds).
class _PageSounds extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PageRoute && previousRoute != null) Sound.instance.whoosh();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PageRoute) Sound.instance.whoosh();
  }
}

/// Clicks on every button of the app: a tap that lands on something
/// announced as a button (Material buttons, icon buttons, chips, list
/// tiles...) plays [Sfx.click]. Buttons that already play their own sound
/// are not doubled (see [Sound.ui]).
class TapSounds extends StatefulWidget {
  const TapSounds({super.key, required this.child});
  final Widget child;

  @override
  State<TapSounds> createState() => _TapSoundsState();
}

class _TapSoundsState extends State<TapSounds> {
  final Map<int, (Offset, int)> _down = {};

  void _up(PointerUpEvent e) {
    final d = _down.remove(e.pointer);
    if (d == null) return;
    // A tap, not a scroll or a long press.
    if ((e.position - d.$1).distance > 18) return;
    if (DateTime.now().millisecondsSinceEpoch - d.$2 > 600) return;
    final hit = HitTestResult();
    WidgetsBinding.instance.hitTestInView(hit, e.position, e.viewId);
    for (final h in hit.path) {
      final t = h.target;
      if (t is SemanticsAnnotationsMixin && t.properties.button == true && t.properties.enabled != false) {
        Sound.instance.ui();
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: (e) => _down[e.pointer] = (e.position, DateTime.now().millisecondsSinceEpoch),
    onPointerUp: _up,
    onPointerCancel: (e) => _down.remove(e.pointer),
    child: widget.child,
  );
}

/// Google sign-in and the terms of use first, then home.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: AuthService.instance,
    builder: (context, _) => AuthService.instance.decided
        ? const _UpdateCheck(child: HomePage())
        : const LoginPage(),
  );
}

/// Offers a newer version (installed apps) once, when home first shows, and
/// shows the pushes that arrive while the app is open.
class _UpdateCheck extends StatefulWidget {
  const _UpdateCheck({required this.child});
  final Widget child;

  @override
  State<_UpdateCheck> createState() => _UpdateCheckState();
}

class _UpdateCheckState extends State<_UpdateCheck> {
  StreamSubscription<PushMessage>? _push;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) checkForUpdate(context);
    });
    _push = PushService.instance.messages.listen((m) {
      if (!mounted) return;
      if (m.update) {
        checkForUpdate(context, quietIfNone: true);
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 6),
          content: Text(m.body.isEmpty ? m.title : '${m.title}\n${m.body}'),
        ),
      );
    });
  }

  @override
  void dispose() {
    _push?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
