import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api.dart';
import '../../../core/format.dart';
import '../../../core/langue.dart';
import '../../../core/lecture.dart';
import '../../../core/reference.dart';
import '../../../design/composants.dart';
import '../points.dart';
import 'formulaire.dart';
import 'gestion.dart';

const cheminMissionsG = '${racineGestion}missions/', cheminEvenementsG = '${racineGestion}evenements/', cheminOpportunitesG = '${racineGestion}opportunites/';

String _statutMission(String s) => switch (s) { 'BROUILLON' => tr('Brouillon'), 'OUVERTE' => tr('Ouverte aux inscriptions'), 'FERMEE' => tr('Inscriptions fermées'), 'TERMINEE' => tr('Terminée'), 'ANNULEE' => tr('Annulée'), _ => s };
String _statutOpportunite(String s) => switch (s) { 'BROUILLON' => tr('Brouillon'), 'OUVERTE' => tr('Ouverte aux candidatures'), 'FERMEE' => tr('Candidatures fermées'), 'CLOTUREE' => tr('Clôturée'), 'ANNULEE' => tr('Annulée'), _ => s };
Ton _ton(String s) => switch (s) { 'OUVERTE' => Ton.ok, 'FERMEE' => Ton.attente, 'ANNULEE' => Ton.erreur, _ => Ton.info };
Map<String, String> _types() => {'EMPLOI': tr('Emploi'), 'RECRUTEMENT': tr('Recrutement'), 'STAGE': tr('Stage'), 'AUTRE': tr('Autre')};
const _modifiables = {'BROUILLON', 'OUVERTE', 'FERMEE'};

/// Titre d'une fiche, son état et à qui elle s'adresse.
List<Widget> teteFiche(BuildContext context, Json x, String etat, Ton ton, String detail) => [
      Align(alignment: AlignmentDirectional.centerStart, child: Etiquette(etat, ton: ton)),
      TitrePartie(isole(texte(x['titre'])), petit: true),
      petitTexte(context, joint([pourQui(x), detail])),
    ];

/// Missions : créer, proposer au conseil, choisir les participants, noter leur travail.
class MissionsGestion extends ConsumerWidget {
  const MissionsGestion({super.key});

  Future<void> _statut(BuildContext context, WidgetRef ref, Json m, String s) async {
    if (s == 'ANNULEE' && !await confirmer(context, titre: tr('Annuler la mission ?'), texte: isole(texte(m['titre'])), oui: tr('Annuler la mission'), danger: true)) return;
    if (!context.mounted) return;
    if (s == 'TERMINEE' && !await confirmer(context, titre: tr('Terminer la mission ?'), texte: tr('Les notes déjà données restent ; vous pourrez encore corriger une note.'), oui: tr('Terminer'))) return;
    if (context.mounted) await agir(context, ref, (api) => api.patch('$cheminMissionsG${m['id']}/', {'statut': s}));
  }

  Widget _formulaire(List<Json> l, [Json? m]) => FormulaireGestion(
          titre: m == null ? tr('Nouvelle mission') : tr('Modifier la mission'),
          initial: m ?? const {'points_base': 20},
          oui: m == null ? tr('Créer le brouillon') : tr('Enregistrer'),
          dit: m == null ? tr('Mission créée : proposez-la au conseil.') : tr('Modifications enregistrées.'),
          envoi: (api, c) => m == null ? api.post(cheminMissionsG, c) : api.patch('$cheminMissionsG${m['id']}/', c),
          fait: m == null ? dansLaListe(cheminMissionsG, l) : null,
          cases: [
            Case('titre', tr('Titre'), max: 150),
            caseUniversite(),
            Case('points_base', tr('Points de base'), sorte: Sorte.nombre),
            Case('places', tr('Nombre de places'), sorte: Sorte.nombre, facultatif: true, aide: tr('Vide : nombre de places non limité.')),
            Case('lieu', tr('Lieu'), facultatif: true, max: 200),
            Case('date_debut', tr('Début'), sorte: Sorte.date, facultatif: true),
            Case('date_fin', tr('Fin'), sorte: Sorte.date, facultatif: true),
            Case('description', tr('Description'), sorte: Sorte.zone, facultatif: true, max: 4000, indice: tr('Ce qu’il faut faire, horaires, tenue…')),
          ]);

  @override
  Widget build(BuildContext context, WidgetRef ref) => PageGestion(
      titre: tr('Missions'),
      chemin: cheminMissionsG,
      pied: (g, d) => [if (g.gerer) Bouton(tr('Nouvelle mission'), icone: 'plus', action: () => ouvrirPage(context, _formulaire(liste(d))))],
      enfants: (g, d) {
        final l = liste(d);
        return [
          corpsTexte(context, tr('Points gagnés = points de base × note du travail : absent 0, partiel ½, conforme 1, excellent 1,25. Dès que STEP-Up et la coordination sont d’accord, la mission est en ligne.')),
          if (l.isEmpty) EtatVide(icone: 'check', titre: tr('Aucune mission'), texte: tr('Créez la première, puis proposez-la au conseil.')),
          for (final m in l)
            Bloc(key: ValueKey('m${m['id']}'), enfants: [
              ...teteFiche(context, m, _statutMission(texte(m['statut'])), _ton(texte(m['statut'])), joint([texte(m['lieu']), jour(lireDate(m['date_debut']))])),
              Recu([
                (tr('Points de base'), '${nombre(m['points_base'])}'),
                (tr('Inscrits'), '${nombre(m['inscrits'])}'),
                (tr('Retenus'), places(m, nombre(m['retenus']))),
                (tr('Notés'), '${nombre(m['notes'])}'),
                (tr('Points versés'), '${nombre(m['points_verses'])}'),
              ]),
              EtatConseil('mission', m),
              if (g.gerer && m['peut_gerer'] == true) ...[
                if (m['statut'] != 'BROUILLON') Bouton(tr('Participants et notes'), petit: true, icone: 'users', action: () => ouvrirPage(context, _Participants(m))),
                if (m['statut'] == 'OUVERTE') Bouton(tr('Fermer les inscriptions'), petit: true, genre: Genre.secondaire, action: () => _statut(context, ref, m, 'FERMEE')),
                if (m['statut'] == 'FERMEE') ...[
                  Bouton(tr('Terminer la mission'), petit: true, genre: Genre.secondaire, action: () => _statut(context, ref, m, 'TERMINEE')),
                  Bouton(tr('Rouvrir les inscriptions'), petit: true, genre: Genre.secondaire, action: () => _statut(context, ref, m, 'OUVERTE')),
                ],
                if (_modifiables.contains(m['statut'])) ...[
                  Bouton(tr('Modifier'), petit: true, genre: Genre.secondaire, action: () => ouvrirPage(context, _formulaire(l, m))),
                  Bouton(tr('Annuler la mission'), petit: true, genre: Genre.discret, action: () => _statut(context, ref, m, 'ANNULEE')),
                ],
              ],
            ]),
        ];
      });
}

class _Participants extends ConsumerStatefulWidget {
  const _Participants(this.m);
  final Json m;
  @override
  ConsumerState<_Participants> createState() => _ParticipantsState();
}

class _ParticipantsState extends ConsumerState<_Participants> {
  final _choix = <int>{}, _notes = <int, String>{};
  String get _chemin => '$cheminMissionsG${widget.m['id']}/';

  Future<void> _decider(String statut) async {
    if (await agir(context, ref, (api) => api.post('${_chemin}decision/', {'statut': statut, 'membres': [..._choix]}), dit: tr('Décision enregistrée. Les personnes concernées sont prévenues.')) && mounted) setState(_choix.clear);
  }

  Future<void> _noter() async {
    final passe = await agir(context, ref, (api) => api.post('${_chemin}notes/', {'notes': [for (final n in _notes.entries) {'membre': n.key, 'note': n.value}]}), resultat: (r) {
      final n = liste(objet(r)['refus']).length;
      return n == 0 ? tr('Notes enregistrées : les points sont écrits.') : tr('Notes enregistrées, sauf {n} : {x}', {'n': n, 'x': texte(liste(objet(r)['refus']).first['motif'])});
    });
    if (passe && mounted) setState(_notes.clear);
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.m, fermee = const {'TERMINEE', 'ANNULEE'}.contains(m['statut']);
    final notes = {'ABSENT': tr('Absent · 0'), 'PARTIEL': tr('Partiel · ½'), 'CONFORME': tr('Conforme · 1'), 'EXCELLENT': tr('Excellent · 1,25')};
    return PageGestion(
        titre: tr('Participants'),
        chemin: '${_chemin}participants/',
        pied: (g, d) => [
              if (_choix.isNotEmpty) ...[
                Bouton(tr('Retenir la sélection ({n})', {'n': _choix.length}), icone: 'check', action: () => _decider('RETENU')),
                Bouton(tr('Ne pas retenir'), genre: Genre.secondaire, action: () => _decider('NON_RETENU')),
              ] else if (_notes.isNotEmpty)
                Bouton(tr('Enregistrer les notes ({n})', {'n': _notes.length}), icone: 'check', action: _noter),
            ],
        enfants: (g, d) {
          final l = liste(d);
          return [
            TitreEcran(isole(texte(m['titre'])), texte: joint([pts(nombre(m['points_base'])), _statutMission(texte(m['statut'])), if (nombre(m['places']) > 0) tr('{n} place(s)', {'n': m['places']})])),
            if (l.isEmpty) EtatVide(icone: 'users', titre: tr('Personne ne s’est encore inscrit'), texte: tr('Vous serez prévenu(e) à chaque inscription.')),
            for (final p in l) _personne(context, p, nombre(p['membre_id']), fermee: fermee, notes: notes, annulee: m['statut'] == 'ANNULEE'),
          ];
        });
  }

  Widget _personne(BuildContext context, Json p, int id, {required bool fermee, required Map<String, String> notes, required bool annulee}) {
    final retenu = p['statut'] == 'RETENU', note = texte(p['note']), choisie = _notes[id] ?? note;
    return Bloc(key: ValueKey('p$id'), ecart: 8, enfants: [
      if (note.isEmpty && !fermee)
        Coche(isole(texte(p['nom'])), valeur: _choix.contains(id), change: (v) => setState(() => v ? _choix.add(id) : _choix.remove(id)))
      else
        TitrePartie(isole(texte(p['nom'])), petit: true),
      petitTexte(context, joint([sens(texte(p['matricule'])), sens(telephone(texte(p['telephone']))), tr('solde {n}', {'n': nombre(p['solde'])})])),
      Align(alignment: AlignmentDirectional.centerStart, child: Etiquette(switch (p['statut']) { 'RETENU' => tr('Retenu(e)'), 'NON_RETENU' => tr('Non retenu(e)'), _ => tr('Inscrit(e)') }, ton: retenu ? Ton.ok : Ton.info)),
      if (retenu && !annulee)
        ChampListe(note.isEmpty ? tr('Note du travail') : tr('Note du travail : {n} point(s)', {'n': nombre(p['points'])}),
            valeur: notes[choisie] ?? '', indice: tr('Noter…'), choix: [for (final n in notes.entries) Choix(n.key, n.value)], change: (x) => setState(() => x.valeur == note ? _notes.remove(id) : _notes[id] = x.valeur)),
    ]);
  }
}

/// Événements : présence qui rapporte des points, ou entrée payante moins chère avec des points.
class EvenementsGestion extends ConsumerWidget {
  const EvenementsGestion({super.key, required this.payants});
  final bool payants;

  Widget _formulaire(WidgetRef ref, List<Json> l) => Consumer(builder: (context, ref, _) {
        final activites = payants ? const <Json>[] : liste(ref.watch(gestionProvider('${racineGestion}activites/')).value);
        return FormulaireGestion(
            titre: payants ? tr('Nouvel événement payant') : tr('Nouvel événement'),
            initial: {'points': payants ? 25 : 3, 'categorie': payants ? 'SPECTACLE' : 'REUNION', 'reste_argent': payants ? 0 : null},
            oui: tr('Créer'),
            dit: tr('Événement créé : proposez-le au conseil.'),
            envoi: (api, c) => api.post(cheminEvenementsG, {...c, 'type': payants ? 'PAYANT' : 'PRESENCE', if (!payants) 'activite': int.tryParse('${c['activite']}')}),
            fait: dansLaListe(cheminEvenementsG, l),
            cases: [
              Case('titre', tr('Titre'), max: 150),
              caseUniversite(),
              if (payants) ...[
                Case('prix_argent', tr('Plein tarif, sans points (FC)'), sorte: Sorte.nombre, facultatif: true, aide: tr('Vide : entrée seulement avec des points.')),
                Case('points', tr('Tarif avec points : points donnés'), sorte: Sorte.nombre),
                Case('reste_argent', tr('Tarif avec points : reste à payer (FC)'), sorte: Sorte.nombre),
              ] else
                Case('points', tr('Points de présence'), sorte: Sorte.nombre),
              Case('categorie', tr('Type'), sorte: Sorte.liste, choix: {for (final c in categories) c: nomCategorie(c)}),
              Case('date_evt', tr('Date'), sorte: Sorte.date, facultatif: true),
              Case('heure', tr('Heure'), sorte: Sorte.heure, facultatif: true),
              Case('lieu', tr('Lieu'), facultatif: true, max: 200),
              if (payants) ...[
                Case('places', tr('Nombre de places'), sorte: Sorte.nombre, facultatif: true, aide: tr('Vide : nombre de places non limité.')),
                Case('description', tr('Description'), sorte: Sorte.zone, facultatif: true, max: 2000, indice: tr('Programme, intervenants, horaires…')),
              ] else if (activites.isNotEmpty) ...[
                Case('activite', tr('Activité STEP-Up liée'), sorte: Sorte.liste, facultatif: true, choix: {'': tr('Aucune : présences au contrôle d’entrée'), for (final a in activites) '${a['id']}': joint([isole(texte(a['titre'])), jour(lireDate(a['date']))])}),
                Case.note(tr('Les billets scannés dans « Scanner les entrées » donnent alors les points tout seuls.')),
              ],
            ]);
      });

  @override
  Widget build(BuildContext context, WidgetRef ref) => PageGestion(
      titre: payants ? tr('Événements payants') : tr('Événements'),
      chemin: cheminEvenementsG,
      pied: (g, d) => [if (g.gerer) Bouton(payants ? tr('Nouvel événement payant') : tr('Nouvel événement'), icone: 'plus', action: () => ouvrirPage(context, _formulaire(ref, liste(d))))],
      enfants: (g, d) {
        final l = [for (final e in liste(d)) if ((e['type'] == 'PAYANT') == payants) e];
        return [
          corpsTexte(context, payants ? tr('Formation, spectacle, sortie… Sans points, l’étudiant paie le plein tarif ; avec des points, il paie moins d’argent. Le tarif se choisit au contrôle d’entrée.') : tr('Réunions, débats, sorties, cérémonies… Au contrôle d’entrée, la présence est confirmée une seule fois et les points sont ajoutés.')),
          if (l.isEmpty) EtatVide(icone: 'ticket', titre: tr('Aucun événement'), texte: tr('Créez le premier, puis proposez-le au conseil.')),
          for (final e in l)
            Bloc(key: ValueKey('e${e['id']}'), enfants: [
              ...teteFiche(context, e, e['ouvert'] == true ? tr('Ouvert au contrôle') : e['conseil'] == 'APPROUVE' ? tr('Fermé') : tr('Pas encore en ligne'), e['ouvert'] == true ? Ton.ok : Ton.info,
                  joint([nomCategorie(texte(e['categorie'])), texte(e['lieu']), jour(lireDate(e['date_evt'])), if (texte(e['heure']).length >= 5) sens(texte(e['heure']).substring(0, 5))])),
              if (texte(e['activite_titre']).isNotEmpty) petitTexte(context, tr('Lié à « {x} »', {'x': isole(texte(e['activite_titre']))})),
              Recu([
                if (payants) ...[
                  if (e['prix_argent'] != null) (tr('Plein tarif'), francs(e['prix_argent'])),
                  (tr('Avec des points'), [pts(nombre(e['points'])), if (nombre(e['reste_argent']) > 0) francs(e['reste_argent'])].join(' + ')),
                  (tr('Entrées'), places(e, nombre(e['presents']))),
                  if (nombre(e['presents']) > 0) (tr('Reçu'), '${pts(nombre(e['points_total']).abs())} + ${francs(e['argent_recu'])}'),
                ] else ...[
                  (tr('Points par présent'), signe(nombre(e['points']))),
                  (tr('Présents'), '${nombre(e['presents'])}'),
                ],
              ]),
              EtatConseil('evenement', e),
              if (g.gerer && e['conseil'] == 'APPROUVE' && e['peut_gerer'] == true)
                Bouton(e['ouvert'] == true ? tr('Fermer l’entrée') : tr('Rouvrir l’entrée'), petit: true, genre: Genre.secondaire, action: () => agir(context, ref, (api) => api.patch('$cheminEvenementsG${e['id']}/', {'ouvert': e['ouvert'] != true}))),
            ]),
        ];
      });
}

/// Emplois, recrutements et stages réservés aux membres qui ont assez de points.
class OpportunitesGestion extends ConsumerWidget {
  const OpportunitesGestion({super.key});

  Future<void> _statut(BuildContext context, WidgetRef ref, Json o, String s) async {
    if (s == 'ANNULEE' && !await confirmer(context, titre: tr('Annuler l’opportunité ?'), texte: tr('Les points en réserve seront rendus aux candidats.'), oui: tr('Annuler l’opportunité'), danger: true)) return;
    if (!context.mounted) return;
    if (s == 'CLOTUREE' && !await confirmer(context, titre: tr('Clôturer ?'), texte: tr('Les candidatures encore en cours seront « non retenues » et leurs points rendus.'), oui: tr('Clôturer'))) return;
    if (context.mounted) await agir(context, ref, (api) => api.patch('$cheminOpportunitesG${o['id']}/', {'statut': s}));
  }

  Widget _formulaire(List<Json> l, [Json? o]) => FormulaireGestion(
          titre: o == null ? tr('Nouvelle opportunité') : tr('Modifier l’opportunité'),
          initial: o ?? const {'type': 'EMPLOI', 'seuil': 0, 'mise': 0},
          oui: o == null ? tr('Créer le brouillon') : tr('Enregistrer'),
          dit: o == null ? tr('Opportunité créée : proposez-la au conseil.') : tr('Modifications enregistrées.'),
          envoi: (api, c) => o == null ? api.post(cheminOpportunitesG, c) : api.patch('$cheminOpportunitesG${o['id']}/', c),
          fait: o == null ? dansLaListe(cheminOpportunitesG, l) : null,
          cases: [
            Case('titre', tr('Titre'), max: 150),
            caseUniversite(),
            Case('partenaire', tr('Partenaire'), facultatif: true, max: 150, indice: tr('Entreprise, école…')),
            Case('type', tr('Type'), sorte: Sorte.segments, choix: _types()),
            Case('lieu', tr('Lieu'), facultatif: true, max: 200),
            Case('seuil', tr('Minimum de points pour postuler'), sorte: Sorte.nombre),
            Case('mise', tr('Points mis en réserve en postulant'), sorte: Sorte.nombre),
            Case('places', tr('Nombre de places'), sorte: Sorte.nombre, facultatif: true, aide: tr('Vide : nombre de places non limité.')),
            Case('date_limite', tr('Date limite'), sorte: Sorte.date, facultatif: true),
            Case('description', tr('Description'), sorte: Sorte.zone, facultatif: true, max: 4000, indice: tr('Profil, conditions, documents…')),
          ]);

  @override
  Widget build(BuildContext context, WidgetRef ref) => PageGestion(
      titre: tr('Opportunités'),
      chemin: cheminOpportunitesG,
      pied: (g, d) => [if (g.gerer) Bouton(tr('Nouvelle opportunité'), icone: 'plus', action: () => ouvrirPage(context, _formulaire(liste(d))))],
      enfants: (g, d) {
        final l = liste(d);
        return [
          corpsTexte(context, tr('Pour postuler, il faut le minimum de points. Le candidat met des points en réserve : retenu, ils sont utilisés ; non retenu, ils sont rendus.')),
          if (l.isEmpty) EtatVide(icone: 'bag', titre: tr('Aucune opportunité'), texte: tr('Créez la première, puis proposez-la au conseil.')),
          for (final o in l)
            Bloc(key: ValueKey('o${o['id']}'), enfants: [
              ...teteFiche(context, o, _statutOpportunite(texte(o['statut'])), _ton(texte(o['statut'])), joint([_types()[o['type']], texte(o['partenaire']), if (lireDate(o['date_limite']) case final x?) tr('avant le {x}', {'x': jour(x)})])),
              Recu([
                (tr('Minimum de points'), '${nombre(o['seuil'])}'),
                (tr('Points en réserve'), '${nombre(o['mise'])}'),
                (tr('Candidats'), nombre(o['en_cours']) > 0 ? '${nombre(o['candidats'])} (${tr('{n} en cours', {'n': nombre(o['en_cours'])})})' : '${nombre(o['candidats'])}'),
                (tr('Retenus'), places(o, nombre(o['retenus']))),
              ]),
              EtatConseil('opportunite', o),
              if (g.gerer && o['peut_gerer'] == true) ...[
                if (o['statut'] != 'BROUILLON') Bouton(tr('Candidats'), petit: true, icone: 'users', action: () => ouvrirPage(context, _Candidats(o))),
                if (o['statut'] == 'OUVERTE') Bouton(tr('Fermer les candidatures'), petit: true, genre: Genre.secondaire, action: () => _statut(context, ref, o, 'FERMEE')),
                if (o['statut'] == 'FERMEE') ...[
                  Bouton(tr('Clôturer'), petit: true, genre: Genre.secondaire, action: () => _statut(context, ref, o, 'CLOTUREE')),
                  Bouton(tr('Rouvrir les candidatures'), petit: true, genre: Genre.secondaire, action: () => _statut(context, ref, o, 'OUVERTE')),
                ],
                if (_modifiables.contains(o['statut'])) ...[
                  Bouton(tr('Modifier'), petit: true, genre: Genre.secondaire, action: () => ouvrirPage(context, _formulaire(l, o))),
                  Bouton(tr('Annuler l’opportunité'), petit: true, genre: Genre.discret, action: () => _statut(context, ref, o, 'ANNULEE')),
                ],
              ],
            ]),
        ];
      });
}

class _Candidats extends ConsumerStatefulWidget {
  const _Candidats(this.o);
  final Json o;
  @override
  ConsumerState<_Candidats> createState() => _CandidatsState();
}

class _CandidatsState extends ConsumerState<_Candidats> {
  final _choix = <int>{};

  Future<void> _decider(String statut) async {
    if (statut == 'RETENU' && !await confirmer(context, titre: tr('Retenir {n} candidat(s) ?', {'n': _choix.length}), texte: tr('Leurs points en réserve ({n} chacun) seront utilisés.', {'n': nombre(widget.o['mise'])}), oui: tr('Retenir'))) return;
    if (!mounted) return;
    if (await agir(context, ref, (api) => api.post('$cheminOpportunitesG${widget.o['id']}/decision/', {'statut': statut, 'membres': [..._choix]}), dit: tr('Décision enregistrée. Les personnes concernées sont prévenues.')) && mounted) setState(_choix.clear);
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.o, ouverte = const {'OUVERTE', 'FERMEE'}.contains(o['statut']);
    return PageGestion(
        titre: tr('Candidats'),
        chemin: '$cheminOpportunitesG${o['id']}/candidats/',
        pied: (g, d) => [
              if (_choix.isNotEmpty) ...[
                Bouton(tr('Retenir ({n})', {'n': _choix.length}), icone: 'check', action: () => _decider('RETENU')),
                Bouton(tr('Ne pas retenir (points rendus)'), genre: Genre.secondaire, action: () => _decider('NON_RETENU')),
              ],
            ],
        enfants: (g, d) {
          final l = liste(d);
          return [
            TitreEcran(isole(texte(o['titre'])), texte: tr('Classement par score de performance (points gagnés récemment, fiabilité, présence aux missions), puis par total gagné.')),
            if (l.isEmpty) EtatVide(icone: 'users', titre: tr('Aucun candidat'), texte: tr('Les candidatures reçues s’afficheront ici.')),
            for (final c in l)
              Bloc(key: ValueKey('c${c['id']}'), ecart: 8, enfants: [
                if (c['statut'] == 'EN_COURS' && ouverte)
                  Coche(isole(texte(c['nom'])), valeur: _choix.contains(nombre(c['membre_id'])), change: (v) => setState(() => v ? _choix.add(nombre(c['membre_id'])) : _choix.remove(nombre(c['membre_id']))))
                else ...[
                  TitrePartie(isole(texte(c['nom'])), petit: true),
                  Align(alignment: AlignmentDirectional.centerStart, child: Etiquette(switch (c['statut']) { 'RETENU' => tr('Retenu(e)'), 'NON_RETENU' => tr('Non retenu(e)'), 'ANNULEE' => tr('Annulée'), _ => tr('En cours') }, ton: c['statut'] == 'RETENU' ? Ton.ok : Ton.info)),
                ],
                petitTexte(context, joint([sens(texte(c['matricule'])), sens(telephone(texte(c['telephone'])))])),
                petitTexte(context, joint(['${tr('Score')} : ${nombre(c['score'])}', '${tr('Total gagné')} : ${nombre(c['cumul'])}'])),
              ]),
          ];
        });
  }
}
