import '../../core/api.dart';
import '../../core/config.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';

/// Équipe d'un compte Coordination, Administrateur, Entreprise ou Université (backend/accounts/team_views.py) : membres, invitations, tâches.
const cheminEquipe = '/auth/team/';

/// Les tâches par domaine, dans l'ordre du site (frontend/public/js/team.js). Vrai : sensible.
List<(String, List<(String, String, bool)>)> domaines() => [
      (tr('Utilisateurs'), [
        ('admin.users.view', tr('Consulter les comptes'), false),
        ('admin.users.status', tr('Valider, réactiver ou suspendre un compte'), false),
        ('admin.users.edit', tr('Modifier un compte'), false),
        ('admin.users.password', tr('Réinitialiser un mot de passe'), true),
        ('admin.users.delete', tr('Supprimer un compte'), true),
      ]),
      (tr('Sécurité'), [
        ('admin.sec.view', tr('Consulter le tableau de sécurité'), false),
        ('admin.sec.unlock', tr('Débloquer un compte'), false),
        ('admin.sec.revoke', tr('Révoquer une session'), false),
        ('admin.journal.view', tr('Consulter le journal d’audit'), false),
      ]),
      (tr('Référentiels et paramètres'), [
        ('admin.ref.univ', tr('Valider, fusionner ou rejeter les établissements'), false),
        ('admin.ref.fields', tr('Gérer les filières et les villes'), false),
        ('admin.settings', tr('Modifier les paramètres de la plateforme'), true),
        ('admin.points.budget', tr('Fixer et valider les budgets de points et leur barème'), true),
      ]),
      (tr('Candidatures emploi'), [
        ('coord.cand.view', tr('Consulter les candidatures et les CV'), false),
        ('coord.cand.note', tr('Remplir la grille de contrôle et les notes'), false),
        ('coord.cand.validate', tr('Valider et transmettre à l’entreprise'), false),
        ('coord.cand.complement', tr('Demander un complément au candidat'), false),
        ('coord.cand.refuse', tr('Refuser une candidature'), false),
      ]),
      (tr('Cohortes'), [
        ('coord.coh.view', tr('Consulter les dossiers'), false),
        ('coord.coh.eval', tr('Évaluer et noter (grille, critères éliminatoires)'), false),
        ('coord.coh.advance', tr('Faire avancer un dossier d’étape (présélection, entretien, délibération)'), false),
        ('coord.coh.decide', tr('Admettre, mettre en liste d’attente ou refuser'), true),
      ]),
      (tr('Auditoires'), [
        ('coord.aud.view', tr('Consulter les auditoires, les chefs et les demandes en retard'), false),
        ('coord.aud.chefs', tr('Valider ou refuser un chef de promotion, remplacer un chef'), false),
        ('coord.aud.close', tr('Clôturer l’année académique (vide les valves d’auditoire)'), true),
      ]),
      (tr('Inscriptions étudiantes'), [
        ('coord.insc.view', tr('Consulter les inscriptions en attente'), false),
        ('coord.insc.validate', tr('Valider ou refuser une inscription (attribue le matricule)'), false),
      ]),
      (tr('Demandes d’activation'), [
        ('coord.act.view', tr('Consulter les demandes d’activation des étudiants'), false),
        ('coord.act.resolve', tr('Traiter une demande (département ou e-Valve créé)'), false),
      ]),
      (tr('Activités et paiements'), [
        ('coord.pay.view', tr('Consulter les activités payantes et les paiements'), false),
        ('coord.pay.manage', tr('Créer une activité, confirmer un virement, annuler une participation'), true),
        ('coord.pay.scan', tr('Scanner les entrées'), false),
      ]),
      (tr('Élections'), [
        ('coord.elec.view', tr('Consulter les élections, la participation et l’urne'), false),
        ('coord.elec.manage', tr('Organiser une élection : postes, candidatures, codes d’enrôlement, clôture'), true),
      ]),
      (tr('Sondages'), [
        ('coord.sond.view', tr('Consulter les sondages et leurs résultats'), false),
        ('coord.sond.manage', tr('Créer, publier et clore un sondage'), false),
      ]),
      (tr('Signalements'), [
        ('coord.mod.view', tr('Consulter les signalements'), false),
        ('coord.mod.act', tr('Traiter un signalement (retirer un contenu, classer)'), true),
      ]),
      (tr('Points des étudiants'), [
        ('coord.points.view', tr('Consulter les points, les missions, les événements et les échanges'), false),
        ('coord.points.manage', tr('Gérer les points : missions, événements, informations, ajustements, échanges en argent'), true),
        ('coord.points.scan', tr('Contrôler les entrées des événements à points'), false),
      ]),
      (tr('Rendez-vous'), [
        ('coord.agenda.view', tr('Consulter les rendez-vous'), false),
        ('coord.agenda.manage', tr('Accorder, déplacer ou annuler un rendez-vous'), false),
      ]),
      (tr('Actualités'), [
        ('coord.news.write', tr('Rédiger et modifier (brouillons)'), false),
        ('coord.news.publish', tr('Publier une actualité'), false),
        ('coord.news.feature', tr('Mettre une actualité à la une'), false),
        ('coord.news.delete', tr('Supprimer une actualité'), true),
      ]),
      (tr('e-Valve'), [
        ('coord.valve.publish', tr('Publier sur la valve publique'), false),
        ('coord.valve.manage', tr('Épingler ou retirer un avis'), false),
      ]),
      (tr('Offres d’emploi et de stage'), [
        ('ent.offres.view', tr('Consulter les offres'), false),
        ('ent.offres.edit', tr('Créer et modifier une offre (brouillon)'), false),
        ('ent.offres.publish', tr('Publier, suspendre ou clôturer une offre'), false),
        ('ent.offres.delete', tr('Supprimer une offre'), true),
      ]),
      (tr('Candidatures'), [
        ('ent.cand.view', tr('Consulter les candidatures transmises et les CV'), false),
        ('ent.cand.triage', tr('Mettre en examen ou ne pas retenir (avec motif)'), false),
        ('ent.cand.interview', tr('Convoquer à un entretien'), false),
        ('ent.cand.hire', tr('Retenir un candidat'), false),
        ('ent.cand.note', tr('Ajouter des notes internes'), false),
      ]),
      (tr('Agenda'), [
        ('ent.agenda.view', tr('Consulter les rendez-vous'), false),
        ('ent.agenda.manage', tr('Annuler un rendez-vous'), false),
      ]),
      (tr('Stage académique'), [
        ('ent.aca.dispo', tr('Gérer la disponibilité d’accueil (places, filières)'), false),
        ('ent.aca.decide', tr('Valider ou décliner une admission en stage académique'), false),
      ]),
      (tr('Stagiaires et cotations'), [
        ('ent.stag.view', tr('Consulter les stagiaires en cours'), false),
        ('ent.stag.cotation', tr('Saisir la cotation de fin de stage'), false),
        ('ent.stag.send', tr('Transmettre les cotations à l’établissement'), false),
        ('ent.stag.rectif', tr('Demander une rectification de cotation'), false),
      ]),
      (tr('Établissements'), [('ent.etab.threads', tr('Échanger avec les départements de stages'), false)]),
      (tr('Étudiants'), [('uni.etu.view', tr('Consulter les étudiants de l’établissement'), false)]),
      (tr('Demandes d’autorisation de stage'), [
        ('uni.dem.view', tr('Consulter les demandes'), false),
        ('uni.dem.approve', tr('Approuver une demande (code et lettre)'), false),
        ('uni.dem.reject', tr('Refuser une demande (avec motif)'), false),
      ]),
      (tr('Codes de stage'), [
        ('uni.codes.generate', tr('Générer un code de stage'), false),
        ('uni.codes.revoke', tr('Révoquer un code'), true),
        ('uni.codes.letters', tr('Télécharger ou imprimer les lettres'), false),
      ]),
      (tr('Cotations'), [
        ('uni.cot.view', tr('Consulter les cotations et les lots reçus'), false),
        ('uni.cot.validate', tr('Valider les cotations'), false),
        ('uni.cot.rectif', tr('Accepter ou refuser une demande de rectification'), false),
      ]),
      (tr('Suivi des stages'), [
        ('uni.suivi.view', tr('Consulter les stages en cours'), false),
        ('uni.suivi.threads', tr('Échanger avec les maîtres de stage'), false),
      ]),
      (tr('e-Valve étudiante'), [
        ('uni.valve.publish', tr('Publier sur la valve étudiante'), false),
        ('uni.valve.manage', tr('Épingler ou retirer un avis'), false),
      ]),
      (tr('Rendez-vous et direction'), [
        ('uni.rdv.manage', tr('Accorder les rendez-vous des étudiants, régler les horaires et présenter la direction'), false),
      ]),
      (tr('Mon université'), [
        ('uni.fiche.manage', tr('Tenir la fiche de l’université (logo, adresse, couleurs)'), false),
        ('uni.cp.view', tr('Consulter les chefs de promotion de l’université'), false),
        ('uni.cp.validate', tr('Valider ou refuser un chef de promotion'), false),
      ]),
      (tr('Équipe'), [('team.manage', tr('Inviter et gérer les membres de l’équipe'), true)]),
    ];

/// Tâches d'un étudiant (backend/accounts/team.py, USER_TASKS) : l'administration peut les suspendre, un paiement peut les rétablir.
Map<String, String> tachesEtudiant() => {
      'etu.offres.view': tr('Consulter les offres d’emploi'),
      'etu.offres.apply': tr('Candidater à une offre'),
      'etu.cohorte.apply': tr('Candidater à la Cohorte'),
      'etu.cv.edit': tr('Rédiger son CV'),
      'etu.cv.share': tr('Publier et partager son CV'),
      'etu.stage.request': tr('Demander un stage académique'),
      'etu.agenda': tr('Prendre et gérer ses rendez-vous'),
      'etu.aud.join': tr('Rejoindre une e-Valve d’auditoire'),
      'etu.aud.chef': tr('Se porter candidat chef de promotion'),
      'etu.msg.send': tr('Envoyer des messages'),
    };

/// Tâches réglables d'un rôle, par domaine : identifiant et nom.
List<(String, List<(String, String)>)> tachesDuRole(String role) {
  if (role == 'etudiant') return [(tr('Étudiant'), [for (final t in tachesEtudiant().entries) (t.key, t.value)])];
  final debut = const {'superadmin': 'admin.', 'coordination': 'coord.', 'entreprise': 'ent.', 'universite': 'uni.'}[role];
  if (debut == null) return const [];
  // L'administrateur a aussi les tâches de la Coordination, sauf la publication et l'agenda (backend/accounts/team.py).
  bool dedans(String id) => id == 'team.manage' || id.startsWith(debut) || role == 'superadmin' && id.startsWith('coord.') && !const ['coord.valve.', 'coord.news.', 'coord.agenda.'].any(id.startsWith);
  return [
    for (final (nom, l) in domaines())
      if ([for (final (id, t, _) in l) if (dedans(id)) (id, t)] case final taches when taches.isNotEmpty) (nom, taches),
  ];
}

String nomTache(String id) {
  for (final (_, l) in domaines()) {
    for (final (t, nom, _) in l) {
      if (t == id) return nom;
    }
  }
  return id;
}

/// Fonction prête à l'emploi. [nom] reste en français : il est enregistré tel quel.
typedef Fonction = ({String id, String nom, List<String> taches});

List<Fonction> fonctions(String role, List<String> catalogue) {
  List<String> dans(List<String> bases) => [for (final t in catalogue) if (bases.any((b) => t.startsWith(b))) t];
  final lecture = [for (final t in catalogue) if (t.endsWith('.view')) t];
  return switch (role) {
    'entreprise' => [
          (id: 'rh', nom: 'Responsable RH', taches: catalogue),
          (id: 'recrutement', nom: 'Chargé de recrutement', taches: [...dans(const ['ent.cand.', 'ent.agenda.']), 'ent.offres.view', 'ent.offres.edit', 'ent.offres.publish']),
          (id: 'assistant', nom: 'Assistant recrutement', taches: const ['ent.offres.view', 'ent.cand.view', 'ent.cand.note', 'ent.agenda.view']),
          (id: 'maitre', nom: 'Maître de stage', taches: const ['ent.stag.view', 'ent.stag.cotation', 'ent.etab.threads']),
          (id: 'stages', nom: 'Responsable des stages', taches: [...dans(const ['ent.aca.', 'ent.stag.']), 'ent.etab.threads']),
          (id: 'observateur', nom: 'Observateur', taches: lecture),
        ],
    'universite' => [
          (id: 'chef', nom: 'Chef du département des stages', taches: catalogue),
          (id: 'autorisations', nom: 'Gestionnaire des autorisations', taches: const ['uni.etu.view', 'uni.dem.view', 'uni.dem.approve', 'uni.dem.reject', 'uni.codes.generate', 'uni.codes.letters']),
          (id: 'cotations', nom: 'Responsable des cotations', taches: const ['uni.cot.view', 'uni.cot.validate', 'uni.cot.rectif', 'uni.suivi.view']),
          (id: 'suivi', nom: 'Agent de suivi des stages', taches: const ['uni.etu.view', 'uni.suivi.view', 'uni.suivi.threads']),
          (id: 'secretariat', nom: 'Secrétariat / valve', taches: const ['uni.etu.view', 'uni.valve.publish', 'uni.valve.manage', 'uni.codes.letters']),
          (id: 'observateur', nom: 'Observateur', taches: lecture),
        ],
    'superadmin' => [
          (id: 'adjoint', nom: 'Administrateur adjoint', taches: [for (final t in catalogue) if (t != 'admin.users.delete') t]),
          (id: 'comptes', nom: 'Gestionnaire des comptes', taches: const ['admin.users.view', 'admin.users.status', 'admin.users.edit', 'admin.users.password']),
          (id: 'securite', nom: 'Responsable sécurité', taches: [...dans(const ['admin.sec.']), 'admin.journal.view', 'admin.users.view']),
          (id: 'referentiels', nom: 'Gestionnaire des référentiels', taches: dans(const ['admin.ref.'])),
          (id: 'auditeur', nom: 'Auditeur', taches: const ['admin.journal.view', 'admin.sec.view', 'admin.users.view']),
        ],
    _ => [
          (id: 'principal', nom: 'Coordinateur principal', taches: catalogue),
          (id: 'candidatures', nom: 'Chargé des candidatures', taches: dans(const ['coord.cand.', 'coord.agenda.'])),
          (id: 'evaluateur', nom: 'Évaluateur Cohorte', taches: const ['coord.coh.view', 'coord.coh.eval']),
          (id: 'jury', nom: 'Jury / responsable Cohorte', taches: dans(const ['coord.coh.', 'coord.agenda.'])),
          (id: 'auditoires', nom: 'Chargé des auditoires', taches: const ['coord.aud.view', 'coord.aud.chefs']),
          (id: 'inscriptions', nom: 'Chargé des inscriptions', taches: const ['coord.insc.view', 'coord.insc.validate', 'coord.act.view']),
          (id: 'communication', nom: 'Chargé de communication', taches: dans(const ['coord.news.', 'coord.valve.'])),
        ],
  };
}

class Equipe {
  Equipe(this.j);
  final Json j;
  List<Membre> get membres => [for (final x in liste(j['members'])) Membre(x)];
  List<Invitation> get invitations => [for (final x in liste(j['invites'])) Invitation(x)];
  List<String> get catalogue => _textes(j['catalog']);

  /// Mes propres tâches : je ne peux pas en donner d'autres.
  Set<String> get miennes => _textes(j['mine']).toSet();
}

List<String> _textes(Object? l) => [for (final x in l as List? ?? const []) '$x'];

class Membre {
  Membre(this.j);
  final Json j;
  int get id => nombre(j['id']);
  String get nom => '${texte(j['first_name'])} ${texte(j['last_name'])}'.trim();
  String get email => texte(j['email']);
  String get fonction => texte(j['fonction']);
  List<String> get taches => _textes(j['tasks']);
  bool get actif => texte(j['statut']) == 'actif';
  bool get moi => j['self'] == true;
  bool get modifiable => j['manageable'] == true;
  DateTime? get vuLe => lireDate(j['last_login']);
}

class Invitation {
  Invitation(this.j);
  final Json j;
  int get id => nombre(j['id']);
  String get prenom => texte(j['first_name']);
  String get nom => '$prenom ${texte(j['last_name'])}'.trim();
  String get email => texte(j['email']);
  String get fonction => texte(j['fonction']);
  List<String> get taches => _textes(j['tasks']);
  bool get expiree => j['expired'] == true;
  DateTime? get finLe => lireDate(j['expires_at']);
  String get invitePar => texte(j['invited_by']);
  DateTime? get creeeLe => lireDate(j['created_at']);
  String get lien => '$siteUrl/i/${texte(j['token'])}';
}
