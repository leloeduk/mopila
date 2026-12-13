# Flutter Scene — Fiche de référence (d'après fscene.dev)

Source : https://fscene.dev/getting-started/ et tous les guides. API : https://fscene.dev/api/flutter_scene/latest/

## 0. Installation
- Flutter **3.47 stable** minimum (Flutter GPU + Impeller). iOS, Android, Web (WebGL2), macOS, Windows, Linux.
- `flutter pub add flutter_scene`
- Activer Flutter GPU (natif) :
  - dev : `flutter run --enable-flutter-gpu`
  - iOS/macOS `Info.plist` : `<key>FLTEnableFlutterGPU</key><true/>`
  - Android `AndroidManifest.xml` (dans `<application>`) :
    `<meta-data android:name="io.flutter.embedding.android.EnableFlutterGPU" android:value="true" />`
  - Windows `main.cpp` : `project.set_enable_flutter_gpu(true);` (Flutter 3.47.1+)
  - Linux `my_application.cc` : `fl_dart_project_set_enable_flutter_gpu(project, TRUE);` (3.47.1+)
- Web : `flutter run -d chrome` (sans flag ; `--wasm` pour Skwasm).
- Pipeline d'assets (recommandé) : `dart run flutter_scene:init` → crée `hook/build.dart`, le dossier `flutter_scene_generated/`, et l'ajoute aux assets.
  Charge ensuite par chemin source : `loadScene('assets/x.glb')`, `loadFmatMaterial('assets/x.fmat')`, `loadTexture('assets/x.png')`.
- Sans hook : `await Node.fromGlbAsset('assets/x.glb')` (parse à chaque chargement → plus lent).
- ⚠ Les fichiers générés dépendent du moteur Flutter : versionner les sources, pas `flutter_scene_generated/`.

## 0bis. Première scène (cube qui tourne, caméra en orbite, sans asset)
```dart
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

void main() => runApp(const MaterialApp(home: Scaffold(body: FirstScene())));

class FirstScene extends StatefulWidget {
  const FirstScene({super.key});
  @override
  State<FirstScene> createState() => _FirstSceneState();
}

class _FirstSceneState extends State<FirstScene> {
  // Ressources GPU créées UNE fois (jamais dans build)
  final Geometry cube = CuboidGeometry(vm.Vector3(1, 1, 1), debugColors: true);
  final Material mat = UnlitMaterial();
  late final spin = SpinComponent(1.5);

  @override
  Widget build(BuildContext context) => SceneView.declarative(
        loadingBuilder: (context, progress) => const Center(child: CircularProgressIndicator()),
        cameraBuilder: (elapsed) {
          final t = elapsed.inMicroseconds / 1e6;
          return PerspectiveCamera(position: vm.Vector3(sin(t) * 5, 2, cos(t) * 5), target: vm.Vector3.zero());
        },
        children: [
          SceneNode(components: [spin], children: [SceneMesh(geometry: cube, material: mat)]),
        ],
      );
}

class SpinComponent extends Component {
  SpinComponent(this.radiansPerSecond);
  final double radiansPerSecond;
  @override
  void update(double deltaSeconds) {
    node.localTransform.rotateY(radiansPerSecond * deltaSeconds);
    node.markTransformDirty();
  }
}
```
Version impérative : `final scene = Scene();` dans le `State`, `scene.add(Node(mesh: Mesh(cube, mat))..addComponent(spin))` dans `initState`, puis `SceneView(scene, cameraBuilder: ...)`.
- Le 1er rendu charge shaders + LUT : `SceneView` n'affiche rien avant → mettre un `loadingBuilder`.
- Ajouter `vector_math` en dépendance directe si l'import pose problème (la doc ne le précise pas).

## 0ter. Concepts clés (Core concepts)
- **Scene** = racine + renderer : root `Node`, environnement, tone mapping, post-process, render targets. Possédée soit par toi (impératif), soit par `SceneView.declarative`.
- **Cycle de vie d'un `Component`** (dans l'ordre) :
  1. `onAttach` – ajouté à un node
  2. `onLoad` – setup async unique (charger un asset) ; `update` attend sa fin
  3. `onMount` – le node rejoint une scène vivante
  4. `update(dt)` – chaque frame
  5. `fixedUpdate` – chaque pas physique fixe
  6. `onUnmount` – libérer les ressources ici
  7. `onDetach`
- Mesh, lumières, caméras, LOD, particules sont eux-mêmes des components.
- **Boucle de rendu** : `SceneView` avance les components → construit la caméra → rend. On peut aussi rendre une `Scene` sur un `Canvas` via un `CustomPainter`.
- **Règle de propriété** : qui crée un node possède sa structure. Lire un node géré par un widget = OK ; y écrire une prop déclarée = écrasé au prochain build.
- Choisir déclaratif/impératif **par sous-arbre**, pas par app.

## 1. Deux styles d'API (composables)
### Impératif
```dart
final scene = Scene();
final node = Node(mesh: Mesh(SphereGeometry(radius: 1), PhysicallyBasedMaterial()))
  ..localTransform = vm.Matrix4.translation(vm.Vector3(2, 0, 0));
scene.add(node);
SceneView(scene, camera: PerspectiveCamera(position: vm.Vector3(0, 2, 5), target: vm.Vector3.zero()));
```
### Déclaratif
```dart
SceneView.declarative(
  exposure: 1.4,
  camera: PerspectiveCamera(position: vm.Vector3(0, 3, 6), target: vm.Vector3.zero()),
  warmUp: true,
  loadingBuilder: (context, progress) => Loader(progress),
  children: [
    SceneNode(position: vm.Vector3(3, 5, 4), components: [keyLight]),
    SceneMesh(geometry: _geo, material: _mat),
    SceneModel('assets/shoe.glb', variant: _variant, components: [_turntable]),
  ],
)
```
Widgets : `SceneNode`, `SceneMesh`, `SceneModel`, `SceneNodeHost` (monter un Node impératif), `SceneSubtree` (enfants déclaratifs dans une scène impérative), `SceneNodeController` (lire le Node).

**Règles d'or du déclaratif**
- Ne **jamais** créer `Geometry` / `Material` dans `build()` → les garder en champs de `State` (comparés par identité).
- Composants/lumières aussi : `late final` dans le `State`, sinon reset à chaque rebuild.
- `position/rotation/scale` **ou** `transform`, pas les deux.
- Une prop omise revient à sa valeur par défaut ; écrire impérativement sur une prop déclarée = écrasé au prochain build.
- Pour des centaines/milliers de nœuds animés par frame → API impérative.

**Détails (guide Declarative scenes complet)**
- Structure = syntaxe Dart : `if` (contenu conditionnel), `for` (listes), `key: ValueKey(i)` pour garder l'identité (ajouter une bougie = 1 node ajouté, pas tout reconstruit). `GlobalKey` reparente un node vivant sans le recréer.
- Monter/démonter un node avec un `PointLightComponent` dans `components` allume/éteint la lumière avec lui (exemple des bougies).
- Pré-allouer les composants variables : `List.generate(12, (_) => PointLightComponent(PointLight(color: ..., intensity: 6, range: 1.3)))`.
- Changer de matériau = passer une **autre instance préconstruite** (`frostings[flavor]`), pas en créer une.
- Le diff compare les props par égalité de valeur (vecteurs) → un node animé n'écrit que quelques floats, les autres rien.
- Animer avec les outils Flutter :
```dart
TweenAnimationBuilder<double>(
  tween: Tween(begin: 0.0, end: targetHeight),
  duration: const Duration(milliseconds: 300),
  builder: (context, h, _) => SceneMesh(geometry: crateGeo, material: crateMat, position: vm.Vector3(0, h, 0)),
)
```
  → état/animations Flutter pour ce qui dépend de l'UI ; `Component` pour le mouvement continu et autonome (rotation, physique).
- Props scène : `environment` (null = studio par défaut, diffé par identité), `environmentIntensity`, `exposure`, `toneMapping`, + `camera`/`cameraBuilder`/`viewsBuilder`, `loading`/`loadingBuilder`/`warmUp`.
- Ponts impératif ↔ déclaratif :
```dart
SceneNode(position: vm.Vector3(0, 0, 10), children: [SceneNodeHost(node: terrainRoot)]);
SceneView(scene, children: [SceneSubtree(parent: anchor, children: [SceneMesh(...)])]);
final ctrl = SceneNodeController();
SceneNode(controller: ctrl, children: [...]);
ctrl.node?.globalTransform.getTranslation();
```
- Hot reload : modifs de structure, transforms, matériaux, et `.glb` édités → mis à jour en place sans perdre l'état.
- Impératif recommandé pour : génération procédurale, éditeurs, mondes streamés, mises à jour massives par frame.

## 2. Scene graph & Components
- `Scene` → arbre de `Node` ; `localTransform` (Matrix4) relatif au parent ; `scene.root`.
- `node.add(child)`, `node.addComponent(c)`, `node.getComponents<T>()`.
```dart
class Spin extends Component {
  Spin(this.speed); final double speed;
  @override
  void update(double dt) {
    node.localTransform.rotateY(speed * dt);
    node.markTransformDirty(); // obligatoire si on modifie la matrice en place
  }
}
```

## 3. Géométrie
- Primitives : `CuboidGeometry`, `SphereGeometry`, `IcosphereGeometry`, `CylinderGeometry` (cône = topRadius 0), `CapsuleGeometry`, `TorusGeometry`, `WedgeGeometry`, `PlaneGeometry`, `DiscGeometry`, `RingGeometry`.
- Custom : `GeometryBuilder` (setters `normal/texCoord/color` **persistants**), `MeshGeometry.fromArrays` (rapide), `setCustomAttribute`.
- Lignes/balayages : `PolylineGeometry`, `TubeGeometry`, `RibbonGeometry`, `ExtrudeGeometry`.
- `UnskinnedGeometry` vs `SkinnedGeometry` (glTF riggé).

## 4. Matériaux
- `PhysicallyBasedMaterial` : `baseColorFactor`, `metallicFactor`, `roughnessFactor`, `emissiveFactor`, textures (`baseColorTexture`, `metallicRoughnessTexture`, `normalTexture`, `occlusionTexture`, `emissiveTexture`), `alphaMode` (`opaque` / `blend` / `mask` + `alphaCutoff`).
- `UnlitMaterial` (le moins cher), `UnlitMaterial(colorTexture: t)`.
- Variantes glTF : `MaterialsVariantsComponent.of(model)?.select('beach')` ou `SceneModel(variant: ...)`.
- Couleurs en **linéaire HDR**. Emissive > 1 ne « brille » qu'avec le bloom.

## 5. Matériaux custom (`.fmat`)
```
material {
  name: "Glow", shading_model: unlit,   // ou lit
  parameters: [ { type: vec4, name: color, hint: source_color, default: [0.2,0.6,1,1] } ],
}
fragment {
  void Surface(inout MaterialInputs material) {
    material.base_color = material_params.color;
    PrepareMaterial(material);   // obligatoire
  }
}
```
```dart
final m = await loadFmatMaterial('assets/glow.fmat');
m.parameters..setColor('color', const Color(0xFF33A0FF))..setFloat('falloff', 3);
```
- Types : float, int, vec2-4, mat4, sampler2d, samplerCube. Mauvais type → exception.
- `vertex { void Vertex(inout VertexInputs v) }` pour déplacer (`world_position`), `varyings`, `attributes` (via `setCustomAttribute`).
- Rendu : `culling: back|front|none`, `blending: opaque|alpha`.
- Sortie : HDR linéaire prémultiplié — ne pas tone-mapper dans le shader.
- Hot reload des `.fmat` (debug). `ShaderMaterial` = échappatoire bas niveau (std140 à la main, pas de hot reload).
- Ciel custom : bloc `sky { vec3 Sky(vec3 direction) }` + `loadFmatSky`.

## 6. Lumière & environnement
```dart
scene.environment = await EnvironmentMap.fromEquirectImageAsset(assetPath: 'assets/pano.png');
scene.environmentIntensity = 1.5;
scene.skybox = Skybox(EnvironmentSkySource()); // l'env n'affiche PAS de fond sans skybox
scene.directionalLight = DirectionalLight(direction: vm.Vector3(-0.3,-1,-0.2), intensity: 3, castsShadow: true);
scene.exposure = 2.5;
scene.toneMapping = ToneMappingMode.pbrNeutral;
scene.autoExposure..enabled = true..minEv = -1..maxEv = 1.3;
```
- Ciels procéduraux : `GradientSkySource`, `PhysicalSkySource` ; `SkyEnvironment(sky, refresh: SkyEnvironmentRefresh.manual)` + `invalidate()`.
- `SunLight` relie la lumière au soleil du ciel. `shadowAmbientStrength` pour des ombres lisibles avec IBL.
- Lumières ponctuelles : `PointLightComponent`, `SpotLightComponent` (pas d'occlusion pour les point lights → limiter `range`).

## 7. Post-processing (tout est OFF par défaut)
- `scene.ambientOcclusion` (`obscurance` / `groundTruth`, GI 1 rebond via `visibilityBitmask` + `indirectLight`)
- `scene.screenSpaceReflections`, `scene.fog` (`FogMode.*`), `scene.godRays`, `scene.depthOfField`
- `scene.postProcess.bloom / vignette / filmGrain / chromaticAberration / colorGrading` (LUT : `ColorLut.fromCubeAsset`)
- AA : `scene.antiAliasingMode` (`auto` par défaut, `msaa`, `fxaa`, `none`) ; `scene.renderScale`.
- Effets custom : `PostEffect(fragmentShader:, insertion: PostInsertion.afterTonemap)`.

## 8. Caméras
- `PerspectiveCamera(position, target, up, fovRadiansY, ...)`.
- `SceneView(camera:)`, `cameraBuilder: (elapsed) => ...` (animée), `viewsBuilder` (plusieurs viewports sur un canvas).
- `CameraComponent` dans le graphe ; le premier monté devient `Scene.camera` ; `makeActive()` (≥ 0.19).
- Plusieurs vues : plutôt plusieurs `SceneView` dans un `Row`/`Stack`.

## 9. Assets & chargement
- `.glb` runtime (`Node.fromGlbAsset` / `fromGlbBytes`) ou build-time → `.fsceneb` (`loadScene`).
- `ResourceGroup` + `SceneView(loading: group, loadingBuilder:, warmUp: true)` : révélation en une frame, pipelines précompilés.
- `SceneModel(placeholder:, error:, onLoaded:)`, `MemoryModelSource` pour des octets téléchargés.
- Cache partagé des modèles/textures ; hot reload des `.glb` et images.

## 10. Animation
```dart
final clip = model.createAnimationClip(model.findAnimationByName('Walk')!)..loop = true..play();
clip.seek(0.4); clip.playbackTimeScale = -1; // inverse
idle.weight = 1 - t; run.weight = t;        // cross-fade
```
Déclaratif : `SceneModel(animations: [SceneAnimationSpec('Walk', weight: w, speed: 1.2)])`.

## 11. Picking & input
```dart
final ray = camera.screenPointToRay(details.localPosition, viewSize);
final hit = scene.raycast(ray, maxDistance: 30, where: (n) => n != player);
// hit?.node, worldPoint, worldNormal, distance, uv
```
- `raycastAll`, `raycastNode`, `Node.raycastable`, `layerMask`. `ScenePointer` pour le hover.
- Raycast sur les triangles rendus (pas de physique). Physique : `flutter_scene_rapier`.

## 12. Widgets Flutter en 3D
```dart
Node()..addComponent(WidgetComponent(child: MyPanel(), size: const Size(360, 260), worldHeight: 2.0));
```
- `geometry` + `material` + `bind:` pour une surface custom ; `WidgetComponent.bindOnly`.
- Le `child` est figé : le faire évoluer via son propre état interne.
- `WidgetUpdatePolicy.everyFrame / interval / manual`. Quad par défaut = unlit + alpha.

## 13. Éditeur Flutter Scene (https://fscene.dev/editor/)
- Appli desktop pour composer/inspecter des scènes ; embarque la chaîne de compilation des `.fmat`.
- Version actuelle 0.24.6. **Garder la version de l'éditeur = version du package `flutter_scene`.**
- Windows x64 (.zip) : lancer `flutter_scene_editor_app.exe` (non signé → SmartScreen : « Informations complémentaires » → « Exécuter quand même »). macOS arm64 (.dmg), Linux x64 (GTK 3).
- Source : repo GitHub `bdero/flutter_scene`, dossier `apps/flutter_scene_editor_app`.

## Liens
- API : https://fscene.dev/api/flutter_scene/latest/ — Physique : https://fscene.dev/api/flutter_scene_rapier/latest/
- Repo : https://github.com/bdero/flutter_scene — Vidéos : https://fscene.dev/videos/
