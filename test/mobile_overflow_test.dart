import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mopila/ui/garage_page.dart';
import 'package:mopila/ui/home_page.dart';

/// Small phone (320 dp) with enlarged text: no RenderFlex overflow.
void main() {
  for (final scale in [1.0, 1.3]) {
    testWidgets('garage tient sur petit téléphone (texte x$scale)', (t) async {
      t.view.physicalSize = const Size(320, 640);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
          theme: ThemeData.dark(),
          builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: w!),
          home: const GaragePage()));
      await t.pump();
      expect(t.takeException(), isNull);
    });

    testWidgets('boutons accueil tiennent sur petit téléphone (texte x$scale)', (t) async {
      t.view.physicalSize = const Size(320, 640);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
          theme: ThemeData.dark(),
          builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: w!),
          home: const HomePage()));
      await t.pump();
      expect(find.text('CONDUIRE'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
