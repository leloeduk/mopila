import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mopila/ui/code_page.dart';
import 'package:mopila/ui/home_page.dart';

void main() {
  testWidgets('l\'accueil s\'affiche avec la conduite en ville', (t) async {
    t.view.physicalSize = const Size(1280, 720);
    t.view.devicePixelRatio = 1;
    await t.pumpWidget(MaterialApp(theme: ThemeData.dark(), home: const HomePage()));
    expect(find.textContaining('Conduis en ville'), findsOneWidget);
    expect(find.text('CONDUIRE'), findsOneWidget);
    expect(find.textContaining('Pointe-Noire'), findsWidgets);
  });

  testWidgets('l\'examen du code démarre', (t) async {
    t.view.physicalSize = const Size(1280, 900);
    t.view.devicePixelRatio = 1;
    await t.pumpWidget(MaterialApp(theme: ThemeData.dark(), home: const CodePage()));
    await t.tap(find.textContaining(RegExp('commencer', caseSensitive: false)));
    await t.pump();
    expect(find.textContaining('1/40'), findsOneWidget);
  });
}
