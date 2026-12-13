import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'services/auth.dart';
import 'services/preload.dart';
import 'drive/city_exam.dart';
import 'drive/plateau.dart';
import 'content/lessons.dart';
import 'ui/competition_page.dart';
import 'ui/music_page.dart';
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
import 'ui/login_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppState.instance.load();
  await AuthService.instance.init();
  runApp(const PermisApp());
  // Prepare the 3D engine and the chosen city in the background, and again
  // whenever the learner picks another city.
  Preloader.warmUp();
  AppState.instance.addListener(Preloader.warmUp);
}

class PermisApp extends StatelessWidget {
  const PermisApp({super.key});

  /// `?city=<id>` picks the city for the drive.
  static Mission _mission(MissionKind k) =>
      Mission(k, city: cityById(Uri.base.queryParameters['city'] ?? AppState.instance.cityId));

  /// `?stage=code|plateau|city|free|taxi|trip` opens a step directly (handy for tests).
  Widget _home() {
    return switch (Uri.base.queryParameters['stage']) {
      'code' => const CodeCoursePage(),
      'plateau' => DrivePage(course: PlateauCourse()),
      'city' => DrivePage(course: CityCourse(mission: _mission(MissionKind.exam))),
      'free' => DrivePage(course: CityCourse(mission: _mission(MissionKind.free)), practice: true),
      'taxi' => DrivePage(course: CityCourse(mission: _mission(MissionKind.taxi))),
      'trip' => DrivePage(course: CityCourse(mission: Mission(MissionKind.trip, leg: TripLeg(corridors.first, 0)))),
      'map' => const WorldMapPage(),
      'plan' => CityPlanPage(city: cityById(Uri.base.queryParameters['city'] ?? AppState.instance.cityId)),
      'trips' => const TripsPage(),
      'courses' => const CoursesPage(),
      'lesson' => LessonPage(lesson: lessons.first),
      'pro' => const ProPage(),
      'competition' => const CompetitionPage(),
      'music' => const MusicPage(),
      _ => const AuthGate(),
    };
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Mopila',
    debugShowCheckedModeBanner: false,
    theme: _duoTheme(),
    builder: (context, child) => RewardOverlay(child: child!),
    home: _home(),
  );
}

ThemeData _duoTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: Duo.green, brightness: Brightness.dark).copyWith(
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
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: Duo.bg,
    canvasColor: Duo.bg,
    appBarTheme: const AppBarTheme(
      backgroundColor: Duo.bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: true,
      titleTextStyle: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: Colors.white),
    ),
    cardTheme: CardThemeData(
      color: Duo.card,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: Duo.line, width: 2)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontWeight: FontWeight.w900, letterSpacing: .6),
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
      labelStyle: const TextStyle(fontWeight: FontWeight.w800),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Duo.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Duo.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: Duo.card,
      contentTextStyle: const TextStyle(fontWeight: FontWeight.w700, color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: Duo.green, linearTrackColor: Duo.line),
    iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(minimumSize: const Size(48, 48))),
    dividerColor: Duo.line,
    segmentedButtonTheme: SegmentedButtonThemeData(style: SegmentedButton.styleFrom(shape: shape)),
  );
}

/// Login first (unless the learner chose to play as a guest), then home.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: AuthService.instance,
    builder: (context, _) => AuthService.instance.decided ? const HomePage() : const LoginPage(),
  );
}
