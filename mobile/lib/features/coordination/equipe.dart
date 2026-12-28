import '../../core/api.dart';
import '../../core/config.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';

/// Équipe de la Coordination ou de l'administrateur (backend/accounts/team_views.py) : membres, invitations, tâches.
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
      (tr('Points des étudiants'), [
        ('coord.points.view', tr('Consulter les points, les missions, les événements et les échanges'), false),
        ('coord.points.manage', tr('Gérer les points : missions, événements, informations, ajustements, échanges en argent'), true),
        ('coord.points.scan', tr('Contrôler les entrées des événements à points'), false),
      ]),
      (tr('Rendez-vous'), [
        ('coord.agenda.view', tr('Consulter les rendez-vous'), false),
        ('coord.agenda.manage', tr('Annuler un rendez-vous'), false),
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
      (tr('Équipe'), [('team.manage', tr('Inviter et gérer les membres de l’équipe'), true)]),
    ];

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

List<Fonction> fonctions(bool admin, List<String> catalogue) {
  List<String> dans(List<String> bases) => [for (final t in catalogue) if (bases.any((b) => t.startsWith(b))) t];
  return admin
      ? [
          (id: 'adjoint', nom: 'Administrateur adjoint', taches: [for (final t in catalogue) if (t != 'admin.users.delete') t]),
          (id: 'comptes', nom: 'Gestionnaire des comptes', taches: const ['admin.users.view', 'admin.users.status', 'admin.users.edit', 'admin.users.password']),
          (id: 'securite', nom: 'Responsable sécurité', taches: [...dans(const ['admin.sec.']), 'admin.journal.view', 'admin.users.view']),
          (id: 'referentiels', nom: 'Gestionnaire des référentiels', taches: dans(const ['admin.ref.'])),
          (id: 'auditeur', nom: 'Auditeur', taches: const ['admin.journal.view', 'admin.sec.view', 'admin.users.view']),
        ]
      : [
          (id: 'principal', nom: 'Coordinateur principal', taches: catalogue),
          (id: 'candidatures', nom: 'Chargé des candidatures', taches: dans(const ['coord.cand.', 'coord.agenda.'])),
          (id: 'evaluateur', nom: 'Évaluateur Cohorte', taches: const ['coord.coh.view', 'coord.coh.eval']),
          (id: 'jury', nom: 'Jury / responsable Cohorte', taches: dans(const ['coord.coh.', 'coord.agenda.'])),
          (id: 'auditoires', nom: 'Chargé des auditoires', taches: const ['coord.aud.view', 'coord.aud.chefs']),
          (id: 'inscriptions', nom: 'Chargé des inscriptions', taches: const ['coord.insc.view', 'coord.insc.validate', 'coord.act.view']),
          (id: 'communication', nom: 'Chargé de communication', taches: dans(const ['coord.news.', 'coord.valve.'])),
        ];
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
  String get lien => '$siteUrl/app.html#/invitation?t=${texte(j['token'])}';
}
