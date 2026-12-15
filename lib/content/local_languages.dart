/// Learning the road in the languages of Congo: Lingala, Kituba
/// (Munukutuba), Lari, Vili and Téké. For each language: who speaks it,
/// how to learn with it, the words of the road and the main rules, each
/// with its French meaning so the learner can compare.
///
/// The road vocabulary of Congo mixes the local languages with French
/// loanwords ("permis", "feu rouge", "ceinture", "vitesse"): the phrases
/// keep them where speakers really use them.
///
/// [LocalLanguage.reviewed] is false for the languages whose phrases still
/// have to be checked by a native speaker before a wide release: the app
/// says so on their page.
library;

class Word {
  const Word(this.local, this.fr, {this.say});
  final String local, fr;

  /// How to say it, French spelling (stress in capitals).
  final String? say;
}

class Rule {
  const Rule(this.icon, this.local, this.fr);
  final String icon, local, fr;
}

class LocalLanguage {
  const LocalLanguage({
    required this.id,
    required this.name,
    required this.native,
    required this.where,
    required this.howTo,
    required this.greeting,
    required this.words,
    required this.rules,
    this.reviewed = false,
  });
  final String id, name, native, where, howTo, greeting;
  final List<Word> words;
  final List<Rule> rules;
  final bool reviewed;
}

const localLanguages = <LocalLanguage>[
  LocalLanguage(
    id: 'lingala',
    name: 'Lingala',
    native: 'Lingála',
    reviewed: true,
    where: 'Brazzaville, le nord du Congo, la musique et les taxis de tout le pays.',
    howTo: 'Lis la phrase en lingala à voix haute, puis la traduction. Les mots de la route '
        'viennent souvent du français (permis, feu rouge) : retiens surtout les verbes '
        'kotelema (s\'arrêter), kopesa nzela (céder le passage) et kokende malembe (aller doucement).',
    greeting: 'Mbote ! Tóyekola kotambwisa motuka malamu.',
    words: [
      Word('motuka', 'voiture', say: 'mo-TOU-ka'),
      Word('nzela', 'route, chemin', say: 'N-ZÈ-la'),
      Word('kotambwisa', 'conduire', say: 'ko-tam-BWI-sa'),
      Word('kotelema', 's\'arrêter', say: 'ko-tè-LÈ-ma'),
      Word('malembe', 'doucement', say: 'ma-LÈM-bè'),
      Word('mbangu', 'vite', say: 'M-BAN-gou'),
      Word('loboko ya mobali', 'à droite', say: 'lo-BO-ko ya mo-BA-li'),
      Word('loboko ya mwasi', 'à gauche', say: 'lo-BO-ko ya MWA-si'),
      Word('liboso', 'devant, tout droit', say: 'li-BO-so'),
      Word('mwinda ya motane', 'feu rouge', say: 'MWIN-da ya mo-TA-nè'),
      Word('mokaba', 'ceinture', say: 'mo-KA-ba'),
      Word('bato ya makolo', 'piétons', say: 'BA-to ya ma-KO-lo'),
      Word('kopesa nzela', 'céder le passage', say: 'ko-PÈ-sa N-ZÈ-la'),
      Word('kasike', 'casque', say: 'ka-SI-kè'),
    ],
    rules: [
      Rule('🛑', 'Soki mwinda ezali motane, telema liboso ya molongo.', 'Si le feu est rouge, arrête-toi avant la ligne.'),
      Rule('🪢', 'Kanga mokaba liboso ya kobanda kotambwisa.', 'Attache ta ceinture avant de commencer à conduire.'),
      Rule('🚶', 'Pesa nzela na bato ya makolo oyo bazali kokatisa nzela.', 'Laisse passer les piétons qui traversent.'),
      Rule('🐢', 'Na engumba, kotambwisa malembe : 50 km na ngonga.', 'En ville, roule doucement : 50 km/h.'),
      Rule('↪️', 'Liboso ya kobaluka, lakisa na clignotant.', 'Avant de tourner, mets le clignotant.'),
      Rule('⛑️', 'Soki ozali na moto, lata kasike.', 'À moto, porte le casque.'),
      Rule('🍺', 'Komela masanga te soki okotambwisa.', 'Ne bois pas d\'alcool si tu conduis.'),
      Rule('📵', 'Simu na loboko te ntango ozali kotambwisa.', 'Pas de téléphone en main en conduisant.'),
    ],
  ),
  LocalLanguage(
    id: 'kituba',
    name: 'Kituba',
    native: 'Kituba (Munukutuba)',
    where: 'Pointe-Noire, Dolisie, Nkayi et tout le sud du Congo, le long du chemin de fer.',
    howTo: 'Le kituba est la langue du marché et du taxi dans le sud. Répète chaque mot deux fois, '
        'puis lis la règle entière. Les verbes commencent par ku- : kutelama (s\'arrêter), '
        'kukwenda (aller). « Malembe » veut dire doucement, comme en lingala.',
    greeting: 'Mbote ! Beto longuka kunata motuka mbote.',
    words: [
      Word('motuka', 'voiture', say: 'mo-TOU-ka'),
      Word('nzila', 'route, chemin', say: 'N-ZI-la'),
      Word('kunata motuka', 'conduire', say: 'kou-NA-ta mo-TOU-ka'),
      Word('kutelama', 's\'arrêter', say: 'kou-tè-LA-ma'),
      Word('malembe', 'doucement', say: 'ma-LÈM-bè'),
      Word('nswalu', 'vite', say: 'N-SWA-lou'),
      Word('kuna kibakala', 'à droite', say: 'kou-na ki-ba-KA-la'),
      Word('kuna kikento', 'à gauche', say: 'kou-na ki-KÈN-to'),
      Word('na ntwala', 'devant', say: 'na N-TWA-la'),
      Word('feu rouge', 'feu rouge'),
      Word('mukaba', 'ceinture', say: 'mou-KA-ba'),
      Word('bantu ke tambula na makulu', 'piétons', say: 'BAN-tou kè tam-BOU-la na ma-KOU-lou'),
    ],
    rules: [
      Rule('🛑', 'Kana feu ke rouge, telama.', 'Si le feu est rouge, arrête-toi.'),
      Rule('🪢', 'Kanga mukaba ntete, ebuna nata motuka.', 'Attache ta ceinture d\'abord, puis conduis.'),
      Rule('🚶', 'Bika bantu ke tambula na makulu kuluta.', 'Laisse passer les piétons.'),
      Rule('🐢', 'Na mbanza, kwenda malembe : 50 km na ngunga.', 'En ville, va doucement : 50 km/h.'),
      Rule('⛑️', 'Na moto, lwata casque.', 'À moto, porte le casque.'),
      Rule('🍺', 'Nwa malafu ve kana nge ke nata motuka.', 'Ne bois pas d\'alcool si tu conduis.'),
    ],
  ),
  LocalLanguage(
    id: 'lari',
    name: 'Lari',
    native: 'Kilari',
    where: 'Brazzaville (Bacongo, Makélékélé) et le département du Pool.',
    howTo: 'Le lari est une langue kongo, proche du kituba : beaucoup de mots se ressemblent '
        '(nzila, malembe). Commence par les mots, écoute la prononciation, puis lis les règles. '
        'Les noms des feux et du permis se disent en français.',
    greeting: 'Mbote ! Tu longuka kuluta mu nzila mu mbote.',
    words: [
      Word('nzila', 'route, chemin', say: 'N-ZI-la'),
      Word('malembe', 'doucement', say: 'ma-LÈM-bè'),
      Word('kwenda', 'aller', say: 'KWÈN-da'),
      Word('telama', 'arrête-toi', say: 'tè-LA-ma'),
      Word('bantu', 'les gens', say: 'BAN-tou'),
      Word('mwinda', 'lumière, feu', say: 'MWIN-da'),
      Word('na ntwala', 'devant', say: 'na N-TWA-la'),
    ],
    rules: [
      Rule('🛑', 'Mwinda wa rouge : telama.', 'Feu rouge : arrête-toi.'),
      Rule('🚶', 'Bika bantu baluta.', 'Laisse passer les gens.'),
      Rule('🐢', 'Mu mbanza, kwenda malembe.', 'En ville, va doucement.'),
    ],
  ),
  LocalLanguage(
    id: 'vili',
    name: 'Vili',
    native: 'Civili',
    where: 'Pointe-Noire, Loango, Diosso et la côte du Kouilou.',
    howTo: 'Le vili est la langue historique du royaume de Loango, autour de Pointe-Noire. '
        'C\'est aussi une langue kongo : retrouve les mots communs avec le kituba, puis répète '
        'les règles courtes. Les termes techniques restent en français.',
    greeting: 'Mbote ! Tu longa nzila.',
    words: [
      Word('nzila', 'route, chemin', say: 'N-ZI-la'),
      Word('malembi', 'doucement', say: 'ma-LÈM-bi'),
      Word('telama', 'arrête-toi', say: 'tè-LA-ma'),
      Word('bantu', 'les gens', say: 'BAN-tou'),
      Word('mwinda', 'lumière, feu', say: 'MWIN-da'),
    ],
    rules: [
      Rule('🛑', 'Mwinda wa rouge : telama.', 'Feu rouge : arrête-toi.'),
      Rule('🐢', 'Kwenda malembi mu nzila.', 'Va doucement sur la route.'),
    ],
  ),
  LocalLanguage(
    id: 'teke',
    name: 'Téké',
    native: 'Kiteke',
    where: 'Les Plateaux (Djambala, Gamboma), le Pool et Brazzaville.',
    howTo: 'Le téké se parle sur les Plateaux, sur la route de Brazzaville à Ouesso. Sur la route '
        'nationale, retiens surtout « doucement » et « arrête-toi » : ce sont les deux mots qui '
        'sauvent des vies dans les villages.',
    greeting: 'Mbote !',
    words: [
      Word('nzila', 'route, chemin', say: 'N-ZI-la'),
      Word('malembe', 'doucement', say: 'ma-LÈM-bè'),
    ],
    rules: [],
  ),
];
