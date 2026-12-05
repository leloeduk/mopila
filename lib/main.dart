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
import 'ui/code_page.dart';
import 'ui/courses_page.dart';
import 'ui/pro_page.dart';
import 'ui/trips_page.dart';
import 'ui/world_map_page.dart';
import 'world/regions.dart';
import 'world/road_trip.dart';
import 'ui/drive_page.dart';
import 'ui/gamification.dart';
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
      'code' => const CodePage(),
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
    theme: ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorSchemeSeed: const Color(0xFF1155B5),
    ),
    builder: (context, child) => RewardOverlay(child: child!),
    home: _home(),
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
