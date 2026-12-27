import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/reference.dart';
import '../../core/reseau.dart';
import '../../core/session.dart';
import '../inscription/saisie.dart' show emailValide;

/// Dossier de candidature du compte connecté (`GET /cohorte/sync/`). Le serveur ouvre le brouillon si une cohorte est ouverte.
class EtatCohorte {
  const EtatCohorte(this.dossier, this.ouverte);
  final Dossier? dossier;

  /// Cohorte qui accepte les dépôts, ou null.
  final Json? ouverte;
}

class Dossier {
  Dossier(this.j);
  final Json j;
  int get id => (j['srv'] as num).toInt();
  String get statut => '${j['status']}';
  String get reference => '${j['ref'] ?? ''}';
  Json get formulaire => j['form'] as Json;
  Json get pieces => ((j['pieces'] ?? const <String, dynamic>{}) as Map).cast<String, dynamic>();
  Json? get cohorte => j['cohort'] as Json?;
  String get nomCohorte => '${cohorte?['name'] ?? ''}';
  String get motif => '${(j['decision'] as Map?)?['motif'] ?? ''}'.trim();
  DateTime? get deposeLe => lireDate(j['submitted_at']);
  List<Json> get historique => ((j['history'] ?? const []) as List).cast<Json>();
  bool get brouillon => statut == 'brouillon';

  /// Formulaire recopié d'une candidature précédente.
  bool get repris => brouillon && historique.isNotEmpty && '${historique.first['detail'] ?? ''}'.startsWith('Formulaire repris');
}

final cohorteProvider = FutureProvider.autoDispose<EtatCohorte>((ref) async {
  if (ref.watch(moiProvider.select((u) => u?.id)) == null) return const EtatCohorte(null, null);
  // Un brouillon ne s'ouvre qu'avec sa version du serveur : modifier une copie ancienne effacerait des pièces et des réponses.
  // Tant qu'il est ouvert, le retour du réseau ne le recharge pas.
  var brouillon = false;
  bool redige(Json j) => (j['mine'] as Map?)?['status'] == 'brouillon';
  ref.listen(retourProvider, (_, _) {
    if (!brouillon) ref.invalidateSelf();
  });
  ref.read(reseauProvider);
  final d = await ref.read(apiProvider).lire('/cohorte/sync/', accepte: (j) => !redige(j)) as Json;
  brouillon = redige(d);
  return EtatCohorte(d['mine'] == null ? null : Dossier(d['mine'] as Json), d['open'] as Json?);
}, retry: (_, _) => null);

/* ── Listes du formulaire (mêmes valeurs que le site) ── */
Map<String, String> statuts() => {'en_cours': tr('Étudiant en cours de cursus'), 'finaliste': tr('Étudiant finaliste'), 'jeune_diplome': tr('Jeune diplômé (moins de 12 mois)')};
Map<String, String> jours() => {'lun': tr('Lun'), 'mar': tr('Mar'), 'mer': tr('Mer'), 'jeu': tr('Jeu'), 'ven': tr('Ven'), 'sam': tr('Sam')};
Map<String, String> niveauxOutils() => {'debutant': tr('Débutant'), 'intermediaire': tr('Intermédiaire'), 'avance': tr('Avancé')};
Map<String, String> niveauxLangue({bool aucune = false}) => {'courant': tr('Courant'), 'intermediaire': tr('Intermédiaire'), 'bases': tr('Bases'), if (aucune) 'aucune': tr('Aucune notion')};
Map<String, String> cofinancements() => {'oui': tr('Oui'), 'partiellement': tr('Partiellement'), 'non': tr('Non')};
const languesProposees = ['Lingala', 'Swahili', 'Kikongo', 'Tshiluba', 'Anglais', 'Espagnol', 'Portugais', 'Arabe', 'Allemand', 'Chinois (mandarin)'];
const zones = ['Afrique', 'Europe', 'Amérique du Nord', 'Amérique latine', 'Asie', 'Moyen-Orient', 'Océanie'];

Map<String, (String, String)> volets() => {
      '2A': (tr('Pilier 2A — Stage académique (RDC)'), tr('Validation du cursus universitaire (1 à 3 mois).')),
      '2B': (tr('Pilier 2B — Stage professionnel (RDC)'), tr('Immersion pratique et pré-embauche (3 à 6 mois).')),
      '2C': (tr('Pilier 2C — Stage à l’étranger'), tr('Immersion professionnelle hors RDC (critères renforcés, section E).')),
      'P3': (tr('Pilier 3 — Emploi étudiant à mi-temps'), tr('Travail flexible / vacations compatibles avec les cours.')),
      'P4': (tr('Pilier 4 — Training & Mentorat'), tr('Renforcement des compétences pratiques et accompagnement par un mentor.')),
      'P5': (tr('Pilier 5 — Projets & Entrepreneuriat'), tr('Développement ou incubation d’un projet d’entreprise ou d’auto-emploi.')),
    };

/// Sections, dans l'ordre. E n'est demandée que pour un stage à l'étranger ; P : pièces ; R : récapitulatif.
Map<String, String> sections() => {
      'A': tr('Identité et coordonnées'),
      'B': tr('Parcours académique'),
      'C': tr('Volets visés'),
      'D': tr('Compétences et expériences'),
      'E': tr('Stage à l’étranger'),
      'F': tr('Motivation et engagement'),
      'P': tr('Pièces justificatives'),
      'R': tr('Récapitulatif et dépôt'),
    };

Map<String, String> pieces({required bool etranger}) => {
      'identite': tr('Pièce d’identité (carte, passeport…)'),
      'statut_acad': tr('Statut académique : carte d’étudiant, attestation d’inscription ou relevé de notes'),
      'releve': tr('Relevé de notes de la dernière année'),
      if (etranger) 'passeport': tr('Copie du passeport (stage à l’étranger)'),
    };
const piecesExigees = {'identite', 'statut_acad', 'cv'};

/* ── Règles (backend/cohorte/flow.py) ── */
const rangPromotion = {'g0': 0, 'l1': 1, 'l2': 2, 'l3': 3, 'm1': 4, 'm2': 5, 'doc': 8, 'dip': 99};
const rangNiveau = {'bac': 0, 'pro': 1, 'bac2': 2, 'bac3': 3, 'bac4': 4, 'bac5': 5, 'ing': 5, 'doc': 8};
const finDeCycle = {'l2', 'l3', 'm2', 'doc'};

bool aLEtranger(Json f) => (f['C'] as Map)['volet1'] == '2C' || (f['C'] as Map)['volet2'] == '2C';
String anneeAcademique([DateTime? d]) {
  final x = d ?? DateTime.now();
  return x.month >= 9 ? '${x.year}-${x.year + 1}' : '${x.year - 1}-${x.year}';
}

/// Promotions et niveaux d'étude compatibles entre eux et avec le statut.
List<Choix> promotionsPossibles(Json b, Reference r, {bool selonNiveau = true}) {
  if (b['statut'] == 'jeune_diplome') return const [];
  final niveau = selonNiveau ? rangNiveau[b['niveau']] : null;
  return [for (final p in r.promotions) if (p.valeur != 'dip' && (b['statut'] != 'finaliste' || finDeCycle.contains(p.valeur)) && (niveau == null || rangPromotion[p.valeur]! >= niveau)) p];
}

List<Choix> niveauxPossibles(Json b, Reference r) {
  final diplome = b['statut'] == 'jeune_diplome', p = rangPromotion[b['promotion']];
  return [for (final n in r.niveaux) if (diplome ? (rangNiveau[n.valeur] ?? 0) >= 1 : p == null || (rangNiveau[n.valeur] ?? 0) <= p) n];
}

/// Retire ce qui ne concorde plus après un changement. Renvoie les champs vidés (`niveau`, `promotion`).
List<String> ajusterParcours(Json b, Reference r) {
  final vides = <String>[];
  if (b['statut'] == 'jeune_diplome') {
    b['promotion'] = 'dip';
    b['annee_acad'] = '';
  } else {
    final p = '${b['promotion'] ?? ''}';
    if (p.isNotEmpty && !promotionsPossibles(b, r, selonNiveau: false).any((x) => x.valeur == p)) {
      b['promotion'] = '';
      if (p != 'dip') vides.add('promotion');
    }
    b['annee_acad'] = anneeAcademique();
  }
  final n = '${b['niveau'] ?? ''}';
  if (n.isNotEmpty && !niveauxPossibles(b, r).any((x) => x.valeur == n)) {
    b['niveau'] = '';
    vides.add('niveau');
  }
  return vides;
}

/// Longueur comptée comme le serveur (un caractère composé d'un seul signe compte pour un).
int longueur(Object? s) => '${s ?? ''}'.trim().runes.length;
bool _vide(Object? v) => v == null || v is String && v.trim().isEmpty || v is List && v.isEmpty;
String _pli(String s) => normaliser(s.replaceAll('’', '')).replaceAll(RegExp(r'[^\x00-\x7f]'), '').replaceAll(RegExp(r'\s+'), ' ').trim();

/// Ce qui manque avant le dépôt, avec les mots du serveur : « A · sexe », « Pièce · CV »…
List<String> manques(Json f, Json pieces) {
  Json s(String k) => (f[k] as Map).cast<String, dynamic>();
  final a = s('A'), b = s('B'), c = s('C'), d = s('D'), e = s('E'), g = s('F'), adr = ((a['adresse'] ?? const {}) as Map);
  final tel = '${a['tel'] ?? ''}'.trim(), heures = int.tryParse('${b['dispo_heures'] ?? ''}') ?? 0;
  final aujourdhui = DateTime.now().toIso8601String().substring(0, 10);
  final prom = '${b['promotion'] ?? ''}', niv = rangNiveau[b['niveau']], sig = _pli('${g['signature'] ?? ''}');
  return [
    if (_vide(a['nom']) || _vide(a['prenom'])) 'A · nom et prénom',
    if (_vide(a['sexe'])) 'A · sexe',
    if (_vide(a['naissance_date']) || _vide(a['naissance_ville'])) 'A · date et lieu de naissance',
    if (_vide(a['nationalites'])) 'A · nationalité',
    if (_vide(adr['commune']) || _vide(adr['avenue'])) 'A · adresse (commune, avenue)',
    if (tel.isEmpty || tel.startsWith('+243') && chiffresCd(tel).length != 9) 'A · téléphone',
    if (!emailValide('${a['email'] ?? ''}')) 'A · e-mail',
    if (_vide(b['statut'])) 'B · statut actuel',
    if (_vide(b['university_id'])) 'B · université / institut',
    if (_vide(b['filiere'])) 'B · filière',
    if (_vide(b['niveau'])) 'B · niveau d’étude',
    if (_vide(b['resultat'])) 'B · résultat de la dernière année',
    if (heures < 1 || heures > 60) 'B · disponibilité hebdomadaire',
    if (b['statut'] == 'jeune_diplome') ...[
      if (niv != null && niv < 1) 'B · niveau d’étude : indiquez le diplôme obtenu',
    ] else if (!_vide(b['statut'])) ...[
      if (prom.isEmpty)
        'B · promotion / année d’études'
      else if (prom == 'dip' || !rangPromotion.containsKey(prom))
        'B · promotion incompatible avec votre statut'
      else if (b['statut'] == 'finaliste' && !finDeCycle.contains(prom))
        'B · promotion : choisissez une promotion de fin de cycle'
      else if (niv != null && niv > rangPromotion[prom]!)
        'B · niveau d’étude supérieur à la promotion',
    ],
    if (_vide(c['volet1'])) 'C · volet principal',
    if (!_vide(c['volet2']) && c['volet2'] == c['volet1']) 'C · le volet secondaire doit être différent',
    if (['bureautique', 'digital', 'francais', 'anglais'].any((k) => _vide(d[k]))) 'D · niveaux (outils et langues)',
    if (aLEtranger(f)) ...[
      if (_vide(e['zones'])) 'E · pays ou zones souhaités',
      if (_vide(e['passeport'])) 'E · passeport',
      if (e['passeport'] == 'oui' && (_vide(e['passeport_num']) || _vide(e['passeport_exp']) || '${e['passeport_exp']}'.compareTo(aujourdhui) < 0)) 'E · numéro et expiration du passeport',
      if (_vide(e['cofinancement'])) 'E · cofinancement',
      if (longueur(e['justification']) < 200) 'E · justification (200 caractères minimum)',
    ],
    if (longueur(g['motivation']) < 300) 'F · motivation (300 caractères minimum)',
    if (g['honneur'] != true) 'F · déclaration sur l’honneur',
    if (sig.isEmpty || sig != _pli('${a['prenom']} ${a['postnom'] ?? ''} ${a['nom']}') && sig != _pli('${a['prenom']} ${a['nom']}')) 'F · signature (votre nom complet)',
    if (_vide(pieces['identite'])) 'Pièce · pièce d’identité',
    if (_vide(pieces['statut_acad'])) 'Pièce · justificatif académique',
    if (_vide(pieces['cv'])) 'Pièce · CV',
  ];
}

/// Section concernée par un manque : « A · sexe » → A, « Pièce · CV » → P.
String sectionDe(String manque) => manque.startsWith('Pièce') ? 'P' : manque.substring(0, 1);

/// Texte affiché d'un manque, sans sa section et traduit.
String libelleManque(String m) {
  final t = tr(m), i = t.indexOf('· '), s = i < 0 ? t : t.substring(i + 2);
  return s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}

/// Établissement écrit à la main : gardé dans le brouillon, son nom est transmis au dépôt.
const _libre = 'app:';
String universiteLibre(String nom) => '$_libre${nom.trim()}';
String nomUniversite(Object? id, Reference r) {
  final s = '${id ?? ''}';
  return s.startsWith(_libre) ? s.substring(_libre.length) : r.nomUniversite(s) ?? '';
}
