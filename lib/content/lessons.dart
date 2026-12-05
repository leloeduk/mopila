import '../app_state.dart';
import '../drive/city_exam.dart';
import '../exam/question_bank.dart';

/// One part of a lesson.
class LessonPart {
  const LessonPart(this.heading, this.body);
  final L heading, body;
}

/// A quick check at the end of a lesson.
class Check {
  const Check(this.q, this.answers, this.correct, this.why);
  final L q;
  final List<L> answers;
  final int correct;
  final L why;
}

/// A course lesson: read, check yourself, then practise (code questions on
/// [topic] or a drive of [drive] kind).
class Lesson {
  const Lesson(
    this.id,
    this.icon,
    this.title,
    this.summary,
    this.parts,
    this.keyPoints,
    this.checks, {
    this.topic,
    this.drive,
    this.pro = false,
    this.minutes = 4,
  });
  final String id, icon;
  final L title, summary;
  final List<LessonPart> parts;
  final List<L> keyPoints;
  final List<Check> checks;
  final Topic? topic;
  final MissionKind? drive;
  final bool pro;
  final int minutes;
}

const lessons = <Lesson>[
  // ================================================================ learner
  Lesson(
    'basics', '🚗',
    L('Les bases : s\'installer et démarrer', 'The basics: getting ready to drive'),
    L('Position, rétroviseurs, ceinture, angles morts.', 'Seat, mirrors, seat belt, blind spots.'),
    [
      LessonPart(L('Avant de partir', 'Before you drive off'), L(
        'Réglez le siège (bras légèrement pliés, jambes qui enfoncent le frein à fond), puis le volant et les trois rétroviseurs. '
            'Bouclez la ceinture, et vérifiez que chaque passager a bouclé la sienne. Faites le tour du véhicule : pneus, feux, rien sous la voiture.',
        'Adjust the seat (arms slightly bent, legs able to press the brake fully), then the wheel and the three mirrors. '
            'Fasten your seat belt and check every passenger did too. Walk around the car: tyres, lights, nothing underneath.')),
      LessonPart(L('Les angles morts', 'Blind spots'), L(
        'Les rétroviseurs ne montrent pas tout : une moto ou un piéton peut se cacher juste à côté de la voiture. '
            'Avant de démarrer, de changer de file ou de tourner, tournez la tête pour regarder par-dessus l\'épaule.',
        'Mirrors do not show everything: a motorbike or a pedestrian can hide right beside the car. '
            'Before moving off, changing lanes or turning, turn your head and look over your shoulder.')),
      LessonPart(L('Démarrer en sécurité', 'Moving off safely'), L(
        'Rétroviseur, clignotant, angle mort, puis on démarre doucement. Les deux mains sur le volant, le regard loin devant.',
        'Mirror, signal, blind spot, then move off gently. Both hands on the wheel, eyes far ahead.')),
    ],
    [
      L('Ceinture pour tous, à l\'avant comme à l\'arrière.', 'Seat belts for everyone, front and back.'),
      L('Rétroviseur → clignotant → angle mort → manœuvre.', 'Mirror → signal → blind spot → manoeuvre.'),
      L('Regarder loin devant, pas juste devant le capot.', 'Look far ahead, not just over the bonnet.'),
    ],
    [
      Check(L('Avant de changer de file, je dois :', 'Before changing lanes I must:'), [
        L('Mettre le clignotant seulement', 'Only signal'),
        L('Rétroviseur, clignotant, puis regarder l\'angle mort', 'Mirror, signal, then check the blind spot'),
        L('Klaxonner', 'Sound the horn'),
      ], 1, L('Le clignotant prévient, mais seul le regard dans l\'angle mort montre une moto cachée.', 'The signal warns others, but only a blind-spot check reveals a hidden motorbike.')),
      Check(L('La ceinture à l\'arrière est :', 'Rear seat belts are:'), [
        L('Facultative en ville', 'Optional in town'),
        L('Obligatoire', 'Compulsory'),
      ], 1, L('En cas de choc, un passager arrière sans ceinture est projeté vers l\'avant.', 'In a crash an unbelted rear passenger is thrown forward.')),
    ],
    topic: Topic.safety,
    drive: MissionKind.free,
  ),
  Lesson(
    'signs', '🛑',
    L('Les panneaux : formes et couleurs', 'Road signs: shapes and colours'),
    L('Reconnaître un panneau d\'un coup d\'œil.', 'Recognise a sign at a glance.'),
    [
      LessonPart(L('La forme dit le type', 'The shape tells the type'), L(
        'Triangle à bord rouge : danger (virage, école, chaussée glissante). Rond à bord rouge : interdiction (vitesse, sens interdit). '
            'Rond bleu : obligation (direction, rond-point). Carré ou rectangle : indication (parking, hôpital).',
        'Red-edged triangle: danger (bend, school, slippery road). Red-edged circle: prohibition (speed, no entry). '
            'Blue circle: mandatory (direction, roundabout). Square or rectangle: information (parking, hospital).')),
      LessonPart(L('Deux panneaux à part', 'Two special signs'), L(
        'Le STOP (octogone rouge) impose l\'arrêt complet à la ligne. Le cédez-le-passage (triangle pointe en bas) impose de laisser passer, sans forcément s\'arrêter.',
        'STOP (red octagon) requires a full stop at the line. Give way (downward triangle) requires letting traffic pass, without necessarily stopping.')),
      LessonPart(L('Quand il n\'y a pas de panneau', 'When there is no sign'), L(
        'Beaucoup de carrefours de quartier n\'ont aucun panneau : c\'est alors la priorité à droite. Les agents de circulation passent avant tout panneau ou feu.',
        'Many neighbourhood junctions have no sign at all: priority to the right applies. A traffic officer overrides any sign or light.')),
    ],
    [
      L('Triangle = danger, rond rouge = interdit, rond bleu = obligatoire.', 'Triangle = danger, red circle = forbidden, blue circle = mandatory.'),
      L('STOP : arrêt complet, toujours.', 'STOP: full stop, always.'),
      L('L\'agent de circulation passe avant les feux et les panneaux.', 'A traffic officer overrides lights and signs.'),
    ],
    [
      Check(L('Un rond bleu indique :', 'A blue circle means:'), [
        L('Une interdiction', 'A prohibition'),
        L('Une obligation', 'An obligation'),
        L('Un danger', 'A danger'),
      ], 1, L('Les panneaux ronds bleus donnent un ordre : direction obligatoire, rond-point…', 'Blue circles give an order: compulsory direction, roundabout…')),
      Check(L('Au STOP, la route est libre. Je :', 'At a STOP the road is clear. I:'), [
        L('Passe au ralenti', 'Roll through slowly'),
        L('M\'arrête complètement quand même', 'Still come to a full stop'),
      ], 1, L('L\'arrêt complet est obligatoire même si personne n\'arrive.', 'A full stop is required even if nobody is coming.')),
    ],
    topic: Topic.signs,
  ),
  Lesson(
    'priority', '🔀',
    L('Les priorités aux carrefours', 'Right of way at junctions'),
    L('Priorité à droite, STOP, rond-point, feux.', 'Priority to the right, STOP, roundabouts, lights.'),
    [
      LessonPart(L('Priorité à droite', 'Priority to the right'), L(
        'Sans panneau ni feu, je laisse passer les véhicules qui arrivent de ma droite. C\'est la règle par défaut dans les quartiers.',
        'With no sign or light, I let vehicles coming from my right go first. It is the default rule in neighbourhoods.')),
      LessonPart(L('Ronds-points', 'Roundabouts'), L(
        'À l\'entrée d\'un rond-point, on cède le passage à ceux qui sont déjà dessus (cédez-le-passage). '
            'On tourne dans le sens inverse des aiguilles d\'une montre et on met le clignotant droit avant sa sortie.',
        'Entering a roundabout, give way to traffic already on it. Drive anticlockwise and signal right before your exit.')),
      LessonPart(L('Feux et véhicules prioritaires', 'Lights and emergency vehicles'), L(
        'Feu rouge : arrêt à la ligne. Feu orange : arrêt, sauf si c\'est dangereux de freiner. '
            'Ambulance, pompiers ou police avec sirène : je me range pour les laisser passer.',
        'Red: stop at the line. Amber: stop, unless braking would be dangerous. Ambulance, fire or police with sirens: pull aside to let them through.')),
    ],
    [
      L('Pas de panneau = priorité à droite.', 'No sign = priority to the right.'),
      L('Rond-point : céder à ceux qui sont dessus, clignotant droit pour sortir.', 'Roundabout: give way to those on it, signal right to exit.'),
      L('Feu orange = arrêt si possible.', 'Amber = stop if you can.'),
    ],
    [
      Check(L('Carrefour sans panneau, une moto arrive de ma droite :', 'Unsigned junction, a motorbike comes from my right:'), [
        L('Je passe, je suis une voiture', 'I go, I am a car'),
        L('Je la laisse passer', 'I let it go first'),
      ], 1, L('La priorité à droite vaut pour tous les véhicules, motos comprises.', 'Priority to the right applies to every vehicle, motorbikes included.')),
      Check(L('Pour sortir d\'un rond-point :', 'To leave a roundabout:'), [
        L('Clignotant gauche', 'Left signal'),
        L('Clignotant droit', 'Right signal'),
        L('Pas de clignotant', 'No signal'),
      ], 1, L('Le clignotant droit annonce la sortie aux autres usagers.', 'The right signal tells others you are leaving.')),
    ],
    topic: Topic.priority,
    drive: MissionKind.exam,
  ),
  Lesson(
    'speed', '⏱️',
    L('Vitesses et distances', 'Speeds and distances'),
    L('Limitations, distance de sécurité, distance d\'arrêt.', 'Limits, following distance, stopping distance.'),
    [
      LessonPart(L('Les limitations', 'Speed limits'), L(
        'En agglomération : 50 km/h, souvent moins près des écoles et des marchés. Sur route nationale : 80 km/h en général. '
            'Une limitation est un maximum, pas un objectif : la pluie, la nuit et la foule imposent de rouler moins vite.',
        'In towns: 50 km/h, often less near schools and markets. On national roads: usually 80 km/h. '
            'A limit is a maximum, not a target: rain, night and crowds call for less.')),
      LessonPart(L('La règle des 2 secondes', 'The two-second rule'), L(
        'Laissez au moins 2 secondes entre vous et le véhicule devant (3 ou plus sous la pluie). Repérez un poteau : vous devez y passer 2 secondes après lui.',
        'Keep at least 2 seconds behind the vehicle ahead (3 or more in rain). Pick a post: you should pass it 2 seconds after the vehicle ahead.')),
      LessonPart(L('Distance d\'arrêt', 'Stopping distance'), L(
        'Distance d\'arrêt = distance parcourue pendant la réaction (environ 1 seconde) + distance de freinage. '
            'À 50 km/h il faut environ 25 m pour s\'arrêter ; à 80 km/h, plus de 50 m. La distance de freinage est multipliée par 4 quand la vitesse double.',
        'Stopping distance = distance covered while reacting (about 1 second) + braking distance. '
            'At 50 km/h you need about 25 m to stop; at 80 km/h over 50 m. Braking distance quadruples when speed doubles.')),
    ],
    [
      L('50 en ville, 80 sur route nationale (sauf panneau).', '50 in town, 80 on national roads (unless signed).'),
      L('2 secondes de distance, 3 sous la pluie.', '2-second gap, 3 in the rain.'),
      L('Vitesse ×2 = freinage ×4.', 'Speed ×2 = braking ×4.'),
    ],
    [
      Check(L('Je double ma vitesse. Ma distance de freinage :', 'I double my speed. My braking distance:'), [
        L('Double', 'Doubles'),
        L('Est multipliée par 4', 'Quadruples'),
      ], 1, L('L\'énergie à dissiper croît avec le carré de la vitesse.', 'The energy to shed grows with the square of the speed.')),
      Check(L('Sous la pluie, je garde au moins :', 'In the rain I keep at least:'), [
        L('1 seconde', '1 second'),
        L('3 secondes', '3 seconds'),
      ], 1, L('La route glissante allonge le freinage : il faut plus de marge.', 'A slippery road lengthens braking: you need more margin.')),
    ],
    topic: Topic.speed,
  ),
  Lesson(
    'city', '🏙️',
    L('Conduire en ville', 'Driving in town'),
    L('Piétons, motos, marchés, stationnement.', 'Pedestrians, motorbikes, markets, parking.'),
    [
      LessonPart(L('Les usagers vulnérables', 'Vulnerable road users'), L(
        'Piétons, enfants, vendeurs, cyclistes et motos peuvent surgir à tout moment, surtout près des marchés, des écoles et des arrêts de bus. '
            'Ralentissez, couvrez le frein et laissez de la place sur le côté.',
        'Pedestrians, children, street vendors, cyclists and motorbikes can appear at any moment, especially near markets, schools and bus stops. '
            'Slow down, cover the brake and leave room at the side.')),
      LessonPart(L('Motos et taxis', 'Motorbikes and taxis'), L(
        'Les motos se faufilent : regardez dans les rétroviseurs avant chaque mouvement. Un taxi peut s\'arrêter brusquement pour un client : gardez vos distances.',
        'Motorbikes weave through traffic: check mirrors before every move. A taxi may stop suddenly for a passenger: keep your distance.')),
      LessonPart(L('Stationner', 'Parking'), L(
        'Jamais sur un passage piéton, devant une sortie, ni en double file. Signalez-vous avec le clignotant et regardez avant d\'ouvrir la portière.',
        'Never on a crossing, in front of an exit or double-parked. Signal, and look before opening your door.')),
    ],
    [
      L('Près des marchés et écoles : vitesse réduite, pied prêt à freiner.', 'Near markets and schools: slow, foot ready to brake.'),
      L('Les motos sont partout : rétroviseurs et angles morts.', 'Motorbikes are everywhere: mirrors and blind spots.'),
      L('Pas de double file, pas sur les passages piétons.', 'No double parking, nothing on crossings.'),
    ],
    [
      Check(L('Un ballon roule sur la route près d\'une école :', 'A ball rolls into the road near a school:'), [
        L('Je continue, ce n\'est qu\'un ballon', 'I carry on, it is just a ball'),
        L('Je freine : un enfant peut suivre', 'I brake: a child may follow'),
      ], 1, L('Le ballon annonce souvent un enfant qui court derrière.', 'A ball often means a child running after it.')),
      Check(L('Avant d\'ouvrir ma portière côté rue :', 'Before opening my door on the road side:'), [
        L('Je regarde dans le rétroviseur et par-dessus l\'épaule', 'I check the mirror and over my shoulder'),
        L('J\'ouvre vite', 'I open it quickly'),
      ], 0, L('Une moto qui arrive peut heurter la portière.', 'An oncoming motorbike can hit the door.')),
    ],
    topic: Topic.behaviour,
    drive: MissionKind.free,
  ),
  Lesson(
    'road', '🛣️',
    L('Sur la route nationale', 'On the national road'),
    L('Dépasser, camions, villages, fatigue.', 'Overtaking, trucks, villages, fatigue.'),
    [
      LessonPart(L('Dépasser en sécurité', 'Overtaking safely'), L(
        'Ne dépassez que si vous voyez loin et que la ligne est discontinue. Jamais dans un virage, en haut d\'une côte ou à l\'approche d\'un village. '
            'Un camion est long : il faut beaucoup de place et de temps pour le doubler.',
        'Only overtake when you can see far ahead and the line is broken. Never on a bend, at the top of a hill or entering a village. '
            'A truck is long: overtaking it takes a lot of room and time.')),
      LessonPart(L('Traverser les villages', 'Through villages'), L(
        'À l\'entrée d\'un village, revenez à 50 km/h. Enfants, animaux, étals au bord de la route : soyez prêt à vous arrêter.',
        'Entering a village, go back to 50 km/h. Children, animals and roadside stalls: be ready to stop.')),
      LessonPart(L('Route dégradée et fatigue', 'Damaged roads and fatigue'), L(
        'Nids-de-poule, sable, véhicule en panne sans signalisation : regardez loin et réduisez la vitesse. '
            'Faites une pause toutes les 2 heures ; la somnolence tue autant que l\'alcool.',
        'Potholes, sand, broken-down vehicles without warning: look far ahead and slow down. '
            'Take a break every 2 hours; drowsiness kills as much as alcohol.')),
    ],
    [
      L('Dépasser seulement avec visibilité et ligne discontinue.', 'Overtake only with visibility and a broken line.'),
      L('Village = 50 km/h et vigilance.', 'Village = 50 km/h and alertness.'),
      L('Pause toutes les 2 heures.', 'Break every 2 hours.'),
    ],
    [
      Check(L('Je peux dépasser :', 'I may overtake:'), [
        L('Dans un virage si je klaxonne', 'On a bend if I sound the horn'),
        L('En ligne droite dégagée, ligne discontinue', 'On a clear straight with a broken line'),
      ], 1, L('Il faut voir assez loin pour finir le dépassement sans danger.', 'You must see far enough to finish overtaking safely.')),
      Check(L('Après 2 heures de route, je :', 'After 2 hours of driving I:'), [
        L('Fais une pause', 'Take a break'),
        L('Accélère pour arriver plus vite', 'Speed up to arrive sooner'),
      ], 0, L('La fatigue réduit les réflexes ; une pause de 15 minutes aide beaucoup.', 'Fatigue slows reflexes; a 15-minute break helps a lot.')),
    ],
    topic: Topic.behaviour,
    drive: MissionKind.trip,
  ),
  Lesson(
    'night_rain', '🌧️',
    L('Nuit et saison des pluies', 'Night and rainy season'),
    L('Feux, éblouissement, aquaplaning.', 'Lights, glare, aquaplaning.'),
    [
      LessonPart(L('La nuit', 'At night'), L(
        'Allumez les feux dès la tombée du jour. Feux de route hors agglomération quand personne n\'arrive en face, feux de croisement sinon. '
            'Ébloui ? Regardez le bord droit de la route et ralentissez. Beaucoup de piétons et de cyclistes ne sont pas éclairés.',
        'Switch lights on at dusk. High beam outside towns when nobody is coming, dipped otherwise. '
            'Dazzled? Look at the right edge of the road and slow down. Many pedestrians and cyclists are unlit.')),
      LessonPart(L('Sous la pluie', 'In the rain'), L(
        'Les premières pluies rendent la route très glissante (poussière et huile). Ralentissez, doublez les distances, allumez les feux. '
            'Une flaque profonde peut cacher un trou : contournez-la ou passez très doucement. Si la voiture flotte (aquaplaning), levez le pied sans freiner brusquement.',
        'The first rains make the road very slippery (dust and oil). Slow down, double the gap, lights on. '
            'A deep puddle can hide a hole: avoid it or go through very slowly. If the car floats (aquaplaning), ease off without braking hard.')),
    ],
    [
      L('La nuit : croisement dès qu\'un véhicule arrive en face.', 'At night: dip your lights for oncoming traffic.'),
      L('Pluie : vitesse réduite, distances doublées.', 'Rain: lower speed, double distances.'),
      L('Aquaplaning : lever le pied, tenir le volant droit.', 'Aquaplaning: ease off, keep the wheel straight.'),
    ],
    [
      Check(L('Une voiture arrive en face la nuit :', 'A car comes towards me at night:'), [
        L('Je garde mes feux de route', 'I keep high beam'),
        L('Je passe en feux de croisement', 'I switch to dipped beam'),
      ], 1, L('Les feux de route éblouissent le conducteur d\'en face.', 'High beam dazzles the oncoming driver.')),
      Check(L('La voiture « flotte » sur l\'eau :', 'The car "floats" on water:'), [
        L('Je freine fort', 'I brake hard'),
        L('Je lève le pied et tiens le volant', 'I ease off and hold the wheel'),
      ], 1, L('Freiner fort sur l\'eau fait perdre le contrôle.', 'Braking hard on water causes loss of control.')),
    ],
    topic: Topic.safety,
  ),
  Lesson(
    'safety', '🩹',
    L('Sécurité et premiers secours', 'Safety and first aid'),
    L('Alcool, téléphone, accident : protéger, alerter, secourir.', 'Alcohol, phone, accidents: protect, alert, help.'),
    [
      LessonPart(L('Les trois dangers', 'The three dangers'), L(
        'Alcool et drogues ralentissent les réflexes et donnent une fausse confiance. Le téléphone au volant multiplie le risque d\'accident. '
            'La vitesse aggrave tout : un choc à 60 km/h équivaut à une chute de plus de 4 étages.',
        'Alcohol and drugs slow reflexes and give false confidence. A phone at the wheel multiplies crash risk. '
            'Speed makes everything worse: a crash at 60 km/h is like falling more than 4 floors.')),
      LessonPart(L('En cas d\'accident', 'At a crash'), L(
        'PROTÉGER : warnings, triangle, mettre tout le monde à l\'abri hors de la route. ALERTER : appeler les secours (police, pompiers, ambulance) en donnant le lieu exact. '
            'SECOURIR : ne pas déplacer un blessé sauf danger immédiat, ne pas retirer le casque d\'un motard, le couvrir et lui parler.',
        'PROTECT: hazard lights, warning triangle, get everyone safe off the road. ALERT: call emergency services (police, fire, ambulance) with the exact place. '
            'HELP: do not move an injured person unless in immediate danger, never remove a rider\'s helmet, keep them warm and talk to them.')),
    ],
    [
      L('Zéro alcool, zéro téléphone au volant.', 'Zero alcohol, zero phone at the wheel.'),
      L('Protéger → Alerter → Secourir.', 'Protect → Alert → Help.'),
      L('Ne jamais retirer le casque d\'un motard blessé.', 'Never remove an injured rider\'s helmet.'),
    ],
    [
      Check(L('Premier geste face à un accident :', 'First thing to do at a crash:'), [
        L('Protéger la zone (warnings, triangle)', 'Protect the scene (hazards, triangle)'),
        L('Sortir les blessés de la voiture', 'Pull the injured out of the car'),
      ], 0, L('Sans protection, un deuxième accident peut faire d\'autres victimes.', 'Without protection a second crash can hurt more people.')),
      Check(L('Un motard blessé porte son casque :', 'An injured rider wears a helmet:'), [
        L('Je le lui enlève pour qu\'il respire', 'I take it off so he can breathe'),
        L('Je le laisse', 'I leave it on'),
      ], 1, L('Retirer le casque peut aggraver une blessure à la nuque.', 'Removing it can worsen a neck injury.')),
    ],
    topic: Topic.vehicle,
  ),
  // ================================================================ professional
  Lesson(
    'pro_taxi', '🚕',
    L('Chauffeur de taxi', 'Taxi driver'),
    L('Confort du client, prise et dépose en sécurité.', 'Passenger comfort, safe pick-up and drop-off.'),
    [
      LessonPart(L('La conduite souple', 'Smooth driving'), L(
        'Le client juge un chauffeur à son confort : accélérations progressives, freinage anticipé, virages pris lentement. '
            'Regardez loin devant pour ne jamais freiner au dernier moment.',
        'Passengers judge a driver by comfort: gradual acceleration, early braking, slow cornering. '
            'Look far ahead so you never brake at the last moment.')),
      LessonPart(L('Prendre et déposer un client', 'Picking up and dropping off'), L(
        'Arrêtez-vous uniquement là où c\'est permis, le long du trottoir, jamais en double file ni dans un carrefour. '
            'Clignotant, arrêt complet, puis le client descend côté trottoir.',
        'Only stop where it is allowed, along the kerb, never double-parked or in a junction. '
            'Signal, stop completely, then the passenger gets out on the pavement side.')),
      LessonPart(L('Le véhicule et la sécurité', 'Vehicle and safety'), L(
        'Contrôle quotidien : pneus, freins, feux, essuie-glaces. Ne transportez jamais plus de passagers que de places et de ceintures.',
        'Daily check: tyres, brakes, lights, wipers. Never carry more passengers than seats and belts.')),
    ],
    [
      L('Freinage anticipé, virages lents : le client est à l\'aise.', 'Early braking, slow corners: a comfortable passenger.'),
      L('Arrêt seulement le long du trottoir, jamais en double file.', 'Stop only along the kerb, never double-parked.'),
      L('Une place = un passager = une ceinture.', 'One seat = one passenger = one belt.'),
    ],
    [
      Check(L('Un client vous hèle de l\'autre côté du carrefour :', 'A passenger waves from across the junction:'), [
        L('Je m\'arrête au milieu du carrefour', 'I stop in the middle of the junction'),
        L('Je traverse et m\'arrête plus loin le long du trottoir', 'I cross and stop further on along the kerb'),
      ], 1, L('S\'arrêter dans un carrefour bloque et met tout le monde en danger.', 'Stopping in a junction blocks traffic and endangers everyone.')),
    ],
    topic: Topic.behaviour,
    drive: MissionKind.taxi,
    pro: true,
  ),
  Lesson(
    'pro_moto', '🏍️',
    L('Moto-taxi', 'Motorbike taxi'),
    L('Casques, un seul passager, visibilité.', 'Helmets, one passenger, being seen.'),
    [
      LessonPart(L('Protéger le passager', 'Protecting the passenger'), L(
        'Casque attaché pour le conducteur ET pour le passager. Un seul passager, assis à califourchon, pieds sur les repose-pieds. '
            'Pas de bagage qui dépasse ou déséquilibre la moto.',
        'Fastened helmets for the rider AND the passenger. One passenger only, astride, feet on the footrests. '
            'No luggage that sticks out or unbalances the bike.')),
      LessonPart(L('Être vu', 'Being seen'), L(
        'Phare allumé de jour comme de nuit, gilet ou vêtements clairs. Ne restez jamais dans l\'angle mort d\'un camion ou d\'un bus : '
            'si vous ne voyez pas son rétroviseur, il ne vous voit pas.',
        'Headlight on day and night, bright vest or clothing. Never stay in a truck or bus blind spot: '
            'if you cannot see its mirror, it cannot see you.')),
      LessonPart(L('Se faufiler, mais pas n\'importe comment', 'Filtering, but carefully'), L(
        'Se faufiler entre les voitures surprend les conducteurs : vitesse très réduite, jamais à droite d\'un véhicule qui tourne à droite. '
            'Sous la pluie, la moto glisse : freinez en douceur, avec les deux freins, en ligne droite.',
        'Weaving between cars surprises drivers: very low speed, never on the right of a vehicle turning right. '
            'In the rain the bike slides: brake gently, with both brakes, in a straight line.')),
    ],
    [
      L('Deux casques attachés, un seul passager.', 'Two fastened helmets, one passenger.'),
      L('Phare allumé, tenue visible.', 'Headlight on, visible clothing.'),
      L('Jamais dans l\'angle mort d\'un camion.', 'Never in a truck\'s blind spot.'),
    ],
    [
      Check(L('Combien de passagers sur une moto-taxi ?', 'How many passengers on a motorbike taxi?'), [
        L('Un seul', 'One'),
        L('Deux si ce sont des enfants', 'Two if they are children'),
      ], 0, L('Chaque passager en plus déséquilibre la moto et n\'est pas protégé.', 'Each extra passenger unbalances the bike and is unprotected.')),
    ],
    topic: Topic.safety,
    pro: true,
  ),
  Lesson(
    'pro_delivery', '📦',
    L('Chauffeur-livreur', 'Delivery driver'),
    L('Planifier, charger, livrer sans se presser.', 'Plan, load, deliver without rushing.'),
    [
      LessonPart(L('Préparer la tournée', 'Planning the round'), L(
        'Classez les adresses dans un ordre logique avant de partir. Un trajet bien préparé évite les demi-tours et la précipitation.',
        'Sort addresses in a logical order before leaving. A well-planned round avoids U-turns and rushing.')),
      LessonPart(L('Le chargement', 'The load'), L(
        'Arrimez la charge : un colis libre devient un projectile au freinage. Respectez la charge maximale ; un véhicule surchargé freine mal.',
        'Secure the load: a loose parcel becomes a projectile when braking. Respect the maximum load; an overloaded vehicle brakes badly.')),
      LessonPart(L('À l\'adresse', 'At the address'), L(
        'Stationnez sans gêner, warnings si l\'arrêt est court, et évitez les marches arrière : si nécessaire, faites-vous guider.',
        'Park without obstructing, hazards for a short stop, and avoid reversing: if needed, get someone to guide you.')),
    ],
    [
      L('Tournée planifiée = moins de stress.', 'Planned round = less stress.'),
      L('Charge arrimée et jamais au-delà du maximum.', 'Load secured and never above the maximum.'),
      L('Le retard ne justifie jamais un excès de vitesse.', 'Being late never justifies speeding.'),
    ],
    [
      Check(L('Je suis en retard pour une livraison :', 'I am late for a delivery:'), [
        L('Je dépasse la limitation un peu', 'I go a bit over the limit'),
        L('Je préviens le client et je garde une conduite sûre', 'I warn the customer and keep driving safely'),
      ], 1, L('Quelques minutes gagnées ne valent pas un accident.', 'A few minutes saved are not worth a crash.')),
    ],
    topic: Topic.vehicle,
    drive: MissionKind.delivery,
    pro: true,
  ),
  Lesson(
    'pro_bus', '🚌',
    L('Transport en commun et bus', 'Buses and public transport'),
    L('Passagers debout, arrêts, surcharge.', 'Standing passengers, stops, overloading.'),
    [
      LessonPart(L('Des passagers debout', 'Standing passengers'), L(
        'Dans un bus, un freinage brusque fait tomber les passagers. Anticipez tout : feux, piétons, véhicules qui s\'arrêtent. Démarrez seulement portes fermées.',
        'In a bus, harsh braking throws passengers over. Anticipate everything: lights, pedestrians, stopping vehicles. Move off only with doors closed.')),
      LessonPart(L('Les arrêts', 'Stops'), L(
        'Arrêt complet à l\'arrêt prévu, le long du trottoir, jamais au milieu de la chaussée. Vérifiez rétroviseurs et portes avant de repartir.',
        'Full stop at the planned stop, along the kerb, never in the middle of the road. Check mirrors and doors before moving off.')),
      LessonPart(L('Surcharge et repos', 'Overloading and rest'), L(
        'Ne dépassez jamais le nombre de places autorisé : un bus surchargé freine et tourne mal. Respectez les temps de repos : la fatigue est la première cause d\'accident des chauffeurs professionnels.',
        'Never exceed the authorised capacity: an overloaded bus brakes and turns badly. Respect rest times: fatigue is the leading crash cause for professional drivers.')),
    ],
    [
      L('Freinage anticipé : les passagers debout ne tombent pas.', 'Early braking: standing passengers stay up.'),
      L('Portes fermées avant de démarrer.', 'Doors closed before moving off.'),
      L('Jamais de surcharge.', 'Never overload.'),
    ],
    [
      Check(L('Je peux démarrer :', 'I may move off:'), [
        L('Dès que le dernier passager monte', 'As soon as the last passenger boards'),
        L('Quand les portes sont fermées et la voie libre', 'When doors are closed and the way is clear'),
      ], 1, L('Un passager peut tomber par une porte ouverte.', 'A passenger can fall through an open door.')),
    ],
    topic: Topic.behaviour,
    drive: MissionKind.bus,
    pro: true,
  ),
  Lesson(
    'pro_eco', '🌱',
    L('Éco-conduite', 'Eco-driving'),
    L('Moins de carburant, moins d\'usure, plus de sécurité.', 'Less fuel, less wear, more safety.'),
    [
      LessonPart(L('Anticiper', 'Anticipate'), L(
        'Lever le pied tôt plutôt que freiner tard : la voiture ralentit seule et ne consomme presque rien. Une vitesse régulière économise jusqu\'à 15 % de carburant.',
        'Lift off early rather than braking late: the car slows by itself and uses almost no fuel. A steady speed saves up to 15% fuel.')),
      LessonPart(L('L\'entretien', 'Maintenance'), L(
        'Des pneus bien gonflés consomment moins et freinent mieux. Coupez le moteur lors des longues attentes. Un véhicule entretenu tombe moins en panne.',
        'Properly inflated tyres use less fuel and brake better. Switch off the engine during long waits. A maintained vehicle breaks down less.')),
    ],
    [
      L('Lever le pied tôt.', 'Lift off early.'),
      L('Vitesse régulière.', 'Steady speed.'),
      L('Pneus gonflés, moteur coupé à l\'arrêt prolongé.', 'Tyres inflated, engine off during long stops.'),
    ],
    [
      Check(L('Pour économiser du carburant :', 'To save fuel:'), [
        L('J\'accélère fort puis je freine fort', 'I accelerate hard then brake hard'),
        L('J\'anticipe et roule à vitesse régulière', 'I anticipate and keep a steady speed'),
      ], 1, L('Chaque coup de frein gaspille l\'énergie de l\'accélération.', 'Every brake wastes the energy of the acceleration.')),
    ],
    topic: Topic.behaviour,
    drive: MissionKind.taxi,
    pro: true,
  ),
];

Lesson lessonById(String id) => lessons.firstWhere((l) => l.id == id);
