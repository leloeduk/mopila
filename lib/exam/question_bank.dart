import '../app_state.dart';
import 'road_signs.dart';

enum Topic {
  signs(L('Panneaux', 'Signs')),
  priority(L('Priorités', 'Right of way')),
  speed(L('Vitesse et distances', 'Speed and distance')),
  safety(L('Sécurité', 'Safety')),
  behaviour(L('Conduite', 'Driving')),
  vehicle(L('Véhicule et secours', 'Vehicle and first aid'));

  const Topic(this.label);
  final L label;
}

class Question {
  const Question(
    this.topic,
    this.q,
    this.answers,
    this.correct,
    this.why, {
    this.sign,
  });
  final Topic topic;
  final L q;
  final List<L> answers;
  final int correct;
  final L why;
  final Sign? sign;
}

/// Training questions based on the general rules of the road (Vienna
/// convention). They are practice material, not the official exam.
const questionBank = <Question>[
  // ---------------------------------------------------------------- signs
  Question(
    Topic.signs,
    L('Que signifie ce panneau ?', 'What does this sign mean?'),
    [
      L('Je ralentis seulement si quelqu\'un arrive', 'I slow down only if someone is coming'),
      L('Je m\'arrête obligatoirement à la ligne, puis je cède le passage', 'I must stop at the line, then give way'),
      L('Je klaxonne et je passe', 'I sound the horn and go'),
    ],
    1,
    L(
      'Au STOP, l\'arrêt complet est obligatoire même si la route est libre, puis on laisse passer tous les véhicules.',
      'At a STOP sign you must come to a full stop even if the road is clear, then give way to all traffic.',
    ),
    sign: Sign.stop,
  ),
  Question(
    Topic.signs,
    L('Ce panneau m\'indique :', 'This sign tells me:'),
    [
      L('Cédez le passage à l\'intersection', 'Give way at the junction'),
      L('Danger : virage', 'Danger: bend'),
      L('Fin d\'interdiction', 'End of restriction'),
    ],
    0,
    L(
      'Le triangle pointe en bas : je dois laisser passer les véhicules de la route que je rejoins. L\'arrêt n\'est obligatoire que si c\'est nécessaire.',
      'The downward triangle means I must give way to traffic on the road I am joining. Stopping is only required if needed.',
    ),
    sign: Sign.giveWay,
  ),
  Question(
    Topic.signs,
    L('Puis-je entrer dans cette rue ?', 'May I enter this street?'),
    [
      L('Oui, si je roule doucement', 'Yes, if I drive slowly'),
      L('Non, c\'est un sens interdit', 'No, entry is forbidden'),
      L('Oui, seulement la nuit', 'Yes, only at night'),
    ],
    1,
    L(
      'Le disque rouge à barre blanche interdit l\'accès à tous les véhicules dans ce sens.',
      'The red disc with a white bar forbids all vehicles from entering in this direction.',
    ),
    sign: Sign.noEntry,
  ),
  Question(
    Topic.signs,
    L('Ce panneau indique :', 'This sign shows:'),
    [
      L('Une route à sens unique', 'A one-way road'),
      L('Une sortie d\'autoroute', 'A motorway exit'),
      L('Un parking', 'A car park'),
    ],
    0,
    L(
      'Le panneau carré bleu à flèche blanche signale une voie à sens unique dans le sens de la flèche.',
      'The blue square sign with a white arrow marks a one-way road in the direction of the arrow.',
    ),
    sign: Sign.oneWay,
  ),
  Question(
    Topic.signs,
    L('Sur cette route, je suis :', 'On this road, I:'),
    [
      L('Prioritaire aux prochaines intersections', 'Have right of way at the next junctions'),
      L('Obligé de céder le passage à droite', 'Must give way to the right'),
      L('Sur une route interdite aux camions', 'Am on a road closed to lorries'),
    ],
    0,
    L(
      'Le losange jaune signale une route prioritaire : les véhicules des routes transversales doivent me céder le passage.',
      'The yellow diamond marks a priority road: traffic from side roads must give way to me.',
    ),
    sign: Sign.priorityRoad,
  ),
  Question(
    Topic.signs,
    L('Après ce panneau :', 'After this sign:'),
    [
      L('Je reste prioritaire', 'I keep right of way'),
      L('Je ne suis plus prioritaire', 'I no longer have right of way'),
      L('Je dois m\'arrêter', 'I must stop'),
    ],
    1,
    L(
      'Le losange barré annonce la fin de la route prioritaire : la priorité à droite s\'applique à nouveau, sauf autre signalisation.',
      'The crossed-out diamond ends the priority road: give way to the right applies again unless signs say otherwise.',
    ),
    sign: Sign.endPriority,
  ),
  Question(
    Topic.signs,
    L('Ce panneau annonce :', 'This sign warns of:'),
    [
      L('Un passage à niveau', 'A level crossing'),
      L('Une intersection où je dois céder le passage à droite', 'A junction where I must give way to the right'),
      L('Une route prioritaire', 'A priority road'),
    ],
    1,
    L(
      'Le triangle avec une croix annonce une intersection où s\'applique la priorité à droite.',
      'The triangle with a cross warns of a junction where traffic from the right has priority.',
    ),
    sign: Sign.priorityRight,
  ),
  Question(
    Topic.signs,
    L('Quelle est la vitesse maximale autorisée ?', 'What is the speed limit?'),
    [
      L('30 km/h', '30 km/h'),
      L('50 km/h', '50 km/h'),
      L('Pas de limite', 'No limit'),
    ],
    1,
    L(
      'Le disque rouge avec un nombre indique la vitesse maximale autorisée, ici 50 km/h.',
      'A red disc with a number gives the maximum speed, here 50 km/h.',
    ),
    sign: Sign.speed50,
  ),
  Question(
    Topic.signs,
    L('Ce panneau me demande de :', 'This sign tells me to:'),
    [
      L('Ne pas dépasser 30 km/h', 'Not exceed 30 km/h'),
      L('Rouler au moins à 30 km/h', 'Drive at least 30 km/h'),
      L('Garder 30 m de distance', 'Keep a 30 m gap'),
    ],
    0,
    L(
      'C\'est une limitation : 30 km/h au maximum, souvent près des écoles ou dans les quartiers.',
      'It is a limit: 30 km/h at most, often near schools or in residential streets.',
    ),
    sign: Sign.speed30,
  ),
  Question(
    Topic.signs,
    L('Ce panneau interdit :', 'This sign forbids:'),
    [
      L('De dépasser les véhicules à moteur (sauf deux-roues)', 'Overtaking motor vehicles (except two-wheelers)'),
      L('De klaxonner', 'Sounding the horn'),
      L('De rouler à deux de front', 'Driving side by side'),
    ],
    0,
    L(
      'Deux voitures dans un disque rouge : interdiction de dépasser.',
      'Two cars in a red disc: no overtaking.',
    ),
    sign: Sign.noOvertaking,
  ),
  Question(
    Topic.signs,
    L('Ici, je peux :', 'Here I may:'),
    [
      L('Stationner', 'Park'),
      L('M\'arrêter un instant pour déposer un passager', 'Stop briefly to drop off a passenger'),
      L('Ni m\'arrêter ni stationner', 'Neither stop nor park'),
    ],
    2,
    L(
      'Le disque bleu barré d\'une croix rouge interdit l\'arrêt et le stationnement.',
      'The blue disc with a red cross forbids both stopping and parking.',
    ),
    sign: Sign.noStopping,
  ),
  Question(
    Topic.signs,
    L('Avec ce panneau, je peux m\'arrêter pour déposer quelqu\'un ?', 'With this sign, may I stop to drop someone off?'),
    [
      L('Oui, l\'arrêt est permis mais pas le stationnement', 'Yes, stopping is allowed but not parking'),
      L('Non, tout arrêt est interdit', 'No, all stopping is forbidden'),
      L('Seulement les taxis', 'Only taxis'),
    ],
    0,
    L(
      'Une seule barre rouge : stationnement interdit. L\'arrêt bref (conducteur à bord) reste autorisé.',
      'A single red bar means no parking. A brief stop with the driver aboard is still allowed.',
    ),
    sign: Sign.noParking,
  ),
  Question(
    Topic.signs,
    L('Ce panneau annonce :', 'This sign warns of:'),
    [
      L('Un carrefour à sens giratoire', 'A roundabout'),
      L('Un demi-tour obligatoire', 'A compulsory U-turn'),
      L('Une zone de travaux', 'Road works'),
    ],
    0,
    L(
      'Le triangle avec trois flèches en cercle annonce un rond-point. Je ralentis et je cède le passage aux véhicules déjà engagés si la signalisation l\'indique.',
      'The triangle with three circling arrows warns of a roundabout. I slow down and give way to vehicles already on it when signed.',
    ),
    sign: Sign.roundaboutAhead,
  ),
  Question(
    Topic.signs,
    L('Dans un rond-point, je tourne :', 'On a roundabout I go round:'),
    [
      L('Dans le sens des aiguilles d\'une montre', 'Clockwise'),
      L('Dans le sens inverse des aiguilles d\'une montre', 'Anticlockwise'),
      L('Dans le sens que je veux', 'Either way'),
    ],
    1,
    L(
      'On circule à droite : le rond-point se contourne par la droite, donc dans le sens inverse des aiguilles d\'une montre.',
      'Traffic keeps right, so the roundabout is driven anticlockwise.',
    ),
    sign: Sign.roundaboutMandatory,
  ),
  Question(
    Topic.signs,
    L('Ce panneau bleu signale :', 'This blue sign marks:'),
    [
      L('Un passage pour piétons', 'A pedestrian crossing'),
      L('Une zone piétonne interdite aux piétons', 'A zone closed to pedestrians'),
      L('Un arrêt de bus', 'A bus stop'),
    ],
    0,
    L(
      'Panneau d\'indication d\'un passage piéton : je dois laisser traverser un piéton qui s\'engage ou manifeste l\'intention de traverser.',
      'It marks a pedestrian crossing: I must let a pedestrian cross who is on it or clearly about to cross.',
    ),
    sign: Sign.pedestrianCrossing,
  ),
  Question(
    Topic.signs,
    L('Ce panneau m\'avertit :', 'This sign warns me of:'),
    [
      L('De la sortie d\'une école ou de la présence d\'enfants', 'A school or children nearby'),
      L('D\'un marché', 'A market'),
      L('D\'une zone de jeu pour adultes', 'An adult play area'),
    ],
    0,
    L(
      'Danger : enfants. Je ralentis fortement et je reste prêt à freiner.',
      'Danger: children. I slow down a lot and get ready to brake.',
    ),
    sign: Sign.childrenAhead,
  ),
  Question(
    Topic.signs,
    L('À la prochaine intersection :', 'At the next junction:'),
    [
      L('Je ne peux pas tourner à gauche', 'I may not turn left'),
      L('Je dois tourner à gauche', 'I must turn left'),
      L('Je peux faire demi-tour', 'I may make a U-turn'),
    ],
    0,
    L(
      'Disque rouge avec flèche barrée : interdiction de tourner à gauche.',
      'Red disc with a crossed arrow: no left turn.',
    ),
    sign: Sign.noLeftTurn,
  ),
  Question(
    Topic.signs,
    L('Ce panneau interdit :', 'This sign forbids:'),
    [
      L('Le demi-tour', 'U-turns'),
      L('Le stationnement', 'Parking'),
      L('Le dépassement', 'Overtaking'),
    ],
    0,
    L('Flèche en U barrée : demi-tour interdit.', 'A crossed U-shaped arrow: no U-turn.'),
    sign: Sign.noUTurn,
  ),
  Question(
    Topic.signs,
    L('Ce panneau bleu rond signifie :', 'This round blue sign means:'),
    [
      L('Je peux tourner à droite si je veux', 'I may turn right if I wish'),
      L('Je dois tourner à droite', 'I must turn right'),
      L('Interdit de tourner à droite', 'No right turn'),
    ],
    1,
    L(
      'Les disques bleus sont des obligations : direction obligatoire à droite.',
      'Round blue signs are orders: turn right only.',
    ),
    sign: Sign.turnRight,
  ),
  Question(
    Topic.signs,
    L('Ce panneau annonce :', 'This sign warns of:'),
    [
      L('Des feux tricolores', 'Traffic lights'),
      L('Un passage à niveau', 'A level crossing'),
      L('Une station-service', 'A petrol station'),
    ],
    0,
    L(
      'Le triangle avec un feu annonce une intersection réglée par des feux.',
      'The triangle with a light warns of junction traffic lights.',
    ),
    sign: Sign.trafficLightsAhead,
  ),
  Question(
    Topic.signs,
    L('Ce panneau annonce :', 'This sign warns of:'),
    [
      L('Un virage à droite', 'A bend to the right'),
      L('Une route glissante', 'A slippery road'),
      L('Une sortie à droite obligatoire', 'A compulsory right exit'),
    ],
    0,
    L('Danger : virage à droite. Je ralentis avant le virage.', 'Danger: bend to the right. I slow down before it.'),
    sign: Sign.bendRight,
  ),
  Question(
    Topic.signs,
    L('Ce panneau indique :', 'This sign shows:'),
    [
      L('Une chaussée rétrécie', 'The road narrows'),
      L('Un pont', 'A bridge'),
      L('Une voie réservée aux bus', 'A bus lane'),
    ],
    0,
    L(
      'La chaussée se rétrécit : je serre à droite et je reste attentif aux véhicules en face.',
      'The road narrows: I keep right and watch for oncoming traffic.',
    ),
    sign: Sign.roadNarrows,
  ),
  Question(
    Topic.signs,
    L('Dans cette zone, il est interdit :', 'In this zone it is forbidden to:'),
    [
      L('De klaxonner, sauf danger immédiat', 'Sound the horn, except in immediate danger'),
      L('D\'écouter la radio', 'Play the radio'),
      L('De rouler vitres ouvertes', 'Drive with windows open'),
    ],
    0,
    L(
      'Signaux sonores interdits (près des hôpitaux par exemple). Le klaxon reste permis pour éviter un accident.',
      'No horn (near hospitals for instance). The horn is still allowed to prevent an accident.',
    ),
    sign: Sign.noHorn,
  ),
  Question(
    Topic.signs,
    L('Ce panneau impose :', 'This sign requires:'),
    [
      L('D\'aller tout droit', 'Going straight ahead'),
      L('Une route à sens unique', 'A one-way road'),
      L('Une vitesse minimale', 'A minimum speed'),
    ],
    0,
    L('Disque bleu flèche vers le haut : direction obligatoire tout droit.', 'Blue disc with an up arrow: straight ahead only.'),
    sign: Sign.straightOnly,
  ),

  // ---------------------------------------------------------------- lights
  Question(
    Topic.priority,
    L('Le feu est rouge :', 'The light is red:'),
    [
      L('Je m\'arrête avant la ligne d\'arrêt', 'I stop before the stop line'),
      L('Je passe si personne ne vient', 'I go if nobody is coming'),
      L('Je passe en klaxonnant', 'I go while sounding the horn'),
    ],
    0,
    L(
      'Le feu rouge impose l\'arrêt absolu. Le franchir est une faute grave, éliminatoire à l\'examen.',
      'A red light means stop. Running it is a serious offence and fails the test.',
    ),
    sign: Sign.lightRed,
  ),
  Question(
    Topic.priority,
    L('Le feu passe au jaune (orange) alors que je suis proche :', 'The light turns amber when I am close:'),
    [
      L('J\'accélère pour passer', 'I speed up to get through'),
      L('Je m\'arrête, sauf si je ne peux plus le faire en sécurité', 'I stop, unless I can no longer do so safely'),
      L('Je fais un appel de phares', 'I flash my headlights'),
    ],
    1,
    L(
      'Le feu jaune fixe signifie arrêt, sauf si l\'arrêt brutal serait dangereux (trop près de la ligne).',
      'Steady amber means stop, unless stopping suddenly would be dangerous (too close to the line).',
    ),
    sign: Sign.lightAmber,
  ),
  Question(
    Topic.priority,
    L('Le feu est vert. Puis-je m\'engager dans le carrefour encombré ?', 'The light is green. May I enter the blocked junction?'),
    [
      L('Oui, le vert me donne le droit', 'Yes, green gives me the right'),
      L('Non, je n\'avance que si je peux dégager le carrefour', 'No, I only go if I can clear the junction'),
      L('Oui, en klaxonnant', 'Yes, if I sound the horn'),
    ],
    1,
    L(
      'Le vert autorise à passer, mais on ne s\'engage jamais si on risque de rester bloqué au milieu du carrefour.',
      'Green allows you to go, but never enter if you may get stuck in the middle of the junction.',
    ),
    sign: Sign.lightGreen,
  ),
  Question(
    Topic.priority,
    L('Le feu jaune clignote :', 'The amber light is flashing:'),
    [
      L('Je passe avec prudence en appliquant les règles de priorité', 'I proceed carefully, applying the priority rules'),
      L('Je dois m\'arrêter comme au rouge', 'I must stop as at red'),
      L('J\'ai la priorité', 'I have right of way'),
    ],
    0,
    L(
      'Un feu jaune clignotant signale un danger : je ralentis et j\'applique la signalisation ou la priorité à droite.',
      'A flashing amber light warns of danger: I slow down and apply the signs or the give-way-to-the-right rule.',
    ),
    sign: Sign.lightFlashingAmber,
  ),

  // ---------------------------------------------------------------- priority
  Question(
    Topic.priority,
    L(
      'À une intersection sans panneau ni feu, qui passe en premier ?',
      'At a junction with no sign or light, who goes first?',
    ),
    [
      L('Le véhicule le plus gros', 'The biggest vehicle'),
      L('Le véhicule qui vient de droite', 'The vehicle coming from the right'),
      L('Celui qui va le plus vite', 'The fastest one'),
    ],
    1,
    L(
      'Sans signalisation, la règle est la priorité à droite.',
      'With no signs, traffic from the right has priority.',
    ),
  ),
  Question(
    Topic.priority,
    L(
      'Un agent de circulation me fait signe de passer alors que le feu est rouge :',
      'A traffic officer waves me on while the light is red:',
    ),
    [
      L('J\'obéis à l\'agent', 'I obey the officer'),
      L('J\'attends le vert', 'I wait for green'),
      L('Je klaxonne pour le prévenir', 'I sound the horn to warn him'),
    ],
    0,
    L(
      'Les ordres de l\'agent priment sur les feux et les panneaux.',
      'The officer\'s signals override lights and signs.',
    ),
  ),
  Question(
    Topic.priority,
    L(
      'Une ambulance arrive derrière moi, sirène et gyrophare allumés :',
      'An ambulance comes up behind me with siren and lights on:',
    ),
    [
      L('Je continue normalement', 'I carry on as normal'),
      L('Je facilite son passage en me rangeant dès que possible', 'I make way by pulling over as soon as it is safe'),
      L('Je freine brusquement au milieu de la voie', 'I brake hard in the middle of the lane'),
    ],
    1,
    L(
      'Les véhicules prioritaires en intervention doivent pouvoir passer : je me range sans danger.',
      'Emergency vehicles on call must be let through: I pull over safely.',
    ),
  ),
  Question(
    Topic.priority,
    L(
      'Je sors d\'un parking ou d\'une cour pour rejoindre la route :',
      'I leave a car park or a yard to join the road:',
    ),
    [
      L('Je suis prioritaire', 'I have right of way'),
      L('Je cède le passage à tous les usagers de la route', 'I give way to all road users'),
      L('La priorité à droite s\'applique', 'Give way to the right applies'),
    ],
    1,
    L(
      'En sortant d\'une propriété ou d\'un parking, on cède le passage à tous, y compris aux piétons sur le trottoir.',
      'When leaving private ground or a car park you give way to everyone, pedestrians on the pavement included.',
    ),
  ),
  Question(
    Topic.priority,
    L(
      'Un piéton s\'engage sur un passage piéton devant moi :',
      'A pedestrian steps onto a zebra crossing ahead of me:',
    ),
    [
      L('Je m\'arrête pour le laisser traverser', 'I stop to let them cross'),
      L('Je klaxonne pour qu\'il se dépêche', 'I sound the horn to hurry them'),
      L('Je le contourne', 'I drive around them'),
    ],
    0,
    L(
      'Le piéton engagé ou qui s\'apprête à traverser sur un passage est prioritaire.',
      'A pedestrian on or about to use a crossing has priority.',
    ),
  ),
  Question(
    Topic.priority,
    L('Je veux tourner à gauche à un carrefour. Je dois :', 'I want to turn left at a junction. I must:'),
    [
      L('Laisser passer les véhicules qui arrivent en face', 'Give way to oncoming vehicles'),
      L('Passer avant ceux d\'en face', 'Go before oncoming traffic'),
      L('Allumer mes feux de détresse', 'Switch on my hazard lights'),
    ],
    0,
    L(
      'En tournant à gauche, on coupe la trajectoire de ceux qui arrivent en face : on les laisse passer.',
      'Turning left crosses the path of oncoming traffic, so you let it pass.',
    ),
  ),

  // ---------------------------------------------------------------- speed
  Question(
    Topic.speed,
    L(
      'La distance de sécurité avec le véhicule devant correspond au minimum à :',
      'The safe gap to the vehicle ahead is at least:',
    ),
    [
      L('Environ 2 secondes', 'About 2 seconds'),
      L('Une demi-seconde', 'Half a second'),
      L('La longueur d\'une voiture', 'One car length'),
    ],
    0,
    L(
      'Repère simple : au moins 2 secondes entre le passage du véhicule devant et le mien au même point. Davantage sous la pluie.',
      'A simple rule: at least 2 seconds between the car ahead passing a point and you passing it. More in the rain.',
    ),
  ),
  Question(
    Topic.speed,
    L('Sous une forte pluie, je dois :', 'In heavy rain I must:'),
    [
      L('Ralentir et augmenter les distances', 'Slow down and leave bigger gaps'),
      L('Rouler plus vite pour sortir de la pluie', 'Drive faster to get out of the rain'),
      L('Allumer les feux de détresse et continuer', 'Turn on hazards and keep going'),
    ],
    0,
    L(
      'Sur route mouillée, la distance de freinage augmente fortement : on ralentit et on s\'éloigne du véhicule devant.',
      'On a wet road braking distance rises sharply: slow down and drop back.',
    ),
  ),
  Question(
    Topic.speed,
    L('Si ma vitesse double, ma distance de freinage :', 'If my speed doubles, my braking distance:'),
    [
      L('Double', 'Doubles'),
      L('Est multipliée par environ 4', 'Becomes about 4 times longer'),
      L('Reste la même', 'Stays the same'),
    ],
    1,
    L(
      'La distance de freinage croît avec le carré de la vitesse : deux fois plus vite, environ quatre fois plus long.',
      'Braking distance grows with the square of speed: twice as fast, about four times as far.',
    ),
  ),
  Question(
    Topic.speed,
    L('La limitation de vitesse est :', 'The speed limit is:'),
    [
      L('Une vitesse à atteindre', 'A speed to reach'),
      L('Un maximum, à adapter aux conditions', 'A maximum, to adapt to conditions'),
      L('Valable seulement de jour', 'Only valid by day'),
    ],
    1,
    L(
      'On ne doit jamais dépasser la limite, et on roule moins vite si la visibilité, la route ou la circulation l\'exigent.',
      'Never exceed the limit, and drive slower when visibility, road or traffic require it.',
    ),
  ),
  Question(
    Topic.speed,
    L('Je suis ébloui la nuit par les phares d\'un véhicule en face :', 'At night I am dazzled by oncoming headlights:'),
    [
      L('Je ralentis et regarde le bord droit de la route', 'I slow down and look at the right edge of the road'),
      L('J\'allume mes pleins phares pour répondre', 'I switch on full beam in return'),
      L('Je ferme les yeux un instant', 'I close my eyes for a moment'),
    ],
    0,
    L(
      'En cas d\'éblouissement, on ralentit et on fixe le bord droit pour garder sa trajectoire.',
      'When dazzled, slow down and look at the right edge to keep your line.',
    ),
  ),

  // ---------------------------------------------------------------- behaviour
  Question(
    Topic.behaviour,
    L('Je dépasse un véhicule :', 'I overtake a vehicle:'),
    [
      L('Par la gauche, après avoir vérifié et mis mon clignotant', 'On the left, after checking and signalling'),
      L('Par la droite si c\'est plus rapide', 'On the right if it is quicker'),
      L('Sans clignotant si personne ne me suit', 'Without signalling if nobody follows'),
    ],
    0,
    L(
      'On dépasse par la gauche : rétroviseurs, angle mort, clignotant, puis on se rabat à droite en laissant de la place.',
      'Overtake on the left: mirrors, blind spot, signal, then move back right leaving room.',
    ),
  ),
  Question(
    Topic.behaviour,
    L('Avant de tourner ou de changer de voie, je dois :', 'Before turning or changing lane I must:'),
    [
      L('Mettre mon clignotant à l\'avance', 'Signal in good time'),
      L('Mettre mon clignotant pendant la manœuvre seulement', 'Signal only during the manoeuvre'),
      L('Klaxonner', 'Sound the horn'),
    ],
    0,
    L(
      'Le clignotant prévient les autres avant la manœuvre. L\'oublier est sanctionné à l\'examen.',
      'The indicator warns others before the manoeuvre. Forgetting it is marked down in the test.',
    ),
  ),
  Question(
    Topic.behaviour,
    L('Sur une route à double sens, je circule :', 'On a two-way road I drive:'),
    [
      L('Au milieu de la chaussée', 'In the middle of the road'),
      L('Sur la partie droite de la chaussée', 'On the right-hand side'),
      L('Là où il y a le moins de trous', 'Wherever there are fewest potholes'),
    ],
    1,
    L(
      'Au Congo on circule à droite. On reste sur la moitié droite de la route et on ne mord pas sur la voie d\'en face.',
      'In Congo traffic drives on the right. Keep to the right half and do not cut into the oncoming lane.',
    ),
  ),
  Question(
    Topic.behaviour,
    L('Téléphoner en tenant le téléphone en conduisant est :', 'Holding a phone to call while driving is:'),
    [
      L('Autorisé à faible vitesse', 'Allowed at low speed'),
      L('Interdit', 'Forbidden'),
      L('Autorisé dans les embouteillages', 'Allowed in traffic jams'),
    ],
    1,
    L(
      'Le téléphone tenu en main distrait fortement et est interdit au volant.',
      'A hand-held phone is a major distraction and is forbidden while driving.',
    ),
  ),
  Question(
    Topic.behaviour,
    L('Un taxi s\'arrête brusquement devant moi pour prendre un client :', 'A taxi stops suddenly ahead to pick up a fare:'),
    [
      L('Je garde mes distances pour pouvoir freiner à temps', 'I keep my distance so I can brake in time'),
      L('Je le colle pour qu\'il avance', 'I tailgate it so it moves on'),
      L('Je le dépasse par la droite sur le trottoir', 'I pass it on the right on the pavement'),
    ],
    0,
    L(
      'Les taxis et minibus s\'arrêtent souvent sans prévenir : la distance de sécurité permet d\'éviter le choc.',
      'Taxis and minibuses often stop without warning: a safe gap avoids a crash.',
    ),
  ),
  Question(
    Topic.behaviour,
    L('Je veux faire un créneau. Avant de reculer :', 'I want to parallel park. Before reversing:'),
    [
      L('Je mets mon clignotant et je vérifie autour du véhicule', 'I signal and check all around the car'),
      L('Je recule vite pour gêner moins longtemps', 'I reverse fast to block traffic less'),
      L('Je n\'ai rien à vérifier', 'I need not check anything'),
    ],
    0,
    L(
      'On signale son intention puis on contrôle rétroviseurs et angles morts : piétons et deux-roues passent souvent derrière.',
      'Signal your intention, then check mirrors and blind spots: pedestrians and bikes often pass behind.',
    ),
  ),
  Question(
    Topic.behaviour,
    L('Je m\'arrête au STOP. Où dois-je arrêter mes roues ?', 'I stop at a STOP sign. Where should my wheels stop?'),
    [
      L('Avant la ligne blanche', 'Before the white line'),
      L('Sur le passage piéton', 'On the zebra crossing'),
      L('Au milieu du carrefour', 'In the middle of the junction'),
    ],
    0,
    L(
      'On s\'arrête avant la ligne d\'arrêt, puis on avance doucement si la visibilité est insuffisante.',
      'Stop before the stop line, then creep forward if visibility is poor.',
    ),
  ),

  // ---------------------------------------------------------------- safety
  Question(
    Topic.safety,
    L('La ceinture de sécurité doit être portée :', 'The seat belt must be worn:'),
    [
      L('Seulement sur la route nationale', 'Only on main roads'),
      L('Par tous les occupants, même en ville', 'By everyone, even in town'),
      L('Seulement par le conducteur', 'Only by the driver'),
    ],
    1,
    L(
      'La ceinture protège à toute vitesse, à l\'avant comme à l\'arrière.',
      'The belt protects at any speed, front and back.',
    ),
  ),
  Question(
    Topic.safety,
    L('Après avoir bu de l\'alcool :', 'After drinking alcohol:'),
    [
      L('Un café suffit pour conduire', 'A coffee is enough to drive'),
      L('Le mieux est de ne pas conduire', 'Best not to drive'),
      L('Je conduis plus vite pour rentrer tôt', 'I drive faster to get home sooner'),
    ],
    1,
    L(
      'L\'alcool ralentit les réflexes et réduit la vigilance ; seul le temps l\'élimine. On confie le volant à quelqu\'un d\'autre.',
      'Alcohol slows reflexes and dulls attention; only time removes it. Let someone else drive.',
    ),
  ),
  Question(
    Topic.safety,
    L('Je ressens de la fatigue au volant :', 'I feel tired at the wheel:'),
    [
      L('J\'ouvre la fenêtre et je continue', 'I open the window and carry on'),
      L('Je m\'arrête dans un endroit sûr pour me reposer', 'I stop somewhere safe to rest'),
      L('J\'accélère pour arriver vite', 'I speed up to arrive sooner'),
    ],
    1,
    L(
      'Seule une pause réelle combat la fatigue : on s\'arrête en sécurité.',
      'Only a real break deals with tiredness: stop somewhere safe.',
    ),
  ),
  Question(
    Topic.safety,
    L('Un jeune enfant voyage dans la voiture :', 'A young child travels in the car:'),
    [
      L('Il peut voyager sur les genoux d\'un adulte', 'They may sit on an adult\'s lap'),
      L('Il doit être attaché dans un siège adapté', 'They must be strapped into a suitable child seat'),
      L('Il peut voyager debout entre les sièges', 'They may stand between the seats'),
    ],
    1,
    L(
      'Dans un choc, les bras d\'un adulte ne retiennent pas un enfant : il faut un dispositif adapté à sa taille.',
      'In a crash an adult\'s arms cannot hold a child: use a seat suited to their size.',
    ),
  ),
  Question(
    Topic.safety,
    L('Les feux de détresse (warnings) servent à :', 'Hazard lights are used to:'),
    [
      L('Stationner n\'importe où', 'Park anywhere'),
      L('Signaler un danger ou un véhicule immobilisé', 'Warn of danger or a stopped vehicle'),
      L('Remercier un autre conducteur', 'Thank another driver'),
    ],
    1,
    L(
      'Les warnings signalent un danger : panne, accident, ralentissement brusque.',
      'Hazards warn of danger: breakdown, crash, sudden slowdown.',
    ),
  ),
  Question(
    Topic.safety,
    L('Les deux-roues (motos-taxis, vélos) :', 'Two-wheelers (moto-taxis, bicycles):'),
    [
      L('Sont souvent dans mes angles morts : je les vérifie', 'Are often in my blind spots: I check for them'),
      L('Doivent toujours me céder le passage', 'Must always give way to me'),
      L('Ne comptent pas comme des usagers', 'Do not count as road users'),
    ],
    0,
    L(
      'Petits et rapides, ils se glissent dans les angles morts : un coup d\'œil avant chaque changement de direction.',
      'Small and quick, they slip into blind spots: glance before every change of direction.',
    ),
  ),

  // ---------------------------------------------------------------- vehicle
  Question(
    Topic.vehicle,
    L('Témoin rouge d\'huile allumé en roulant :', 'The red oil warning light comes on while driving:'),
    [
      L('Je m\'arrête dès que possible et je coupe le moteur', 'I stop as soon as possible and switch the engine off'),
      L('Je continue jusqu\'à la maison', 'I carry on home'),
      L('J\'accélère pour faire circuler l\'huile', 'I rev to circulate the oil'),
    ],
    0,
    L(
      'Un voyant rouge signale un problème grave : continuer peut détruire le moteur.',
      'A red warning light signals a serious fault: carrying on can wreck the engine.',
    ),
  ),
  Question(
    Topic.vehicle,
    L('La pression des pneus se vérifie :', 'Tyre pressure should be checked:'),
    [
      L('Pneus froids, régulièrement', 'With cold tyres, regularly'),
      L('Après un long trajet sous le soleil', 'After a long drive in the sun'),
      L('Jamais, c\'est le garagiste', 'Never, that is the mechanic\'s job'),
    ],
    0,
    L(
      'La chaleur fausse la mesure : on vérifie à froid. Un pneu sous-gonflé use plus et tient moins la route.',
      'Heat skews the reading: check cold. An under-inflated tyre wears faster and grips less.',
    ),
  ),
  Question(
    Topic.vehicle,
    L('J\'arrive le premier sur un accident avec blessés :', 'I am first at a crash with injured people:'),
    [
      L('Je protège, j\'alerte les secours, puis je secours', 'I protect, call for help, then give aid'),
      L('Je sors les blessés de la voiture tout de suite', 'I pull the injured out of the car at once'),
      L('Je donne à boire aux blessés', 'I give the injured something to drink'),
    ],
    0,
    L(
      'Protéger (warnings, triangle), alerter les secours, secourir sans déplacer un blessé sauf danger immédiat (incendie).',
      'Protect (hazards, triangle), call help, then aid without moving a casualty unless in immediate danger (fire).',
    ),
  ),
  Question(
    Topic.vehicle,
    L('Mes freins deviennent mous et la pédale s\'enfonce :', 'My brakes feel spongy and the pedal sinks:'),
    [
      L('Je fais contrôler le véhicule avant de reprendre la route', 'I have the car checked before driving again'),
      L('Je freine plus fort et je continue', 'I brake harder and carry on'),
      L('C\'est normal par temps chaud', 'It is normal in hot weather'),
    ],
    0,
    L(
      'Une pédale molle signale souvent une fuite ou de l\'air dans le circuit : danger, contrôle immédiat.',
      'A soft pedal often means a leak or air in the system: dangerous, get it checked now.',
    ),
  ),
  Question(
    Topic.vehicle,
    L('Le triangle de présignalisation se place :', 'The warning triangle is placed:'),
    [
      L('Assez loin derrière le véhicule pour prévenir les autres', 'Far enough behind the car to warn others'),
      L('Sur le toit de la voiture', 'On the car roof'),
      L('Juste devant le pare-chocs avant', 'Just in front of the front bumper'),
    ],
    0,
    L(
      'Il doit être visible suffisamment tôt par ceux qui arrivent : on le pose en amont du véhicule arrêté.',
      'Approaching drivers must see it in time, so place it well behind the stopped car.',
    ),
  ),
  Question(
    Topic.vehicle,
    L('Mes essuie-glaces laissent des traces :', 'My wipers leave streaks:'),
    [
      L('Je remplace les balais', 'I replace the blades'),
      L('Je roule sans eux', 'I drive without them'),
      L('C\'est sans importance', 'It does not matter'),
    ],
    0,
    L(
      'Une bonne visibilité est vitale, surtout pendant les grosses pluies de la saison humide.',
      'Good visibility is vital, especially in heavy rainy-season downpours.',
    ),
  ),
];
