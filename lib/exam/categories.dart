import 'dart:math' as math;

import 'package:material_ui/material_ui.dart' show Color, IconData, Icons;

import '../app_state.dart';
import 'question_bank.dart';

/// Licence categories taught in the game, as in Congo and the DRC:
/// A motorbike, B car, C heavy goods vehicle, D bus and coach. Each has its
/// own code course, cut into series of [LicenceCategory.seriesSize]
/// questions unlocked one after the other.
enum LicenceCategory {
  b('B', L('Voiture', 'Car'), L('Voitures et camionnettes jusqu\'à 3,5 t', 'Cars and vans up to 3.5 t'), Icons.directions_car, Color(0xFF2F7DE1)),
  a('A', L('Moto', 'Motorbike'), L('Motos, scooters et moto-taxis', 'Motorbikes, scooters and moto-taxis'), Icons.two_wheeler, Color(0xFFF08A24)),
  c('C', L('Poids lourd', 'Heavy goods'), L('Camions de plus de 3,5 t', 'Lorries over 3.5 t'), Icons.local_shipping, Color(0xFF9B7BF2)),
  d('D', L('Bus et car', 'Bus and coach'), L('Transport de plus de 8 passagers', 'Carrying more than 8 passengers'), Icons.directions_bus, Color(0xFF00A651));

  const LicenceCategory(this.letter, this.label, this.about, this.icon, this.color);
  final String letter;
  final L label, about;
  final IconData icon;
  final Color color;

  /// Short series of 10 questions (8 right to pass), grouped in stages of
  /// [stageSize] series: short goals that keep the learner coming back.
  static const seriesSize = 10, seriesPass = 8, stageSize = 4;

  /// Names of the stages, from the first steps to the expert level.
  static const stageNames = <L>[
    L('Débutant', 'Beginner'),
    L('Apprenti', 'Apprentice'),
    L('Initié', 'Initiate'),
    L('Confirmé', 'Confirmed'),
    L('Avancé', 'Advanced'),
    L('Expert', 'Expert'),
    L('Maître de la route', 'Road master'),
  ];

  static L stageName(int stage) => stage < stageNames.length
      ? stageNames[stage]
      : L('${stageNames.last.fr} ${stage - stageNames.length + 2}', '${stageNames.last.en} ${stage - stageNames.length + 2}');

  /// Stage of series [i], and the number of stages.
  static int stageOf(int i) => i ~/ stageSize;
  int get stageCount => (series.length / stageSize).ceil();

  /// Every series of [stage] passed.
  bool stageDone(AppState app, int stage) {
    final from = stage * stageSize, to = math.min(series.length, from + stageSize);
    for (var i = from; i < to; i++) {
      if (!passed(app, i)) return false;
    }
    return true;
  }

  /// Questions specific to the category (the general ones come on top).
  List<Question> get specific => switch (this) {
    LicenceCategory.a => motoQuestions,
    LicenceCategory.b => const [],
    LicenceCategory.c => heavyQuestions,
    LicenceCategory.d => busQuestions,
  };

  /// Every question of the category's course.
  List<Question> get pool => [...specific, ...questionBank];

  /// The course cut into series of 20: the same for everyone (fixed seed),
  /// each mixing the category's own questions with the general ones.
  List<List<Question>> get series => _series[this] ??= _cut();
  static final Map<LicenceCategory, List<List<Question>>> _series = {};

  List<List<Question>> _cut() {
    final rng = math.Random(17 + index);
    final own = [...specific]..shuffle(rng);
    final common = [...questionBank]..shuffle(rng);
    final n = ((own.length + common.length) / seriesSize).ceil().clamp(1, 99);
    final out = List.generate(n, (_) => <Question>[]);
    for (var i = 0; i < own.length; i++) {
      out[i % n].add(own[i]);
    }
    var k = 0;
    for (final s in out) {
      while (s.length < seriesSize) {
        s.add(common[k % common.length]);
        k++;
      }
      s.shuffle(rng);
    }
    return out;
  }

  String _key(int i) => 's10_${name}_$i';

  /// Best score of series [i] (0 if never played). Series of the old
  /// 20-question course already passed count as passed here too.
  int best(AppState app, int i) {
    final v = app.profile.stat(_key(i));
    if (v > 0) return v;
    return app.profile.stat('serie_${name}_${i ~/ 2}') >= 16 ? seriesPass : 0;
  }
  bool passed(AppState app, int i) => best(app, i) >= seriesPass;
  /// Pro and admin accounts open every series at once.
  bool unlocked(AppState app, int i) => i == 0 || app.isPro || passed(app, i - 1);
  int passedCount(AppState app) => [for (var i = 0; i < series.length; i++) if (passed(app, i)) i].length;

  /// The 40-question mock exam opens once every series is passed (or the
  /// code is already passed for licence B).
  bool examUnlocked(AppState app) =>
      app.isAdmin || passedCount(app) == series.length || (this == LicenceCategory.b && app.passed[Stage.code]!);

  /// Saves a series result; returns true if it was passed.
  bool record(AppState app, int i, int right) {
    final k = _key(i);
    final stage = stageOf(i);
    final stageBefore = stageDone(app, stage);
    if (right > app.profile.stat(k)) app.profile.stats[k] = right;
    final ok = right >= seriesPass;
    app.event(ok ? 'series_passed' : 'series_try');
    app.addXp(ok ? 25 : 5, ok ? L('Série ${i + 1} du code $letter réussie', 'Code $letter series ${i + 1} passed') : null);
    if (right == seriesSize) app.event('series_perfect');
    if (!stageBefore && stageDone(app, stage)) {
      // A whole stage: a big reward (and a badge for the stages count).
      final n = stageName(stage);
      app.event('code_stage');
      app.rewards.add(Reward('🏅', L('Étape ${stage + 1} terminée : ${n.fr}', 'Stage ${stage + 1} complete: ${n.en}'),
          subtitle: const L('Nouvelle étape débloquée', 'New stage unlocked'), xp: 120, big: true));
      app.addXp(120);
    }
    app.save();
    app.touch();
    return ok;
  }
}

Question _q(Topic t, String qFr, String qEn, List<(String, String)> answers, int correct, String whyFr, String whyEn) =>
    Question(t, L(qFr, qEn), [for (final (f, e) in answers) L(f, e)], correct, L(whyFr, whyEn));

/// Category A: motorbikes and moto-taxis.
final motoQuestions = <Question>[
  _q(Topic.safety, 'À moto, le casque est obligatoire :', 'On a motorbike, a helmet is compulsory for:', [
    ('Pour le conducteur seulement', 'The rider only'),
    ('Pour le conducteur et le passager', 'The rider and the passenger'),
    ('Seulement sur la route nationale', 'Only on national roads'),
  ], 1, 'Le casque attaché protège la tête de chaque personne à bord, en ville comme sur route.', 'A fastened helmet protects everyone on board, in town and on the open road.'),
  _q(Topic.safety, 'Mon casque doit être :', 'My helmet must be:', [
    ('Posé sur la tête, sans attacher', 'Resting on my head, unfastened'),
    ('Attaché et à ma taille', 'Fastened and the right size'),
    ('Accroché au guidon', 'Hanging on the handlebar'),
  ], 1, 'Un casque non attaché part au premier choc : il ne protège rien.', 'An unfastened helmet comes off at the first impact and protects nothing.'),
  _q(Topic.vehicle, 'Combien de passagers puis-je prendre sur une moto à deux places ?', 'How many passengers may I carry on a two-seat motorbike?', [
    ('Un seul', 'One'),
    ('Deux si ce sont des enfants', 'Two if they are children'),
    ('Autant qu\'il y a de place', 'As many as fit'),
  ], 0, 'Une moto à deux places porte le conducteur et un passager, pas plus : au-delà, l\'équilibre et le freinage sont dangereux.', 'A two-seat bike carries the rider and one passenger, no more: beyond that balance and braking become dangerous.'),
  _q(Topic.behaviour, 'Entre deux files de voitures arrêtées, je peux :', 'Between two lines of stopped cars, I may:', [
    ('Remonter vite en klaxonnant', 'Ride fast through sounding the horn'),
    ('Rester dans ma file, derrière le véhicule qui me précède', 'Stay in my lane behind the vehicle ahead'),
    ('Rouler sur le trottoir', 'Ride on the pavement'),
  ], 1, 'Se faufiler surprend les conducteurs qui ouvrent une portière ou changent de file. Le trottoir est interdit aux motos.', 'Filtering surprises drivers opening a door or changing lane. Pavements are forbidden to motorbikes.'),
  _q(Topic.safety, 'La nuit, pour être vu à moto :', 'At night, to be seen on a motorbike:', [
    ('Je roule feux éteints pour ne pas éblouir', 'I ride without lights so as not to dazzle'),
    ('J\'allume mon feu et je porte des vêtements clairs ou réfléchissants', 'I turn my light on and wear bright or reflective clothing'),
    ('Je klaxonne à chaque carrefour', 'I sound the horn at each junction'),
  ], 1, 'Une moto est petite et se voit mal : feu allumé et tenue visible, surtout la nuit et sous la pluie.', 'A motorbike is small and hard to see: light on and visible clothing, above all at night and in the rain.'),
  _q(Topic.speed, 'Sur une route mouillée, à moto :', 'On a wet road, on a motorbike:', [
    ('Je freine fort et tard', 'I brake hard and late'),
    ('Je ralentis et je freine en douceur, moto droite', 'I slow down and brake gently with the bike upright'),
    ('Je roule sur les bandes peintes', 'I ride on the painted lines'),
  ], 1, 'Sur le mouillé, la roue glisse vite. Les marquages et plaques sont encore plus glissants.', 'In the wet a wheel slides easily. Road markings and covers are even more slippery.'),
  _q(Topic.vehicle, 'Pour freiner efficacement à moto, j\'utilise :', 'To brake well on a motorbike, I use:', [
    ('Seulement le frein arrière', 'Only the rear brake'),
    ('Les deux freins, surtout l\'avant, de façon progressive', 'Both brakes, mostly the front, progressively'),
    ('Seulement le frein moteur', 'Only engine braking'),
  ], 1, 'Le frein avant fait l\'essentiel du freinage ; on l\'utilise avec l\'arrière et sans à-coup.', 'The front brake does most of the work; use it with the rear one, smoothly.'),
  _q(Topic.behaviour, 'Moto-taxi : un client me demande d\'aller plus vite. Je :', 'Moto-taxi: a customer asks me to go faster. I:', [
    ('Accélère pour le satisfaire', 'Speed up to please them'),
    ('Respecte les limites de vitesse', 'Keep to the speed limits'),
    ('Prends le trottoir pour gagner du temps', 'Use the pavement to save time'),
  ], 1, 'Je suis responsable de la sécurité de mon passager : les limites s\'appliquent toujours.', 'I am responsible for my passenger\'s safety: the limits always apply.'),
  _q(Topic.safety, 'Pour transporter un enfant à moto :', 'To carry a child on a motorbike:', [
    ('Il doit pouvoir poser les pieds sur les repose-pieds et porter un casque à sa taille', 'Their feet must reach the footrests and they wear a helmet their size'),
    ('Il se place devant moi sur le réservoir', 'They sit in front of me on the tank'),
    ('Aucune précaution n\'est nécessaire en ville', 'No precaution is needed in town'),
  ], 0, 'Un enfant trop petit ne peut pas se tenir : il risque de tomber. Jamais devant le conducteur.', 'A child who is too small cannot hold on and may fall. Never in front of the rider.'),
  _q(Topic.behaviour, 'Dans un virage à moto :', 'In a bend on a motorbike:', [
    ('Je freine fort au milieu du virage', 'I brake hard in the middle of the bend'),
    ('Je ralentis avant le virage et je regarde vers la sortie', 'I slow down before the bend and look towards the exit'),
    ('Je coupe le virage par la gauche', 'I cut the bend on the left'),
  ], 1, 'Freiner penché fait glisser. On règle sa vitesse avant d\'entrer et on regarde où l\'on veut aller.', 'Braking while leaning makes the bike slide. Set your speed before entering and look where you want to go.'),
  _q(Topic.behaviour, 'Pour dépasser un camion à moto :', 'To overtake a lorry on a motorbike:', [
    ('Je reste longtemps à côté de lui', 'I stay beside it for a long time'),
    ('Je vérifie, je mets le clignotant et je dépasse franchement, sans rester dans ses angles morts', 'I check, signal and overtake decisively, not lingering in its blind spots'),
    ('Je le dépasse par la droite', 'I pass it on the right'),
  ], 1, 'Le chauffeur du camion ne me voit pas le long de sa remorque. Le dépassement se fait par la gauche, rapidement.', 'The lorry driver cannot see me along the trailer. Overtake on the left, quickly.'),
  _q(Topic.vehicle, 'Avant de partir, je vérifie sur ma moto :', 'Before setting off, I check on my motorbike:', [
    ('Les pneus, les freins et les feux', 'Tyres, brakes and lights'),
    ('Seulement le niveau d\'essence', 'Only the fuel level'),
    ('La couleur de la selle', 'The colour of the seat'),
  ], 0, 'Un pneu mal gonflé ou un frein usé suffit à faire chuter une moto.', 'A soft tyre or worn brake is enough to bring a motorbike down.'),
  _q(Topic.safety, 'Quelle tenue protège le mieux à moto ?', 'Which clothing protects best on a motorbike?', [
    ('Sandales et t-shirt', 'Sandals and a T-shirt'),
    ('Casque, gants, veste, pantalon long et chaussures fermées', 'Helmet, gloves, jacket, long trousers and closed shoes'),
    ('Seulement des lunettes de soleil', 'Only sunglasses'),
  ], 1, 'En cas de chute, la peau touche directement la route : gants, veste et chaussures fermées évitent des blessures graves.', 'In a fall your skin hits the road: gloves, jacket and closed shoes prevent serious injuries.'),
  _q(Topic.behaviour, 'Puis-je téléphoner en conduisant ma moto ?', 'May I use my phone while riding?', [
    ('Oui avec une seule main', 'Yes with one hand'),
    ('Non, je m\'arrête en sécurité pour téléphoner', 'No, I stop safely to make a call'),
    ('Oui si je roule doucement', 'Yes if I ride slowly'),
  ], 1, 'Il faut les deux mains sur le guidon et toute son attention sur la route.', 'You need both hands on the bars and all your attention on the road.'),
  _q(Topic.priority, 'Au carrefour, une voiture s\'arrête au STOP. À moto, je :', 'At a junction a car stops at a STOP sign. On my motorbike I:', [
    ('Suppose qu\'elle m\'a vu', 'Assume it has seen me'),
    ('Reste prudent : une moto est souvent mal vue', 'Stay careful: motorbikes are often not seen'),
    ('Accélère pour passer avant elle', 'Speed up to pass first'),
  ], 1, 'Même prioritaire, le motard anticipe : beaucoup d\'accidents viennent d\'une moto que l\'automobiliste n\'a pas vue.', 'Even with right of way a rider anticipates: many crashes come from a car driver not seeing a motorbike.'),
  _q(Topic.vehicle, 'Je transporte un sac lourd à moto :', 'I carry a heavy bag on my motorbike:', [
    ('Je le tiens à la main', 'I hold it in my hand'),
    ('Je l\'attache solidement sur le porte-bagages, sans gêner mes mouvements', 'I strap it firmly on the rack without blocking my movements'),
    ('Je le pose sur le guidon', 'I hang it on the handlebar'),
  ], 1, 'Une charge mal fixée déséquilibre la moto et peut bloquer la direction.', 'A loose load unbalances the bike and can lock the steering.'),
  _q(Topic.speed, 'À moto, la distance de sécurité avec le véhicule devant :', 'On a motorbike, the following distance to the vehicle ahead:', [
    ('Peut être très courte car je freine vite', 'Can be very short because I brake quickly'),
    ('Doit être d\'au moins 2 secondes', 'Must be at least 2 seconds'),
    ('N\'existe pas en ville', 'Does not apply in town'),
  ], 1, 'Comme en voiture, il faut au moins 2 secondes pour réagir et freiner, plus sur route mouillée.', 'As in a car, you need at least 2 seconds to react and brake, more on a wet road.'),
  _q(Topic.behaviour, 'Je roule à moto sur une piste de sable ou de latérite :', 'I ride on a sand or laterite track:', [
    ('Je roule vite pour ne pas m\'enfoncer', 'I ride fast so as not to sink'),
    ('Je ralentis, je garde la moto droite et j\'évite les freinages brusques', 'I slow down, keep the bike upright and avoid sudden braking'),
    ('Je freine seulement de l\'avant', 'I brake only with the front'),
  ], 1, 'Le sable fait glisser la roue avant : vitesse modérée, gestes doux.', 'Sand makes the front wheel slide: moderate speed and gentle actions.'),
  _q(Topic.safety, 'Après avoir bu de l\'alcool, je peux conduire ma moto :', 'After drinking alcohol, I may ride my motorbike:', [
    ('Oui pour un court trajet', 'Yes for a short trip'),
    ('Non : l\'alcool réduit l\'équilibre et les réflexes', 'No: alcohol reduces balance and reflexes'),
    ('Oui si je mets le casque', 'Yes if I wear a helmet'),
  ], 1, 'À moto, l\'équilibre compte encore plus : même un peu d\'alcool augmente fortement le risque.', 'On a bike balance matters even more: even a little alcohol sharply raises the risk.'),
  _q(Topic.behaviour, 'Pour tourner à gauche à moto dans un carrefour :', 'To turn left at a junction on a motorbike:', [
    ('Je me place au centre de la chaussée après avoir regardé et mis mon clignotant', 'I move to the centre after checking and signalling'),
    ('Je tourne sans prévenir', 'I turn without warning'),
    ('Je passe par le trottoir de droite', 'I go round by the right-hand pavement'),
  ], 0, 'Je préviens, je me place à gauche de ma voie et je laisse passer ceux qui viennent en face.', 'I signal, move to the left of my lane and give way to oncoming traffic.'),
];

/// Category C: heavy goods vehicles.
final heavyQuestions = <Question>[
  _q(Topic.safety, 'Les angles morts d\'un camion sont :', 'A lorry\'s blind spots are:', [
    ('Plus petits que ceux d\'une voiture', 'Smaller than a car\'s'),
    ('Très grands, devant, sur les côtés et derrière', 'Very large, in front, at the sides and behind'),
    ('Inexistants grâce aux rétroviseurs', 'Non-existent thanks to the mirrors'),
  ], 1, 'Un piéton, un vélo ou une moto peut disparaître le long de la cabine ou de la remorque : je vérifie tous mes rétroviseurs.', 'A pedestrian, cyclist or motorbike can vanish along the cab or trailer: I check all my mirrors.'),
  _q(Topic.speed, 'La distance de freinage d\'un camion chargé est :', 'A loaded lorry\'s braking distance is:', [
    ('Plus courte que celle d\'une voiture', 'Shorter than a car\'s'),
    ('Plus longue que celle d\'une voiture', 'Longer than a car\'s'),
    ('La même que celle d\'un vélo', 'The same as a bicycle\'s'),
  ], 1, 'Plus le véhicule est lourd, plus il faut de distance pour s\'arrêter : je garde de grands intervalles.', 'The heavier the vehicle, the longer it takes to stop: I keep long gaps.'),
  _q(Topic.vehicle, 'Dans une longue descente avec un camion, j\'utilise :', 'On a long downhill in a lorry, I use:', [
    ('Uniquement les freins, en continu', 'Only the brakes, continuously'),
    ('Un rapport inférieur et le frein moteur ou ralentisseur', 'A lower gear and engine brake or retarder'),
    ('Le point mort pour économiser', 'Neutral to save fuel'),
  ], 1, 'Freiner sans arrêt fait chauffer les freins jusqu\'à ce qu\'ils ne freinent plus. Le frein moteur retient le camion.', 'Constant braking overheats the brakes until they fade. The engine brake holds the lorry back.'),
  _q(Topic.behaviour, 'Pour tourner à droite avec un long camion :', 'To turn right with a long lorry:', [
    ('Je serre à droite et je tourne court', 'I keep close to the right and turn tightly'),
    ('Je prends le virage large et je surveille le côté droit', 'I take the turn wide and watch the right side'),
    ('Je tourne sans regarder', 'I turn without looking'),
  ], 1, 'Les roues arrière coupent le virage : en prenant large, je ne monte pas sur le trottoir et je ne coince pas un deux-roues.', 'The rear wheels cut the corner: taking it wide keeps me off the kerb and away from two-wheelers.'),
  _q(Topic.vehicle, 'Mon chargement doit être :', 'My load must be:', [
    ('Arrimé solidement et réparti, sans dépasser le poids autorisé', 'Firmly secured, spread out and within the permitted weight'),
    ('Le plus haut possible', 'As high as possible'),
    ('Posé sans attache s\'il est lourd', 'Left untied if it is heavy'),
  ], 0, 'Une charge qui bouge déséquilibre le camion et peut tomber sur la route.', 'A shifting load unbalances the lorry and may fall onto the road.'),
  _q(Topic.signs, 'Un panneau indique une hauteur limitée à 3,5 m. Mon camion mesure 4 m :', 'A sign shows a 3.5 m height limit. My lorry is 4 m high:', [
    ('Je passe doucement', 'I go through slowly'),
    ('Je ne passe pas et je prends un autre itinéraire', 'I do not go through and take another route'),
    ('Je dégonfle les pneus', 'I let the tyres down'),
  ], 1, 'Je dois connaître la hauteur, la largeur et le poids de mon véhicule pour respecter ces panneaux.', 'I must know my vehicle\'s height, width and weight to obey these signs.'),
  _q(Topic.safety, 'Pour lutter contre la fatigue au volant d\'un camion :', 'To fight tiredness at the wheel of a lorry:', [
    ('Je fais des pauses régulières et je respecte les temps de repos', 'I take regular breaks and keep to rest times'),
    ('Je bois beaucoup de café et je continue', 'I drink lots of coffee and carry on'),
    ('J\'ouvre la fenêtre et j\'accélère', 'I open the window and speed up'),
  ], 0, 'La fatigue est une cause majeure d\'accidents graves de poids lourds. Seul le repos est efficace.', 'Tiredness is a major cause of serious lorry crashes. Only rest works.'),
  _q(Topic.behaviour, 'Je veux dépasser un autre camion sur une route à deux voies :', 'I want to overtake another lorry on a two-lane road:', [
    ('Je dépasse même si la visibilité est faible', 'I overtake even with poor visibility'),
    ('Je dépasse seulement si j\'ai une très longue distance libre et visible', 'I overtake only with a very long clear and visible distance'),
    ('Je dépasse en côte', 'I overtake on a climb'),
  ], 1, 'Le dépassement d\'un camion par un camion est très long. Sans grande visibilité, j\'attends.', 'A lorry overtaking a lorry takes a long time. Without good visibility I wait.'),
  _q(Topic.vehicle, 'Avant le départ, sur un poids lourd, je vérifie :', 'Before leaving, on a heavy vehicle I check:', [
    ('Pneus, freins, feux, rétroviseurs et attelage', 'Tyres, brakes, lights, mirrors and coupling'),
    ('Seulement la radio', 'Only the radio'),
    ('Rien si le camion a roulé la veille', 'Nothing if the lorry was driven the day before'),
  ], 0, 'Un contrôle rapide évite les pannes et les accidents sur la route.', 'A quick check prevents breakdowns and crashes on the road.'),
  _q(Topic.speed, 'Un camion dans un virage serré :', 'A lorry in a tight bend:', [
    ('Peut se renverser si sa vitesse est trop élevée', 'May tip over if its speed is too high'),
    ('Ne risque rien grâce à son poids', 'Is safe because of its weight'),
    ('Doit accélérer pour rester stable', 'Must speed up to stay stable'),
  ], 0, 'Un poids lourd a un centre de gravité haut : trop vite en virage, il se couche.', 'A heavy vehicle has a high centre of gravity: too fast in a bend and it tips over.'),
  _q(Topic.priority, 'À un carrefour étroit, mon camion ne peut pas tourner sans empiéter :', 'At a narrow junction my lorry cannot turn without crossing over:', [
    ('Je force le passage', 'I force my way through'),
    ('J\'attends que la voie soit libre et je manœuvre doucement', 'I wait until the way is clear and manoeuvre slowly'),
    ('Je klaxonne pour faire reculer tout le monde', 'I sound the horn to make everyone back off'),
  ], 1, 'Mon gabarit ne me donne aucune priorité : j\'attends le bon moment.', 'My size gives me no right of way: I wait for the right moment.'),
  _q(Topic.behaviour, 'Je recule avec un camion et je ne vois pas l\'arrière :', 'I reverse a lorry and cannot see behind:', [
    ('Je recule vite pour finir', 'I reverse quickly to get it over with'),
    ('Je me fais guider par une personne ou je descends regarder', 'I get someone to guide me or get out and look'),
    ('Je recule en klaxonnant sans regarder', 'I reverse sounding the horn without looking'),
  ], 1, 'Derrière un camion, l\'angle mort est total : un guide évite d\'écraser quelqu\'un.', 'Behind a lorry the blind spot is total: a guide prevents running someone over.'),
  _q(Topic.safety, 'Je suis en panne avec mon camion sur la route :', 'My lorry breaks down on the road:', [
    ('Je laisse le camion sans signalisation', 'I leave the lorry without warning signs'),
    ('J\'allume les feux de détresse et je place les triangles loin derrière', 'I switch on the hazard lights and place the triangles well behind'),
    ('Je mets des branches au milieu de la route', 'I put branches in the middle of the road'),
  ], 1, 'Les triangles préviennent de loin les autres conducteurs ; plus le véhicule est gros, plus il faut les placer tôt.', 'Triangles warn other drivers from afar; the bigger the vehicle, the earlier they must be placed.'),
  _q(Topic.speed, 'Sur une route, la vitesse maximale d\'un poids lourd est :', 'On the open road a heavy vehicle\'s top speed is:', [
    ('La même que celle d\'une voiture', 'The same as a car\'s'),
    ('Généralement plus basse que celle d\'une voiture', 'Usually lower than a car\'s'),
    ('Libre', 'Unlimited'),
  ], 1, 'Les poids lourds ont des limites plus basses car ils freinent moins bien et sont plus dangereux en cas de choc.', 'Heavy vehicles have lower limits because they brake less well and are more dangerous in a crash.'),
  _q(Topic.vehicle, 'Un conteneur mal verrouillé sur la remorque :', 'A container not locked onto the trailer:', [
    ('N\'est pas grave en ville', 'Does not matter in town'),
    ('Peut glisser ou tomber au freinage ou en virage', 'May slide or fall when braking or turning'),
    ('Est plus stable', 'Is more stable'),
  ], 1, 'Je vérifie les verrous du conteneur avant de quitter le port.', 'I check the container locks before leaving the port.'),
  _q(Topic.behaviour, 'Des cyclistes roulent à droite de mon camion au feu rouge :', 'Cyclists are on the right of my lorry at a red light:', [
    ('Je tourne à droite dès le vert sans regarder', 'I turn right as soon as it is green without looking'),
    ('Je regarde mes rétroviseurs droits avant de tourner', 'I check my right mirrors before turning'),
    ('Je les ignore, ils doivent s\'écarter', 'I ignore them, they must move away'),
  ], 1, 'Les cyclistes et motos à droite d\'un camion qui tourne sont en grand danger.', 'Cyclists and motorbikes on the right of a turning lorry are in great danger.'),
  _q(Topic.safety, 'Sous la pluie, avec un camion :', 'In the rain, with a lorry:', [
    ('Je garde la même vitesse', 'I keep the same speed'),
    ('Je réduis ma vitesse et j\'augmente les distances', 'I slow down and increase the gaps'),
    ('Je roule plus près pour voir les feux du véhicule devant', 'I drive closer to see the lights ahead'),
  ], 1, 'La pluie allonge le freinage et les projections d\'eau gênent la vue des autres.', 'Rain lengthens braking distances and spray blinds others.'),
  _q(Topic.vehicle, 'Les pneus d\'un poids lourd :', 'A heavy vehicle\'s tyres:', [
    ('Se contrôlent rarement', 'Seldom need checking'),
    ('Se contrôlent souvent : usure, pression et coupures', 'Need frequent checks: wear, pressure and cuts'),
    ('Peuvent être lisses à l\'arrière', 'May be bald at the back'),
  ], 1, 'Un éclatement de pneu sur un camion chargé peut provoquer une perte de contrôle.', 'A blow-out on a loaded lorry can cause a loss of control.'),
  _q(Topic.priority, 'Je sors d\'un chantier ou d\'un port avec mon camion :', 'I leave a building site or a port in my lorry:', [
    ('Je m\'engage sans m\'arrêter', 'I pull out without stopping'),
    ('Je cède le passage aux usagers de la route', 'I give way to road users'),
    ('Les autres doivent me laisser passer', 'Others must let me through'),
  ], 1, 'En sortant d\'une propriété ou d\'un chantier, je laisse passer ceux qui circulent.', 'Leaving private ground or a site I give way to passing traffic.'),
  _q(Topic.behaviour, 'Pour garer un poids lourd en ville :', 'To park a heavy vehicle in town:', [
    ('Je me gare où je veux en feux de détresse', 'I park anywhere with hazard lights'),
    ('J\'utilise les aires prévues, sans gêner la circulation ni cacher la visibilité', 'I use the designated areas without blocking traffic or sight lines'),
    ('Je me gare sur le trottoir', 'I park on the pavement'),
  ], 1, 'Un camion mal garé bloque la route et cache les piétons qui traversent.', 'A badly parked lorry blocks the road and hides crossing pedestrians.'),
];

/// Category D: buses and coaches.
final busQuestions = <Question>[
  _q(Topic.safety, 'Avant de démarrer d\'un arrêt avec mon bus :', 'Before pulling away from a stop in my bus:', [
    ('Je pars dès que le dernier passager monte', 'I leave as soon as the last passenger steps on'),
    ('Je vérifie que les portes sont fermées et que personne n\'est sur la marche', 'I check the doors are closed and nobody is on the step'),
    ('Je klaxonne et je démarre portes ouvertes', 'I sound the horn and pull away with the doors open'),
  ], 1, 'Rouler portes ouvertes fait tomber des passagers. Je regarde aussi le rétroviseur avant de m\'insérer.', 'Driving with doors open throws passengers out. I also check my mirror before rejoining traffic.'),
  _q(Topic.behaviour, 'Mes passagers sont debout. Je conduis :', 'My passengers are standing. I drive:', [
    ('Avec des freinages et accélérations doux', 'With gentle braking and acceleration'),
    ('Comme une voiture de sport', 'Like a sports car'),
    ('Vite pour respecter l\'horaire', 'Fast to keep to the timetable'),
  ], 0, 'Un freinage brusque fait chuter les passagers debout : j\'anticipe.', 'Sudden braking makes standing passengers fall: I anticipate.'),
  _q(Topic.vehicle, 'Puis-je prendre plus de passagers que le nombre de places autorisé ?', 'May I carry more passengers than the permitted number?', [
    ('Oui si les gens sont pressés', 'Yes if people are in a hurry'),
    ('Non, la surcharge est interdite et dangereuse', 'No, overloading is forbidden and dangerous'),
    ('Oui sur les petits trajets', 'Yes on short trips'),
  ], 1, 'La surcharge allonge le freinage, use les pneus et rend l\'évacuation impossible en cas d\'accident.', 'Overloading lengthens braking, wears tyres and makes evacuation impossible after a crash.'),
  _q(Topic.priority, 'Je prends ou dépose des passagers :', 'I pick up or drop off passengers:', [
    ('N\'importe où au milieu de la route', 'Anywhere in the middle of the road'),
    ('Aux arrêts prévus, le bus bien rangé', 'At the official stops with the bus pulled in'),
    ('Dans les carrefours', 'At junctions'),
  ], 1, 'S\'arrêter au milieu de la chaussée expose les passagers aux véhicules qui doublent.', 'Stopping in the middle of the road exposes passengers to passing vehicles.'),
  _q(Topic.safety, 'Les sorties de secours de mon bus :', 'My bus\'s emergency exits:', [
    ('Peuvent servir à ranger des bagages', 'Can be used to store luggage'),
    ('Doivent rester libres et utilisables', 'Must stay clear and usable'),
    ('Sont fermées à clé pour éviter les vols', 'Are locked to prevent theft'),
  ], 1, 'En cas d\'accident ou d\'incendie, chaque seconde compte pour évacuer.', 'In a crash or fire, every second counts to get everyone out.'),
  _q(Topic.behaviour, 'Pendant la conduite du bus, je peux :', 'While driving the bus, I may:', [
    ('Encaisser les billets en roulant', 'Collect fares while moving'),
    ('Rester concentré sur la conduite et encaisser à l\'arrêt', 'Stay focused on driving and collect fares when stopped'),
    ('Téléphoner tenu à la main', 'Use a hand-held phone'),
  ], 1, 'Je transporte de nombreuses vies : aucune distraction au volant.', 'I carry many lives: no distractions at the wheel.'),
  _q(Topic.speed, 'Un car chargé de passagers dans une descente :', 'A coach full of passengers going downhill:', [
    ('Roule au point mort', 'Coasts in neutral'),
    ('Utilise un rapport adapté et le ralentisseur', 'Uses a suitable gear and the retarder'),
    ('Accélère pour finir plus vite', 'Speeds up to finish sooner'),
  ], 1, 'Comme pour un camion, le frein moteur évite la surchauffe des freins.', 'As for a lorry, engine braking prevents the brakes from overheating.'),
  _q(Topic.safety, 'Des enfants descendent d\'un bus scolaire arrêté devant moi :', 'Children are getting off a stopped school bus ahead of me:', [
    ('Je dépasse vite le bus', 'I overtake the bus quickly'),
    ('Je ralentis fortement et je suis prêt à m\'arrêter', 'I slow right down, ready to stop'),
    ('Je klaxonne pour les prévenir', 'I sound the horn to warn them'),
  ], 1, 'Un enfant peut surgir devant ou derrière le bus sans regarder.', 'A child may run out in front of or behind the bus without looking.'),
  _q(Topic.vehicle, 'Les bagages dans un car :', 'Luggage in a coach:', [
    ('Peuvent encombrer l\'allée centrale', 'May block the centre aisle'),
    ('Se rangent dans les soutes et les porte-bagages, l\'allée reste libre', 'Go in the holds and racks, keeping the aisle clear'),
    ('Se mettent sur le toit sans attache', 'Go on the roof untied'),
  ], 1, 'Une allée encombrée empêche l\'évacuation et des bagages mal rangés tombent au freinage.', 'A blocked aisle prevents evacuation and loose luggage falls when braking.'),
  _q(Topic.behaviour, 'Je repars d\'un arrêt de bus :', 'I pull away from a bus stop:', [
    ('Je mets le clignotant gauche et je vérifie mon rétroviseur avant de m\'insérer', 'I signal left and check my mirror before rejoining'),
    ('Je m\'insère sans regarder, les autres doivent freiner', 'I pull out without looking, others must brake'),
    ('Je recule pour prendre de l\'élan', 'I reverse to gain momentum'),
  ], 0, 'Je préviens et je vérifie : un deux-roues peut arriver le long du bus.', 'I signal and check: a two-wheeler may be coming along the bus.'),
  _q(Topic.safety, 'Pendant un long trajet en car :', 'On a long coach journey:', [
    ('Je conduis sans pause pour arriver tôt', 'I drive non-stop to arrive early'),
    ('Je fais des pauses régulières pour rester vigilant', 'I take regular breaks to stay alert'),
    ('Je laisse un passager conduire sans permis', 'I let an unlicensed passenger drive'),
  ], 1, 'La fatigue du conducteur met en danger tous les passagers.', 'Driver fatigue endangers every passenger.'),
  _q(Topic.behaviour, 'Un passager est agressif et gêne ma conduite :', 'A passenger is aggressive and disturbs my driving:', [
    ('Je me retourne pour discuter en roulant', 'I turn round to argue while driving'),
    ('Je m\'arrête en sécurité avant de régler le problème', 'I stop safely before dealing with it'),
    ('J\'accélère pour arriver plus vite', 'I speed up to arrive sooner'),
  ], 1, 'Ma priorité est de garder le contrôle du véhicule.', 'My priority is to keep control of the vehicle.'),
  _q(Topic.vehicle, 'Avant de prendre le service, je contrôle sur mon bus :', 'Before starting service I check on my bus:', [
    ('Freins, pneus, feux, portes et extincteur', 'Brakes, tyres, lights, doors and fire extinguisher'),
    ('La propreté des vitres seulement', 'Only that the windows are clean'),
    ('Rien, c\'est le travail du garage', 'Nothing, that is the garage\'s job'),
  ], 0, 'Le conducteur reste responsable de l\'état du véhicule qu\'il conduit.', 'The driver stays responsible for the condition of the vehicle.'),
  _q(Topic.speed, 'Dans un virage avec un bus plein :', 'In a bend with a full bus:', [
    ('Je ralentis avant le virage', 'I slow down before the bend'),
    ('Je freine dans le virage', 'I brake in the bend'),
    ('Je garde ma vitesse', 'I keep my speed'),
  ], 0, 'Les passagers sont projetés sur le côté : je règle ma vitesse avant d\'entrer.', 'Passengers are thrown sideways: I set my speed before entering.'),
  _q(Topic.priority, 'Un bus signale qu\'il quitte son arrêt en ville. Les autres conducteurs :', 'A bus signals it is leaving its stop in town. Other drivers:', [
    ('Doivent lui faciliter le passage quand c\'est possible en sécurité', 'Should let it out when it is safe to do so'),
    ('Doivent accélérer pour passer avant', 'Should speed up to get past first'),
    ('Peuvent le dépasser par la droite', 'May overtake it on the right'),
  ], 0, 'Laisser repartir le bus fluidifie la circulation, sans freinage brusque.', 'Letting the bus pull out keeps traffic flowing, without harsh braking.'),
  _q(Topic.safety, 'Un passager veut descendre entre deux arrêts, dans la circulation :', 'A passenger wants to get off between stops, in traffic:', [
    ('J\'ouvre la porte en roulant doucement', 'I open the door while moving slowly'),
    ('J\'attends le prochain arrêt ou un endroit sûr', 'I wait for the next stop or a safe place'),
    ('Je m\'arrête au milieu du carrefour', 'I stop in the middle of the junction'),
  ], 1, 'Descendre en pleine circulation expose le passager aux véhicules qui passent.', 'Getting off in traffic exposes the passenger to passing vehicles.'),
  _q(Topic.behaviour, 'Mon bus est long. Pour tourner dans une rue étroite :', 'My bus is long. To turn into a narrow street:', [
    ('Je prends large et je surveille l\'arrière dans les rétroviseurs', 'I swing wide and watch the rear in the mirrors'),
    ('Je tourne court', 'I turn tightly'),
    ('Je monte sur le trottoir', 'I mount the pavement'),
  ], 0, 'L\'arrière d\'un bus balaie l\'extérieur du virage et les roues arrière coupent l\'intérieur.', 'A bus\'s rear sweeps the outside of the turn while the rear wheels cut the inside.'),
  _q(Topic.safety, 'En cas d\'incendie dans le bus :', 'If a fire breaks out in the bus:', [
    ('Je continue jusqu\'au terminus', 'I carry on to the terminus'),
    ('Je m\'arrête, j\'ouvre les portes, je fais évacuer et j\'utilise l\'extincteur si possible', 'I stop, open the doors, get everyone out and use the extinguisher if possible'),
    ('Je ferme les portes pour étouffer le feu', 'I close the doors to smother the fire'),
  ], 1, 'L\'évacuation rapide des passagers passe avant tout.', 'Getting passengers out quickly comes first.'),
  _q(Topic.speed, 'Le car qui me précède roule à 60 km/h sur route. Ma distance de sécurité :', 'The coach ahead is doing 60 km/h on the road. My following distance:', [
    ('Au moins 2 secondes, davantage avec un véhicule lourd', 'At least 2 seconds, more in a heavy vehicle'),
    ('Un mètre suffit', 'One metre is enough'),
    ('Elle ne compte pas entre bus', 'It does not matter between buses'),
  ], 0, 'Un bus lourd a besoin de plus de place pour s\'arrêter qu\'une voiture.', 'A heavy bus needs more room to stop than a car.'),
  _q(Topic.behaviour, 'Les passagers doivent-ils attacher leur ceinture dans un car qui en est équipé ?', 'Must passengers wear seat belts in a coach fitted with them?', [
    ('Oui, et je le leur rappelle', 'Yes, and I remind them'),
    ('Non, seulement le conducteur', 'No, only the driver'),
    ('Seulement les enfants', 'Only children'),
  ], 0, 'En cas de choc, un passager non attaché est projeté dans le car.', 'In a crash an unbelted passenger is thrown around the coach.'),
];
