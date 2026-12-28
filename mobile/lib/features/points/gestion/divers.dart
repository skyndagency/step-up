import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api.dart';
import '../../../core/langue.dart';
import '../../../core/lecture.dart';
import '../../../core/session.dart';
import '../../../design/composants.dart';
import '../ecran_points.dart' show ChiffrePoints;
import '../points.dart';
import 'budgets.dart' show LignePoints;
import 'elements.dart' show teteFiche;
import 'formulaire.dart';
import 'gestion.dart';

const cheminInformations = '${racineGestion}informations/', cheminAjustements = '${racineGestion}points/ajustements/', cheminMembre = '${racineGestion}points/membre/', cheminReglages = '${racineGestion}points/parametres/', cheminRegles = '${racineGestion}regles/', cheminPaliers = '${racineGestion}paliers/';

/// Informations rapportées par les membres : la note donne ou retire des points.
class InformationsGestion extends StatelessWidget {
  const InformationsGestion({super.key});
  @override
  Widget build(BuildContext context) {
    final fiabilites = {'VRAIE': tr('Vraie'), 'PARTIELLE': tr('En partie vraie'), 'NON_VERIFIABLE': tr('Non vérifiable'), 'FAUSSE': tr('Fausse')};
    return PageGestion(
        titre: tr('Informations'),
        chemin: cheminInformations,
        pied: (g, d) => [
              if (g.gerer)
                Bouton(tr('Noter une information'), icone: 'plus', action: () => ouvrirPage(
                    context,
                    FormulaireGestion(
                        titre: tr('Noter une information'),
                        initial: const {'fiabilite': 'VRAIE', 'importance': '1'},
                        oui: tr('Enregistrer la note'),
                        dit: tr('Note enregistrée.'),
                        resultat: (r) => tr('Note enregistrée : {n} point(s) pour cette information.', {'n': nombre(r['points_total'])}),
                        // Une même référence se renote sans risque : seule la différence est écrite.
                        envoi: (api, c) => api.post(cheminInformations, {...c, 'importance': int.parse('${c['importance']}')}),
                        cases: [
                          Case('matricule', tr('Matricule du membre'), indice: 'ETU-…'),
                          Case('reference', tr('Référence de l’information'), max: 60),
                          Case('fiabilite', tr('Fiabilité'), sorte: Sorte.segments, choix: fiabilites),
                          Case('importance', tr('Importance'), sorte: Sorte.segments, choix: const {'1': '× 1', '2': '× 2', '4': '× 4', '8': '× 8'}),
                          Case.note(tr('Renoter la même référence corrige la note : seule la différence est écrite.')),
                        ]))),
            ],
        enfants: (g, d) {
          final l = liste(d);
          return [
            corpsTexte(context, tr('Points = base du barème × fiabilité × importance. Une fausse information fait perdre des points.')),
            if (l.isEmpty) EtatVide(icone: 'news', titre: tr('Aucune information notée'), texte: tr('Les notes données s’afficheront ici.')),
            for (final x in l) LignePoints(nombre(x['points']), isole(texte(x['reference'])), joint([isole(texte(x['nom'])), sens(texte(x['matricule'])), '${fiabilites[x['fiabilite']] ?? ''} × ${nombre(x['importance'])}', texte(x['par_nom']), moment(x['evalue_le'])])),
          ];
        });
  }
}

/// Règles de récompense (« 5 présences = 5 points ») et paliers de félicitations.
class RecompensesGestion extends ConsumerWidget {
  const RecompensesGestion({super.key});

  Future<void> _activer(BuildContext context, WidgetRef ref, Json r) async {
    final Json a;
    try {
      a = objet(await ref.read(apiProvider).get('$cheminRegles${r['id']}/apercu/'));
    } on ErreurApi catch (e) {
      if (context.mounted) dire(context, messageErreur(e));
      return;
    }
    if (!context.mounted || !await confirmer(context, titre: tr('Activer « {x} » ?', {'x': isole(texte(r['titre']))}), texte: tr('{n} membre(s) remplissent déjà la condition : {p} point(s) leur seront versés tout de suite. Les suivants recevront la récompense automatiquement, une seule fois.', {'n': nombre(a['membres']), 'p': nombre(a['points'])}), oui: tr('Activer'))) return;
    if (context.mounted) await agir(context, ref, (api) => api.post('$cheminRegles${r['id']}/activer/'), resultat: (x) => tr('Règle active : {n} membre(s) récompensé(s) tout de suite.', {'n': nombre(objet(x)['verses'])}));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final conditions = {'PRESENCES': tr('présences'), 'ACTIVITES': tr('activités (présences et missions)'), 'CAMPAGNES': tr('campagnes'), 'MISSIONS': tr('missions accomplies'), 'PAYANTS': tr('événements payants suivis')};
    final paliers = (objet(ref.watch(gestionProvider(cheminPaliers)).value)['paliers'] as List? ?? const []).join(', ');
    return PageGestion(
        titre: tr('Récompenses'),
        chemin: cheminRegles,
        pied: (g, d) => [
              if (g.gerer)
                Bouton(tr('Nouvelle règle'), icone: 'plus', action: () => ouvrirPage(
                    context,
                    FormulaireGestion(titre: tr('Nouvelle règle'), initial: const {'condition': 'PRESENCES', 'seuil': 5, 'points': 5}, oui: tr('Créer le brouillon'), dit: tr('Règle créée : proposez-la au conseil.'), envoi: (api, c) => api.post(cheminRegles, c), fait: dansLaListe(cheminRegles, liste(d)), cases: [
                      Case('titre', tr('Titre'), max: 150),
                      caseUniversite(),
                      Case('seuil', tr('Quand le membre atteint'), sorte: Sorte.nombre),
                      Case('condition', tr('Condition'), sorte: Sorte.liste, choix: conditions),
                      Case('points', tr('Il reçoit (points)'), sorte: Sorte.nombre),
                    ]))),
            ],
        enfants: (g, d) {
          final l = liste(d);
          return [
            corpsTexte(context, tr('Exemple : « 5 présences = 5 points ». Après l’accord du conseil, la récompense est versée automatiquement à chaque membre qui l’atteint, une seule fois.')),
            if (l.isEmpty) EtatVide(icone: 'star', titre: tr('Aucune règle'), texte: tr('Créez la première, puis proposez-la au conseil.')),
            for (final r in l)
              Bloc(key: ValueKey('r${r['id']}'), enfants: [
                ...teteFiche(context, r, switch (r['statut']) { 'ACTIVE' => tr('Active'), 'ARRETEE' => tr('Arrêtée'), _ => tr('Brouillon') }, r['statut'] == 'ACTIVE' ? Ton.ok : Ton.info, ''),
                Recu([(tr('Condition'), '${nombre(r['seuil'])} ${conditions[r['condition']] ?? ''}'), (tr('Récompense'), signe(nombre(r['points']))), (tr('Bénéficiaires'), '${nombre(r['beneficiaires'])}'), (tr('Points versés'), '${nombre(r['points_verses'])}')]),
                EtatConseil('recompense', r),
                if (g.gerer && r['conseil'] == 'APPROUVE' && r['peut_gerer'] == true)
                  r['statut'] == 'ACTIVE'
                      ? Bouton(tr('Arrêter la règle'), petit: true, genre: Genre.secondaire, action: () async {
                          if (await confirmer(context, titre: tr('Arrêter « {x} » ?', {'x': isole(texte(r['titre']))}), texte: tr('Les points déjà versés restent acquis.'), oui: tr('Arrêter')) && context.mounted) await agir(context, ref, (api) => api.post('$cheminRegles${r['id']}/arreter/'));
                        })
                      : Bouton(tr('Réactiver'), petit: true, action: () => _activer(context, ref, r)),
              ]),
            TitrePartie(tr('Paliers de félicitations')),
            corpsTexte(context, tr('Nombre d’activités (présences et missions) à partir duquel le membre est prévenu.')),
            if (paliers.isNotEmpty) Recu([(tr('Paliers'), sens(paliers))]),
            if (g.gerer && g.stepup)
              Bouton(tr('Modifier les paliers'), petit: true, genre: Genre.secondaire, action: () => ouvrirPage(context, FormulaireGestion(titre: tr('Paliers de félicitations'), initial: {'paliers': paliers}, oui: tr('Enregistrer'), dit: tr('Paliers enregistrés.'), envoi: (api, c) => api.put(cheminPaliers, c), cases: [Case('paliers', tr('Paliers'), indice: '5, 10, 25, 50, 100', aide: tr('Nombres séparés par des virgules.'))]))),
          ];
        });
  }
}

/// Bonus ou sanction, avec un motif. Au-delà du seuil, l'autre côté doit valider.
class AjustementsGestion extends ConsumerWidget {
  const AjustementsGestion({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => PageGestion(
      titre: tr('Ajustements'),
      chemin: cheminAjustements,
      pied: (g, d) {
        final connus = {for (final x in liste(d)) x['id']};
        return [
          if (g.gerer)
            Bouton(tr('Ajouter ou retirer des points'), icone: 'plus', action: () => ouvrirPage(
                context,
                FormulaireGestion(
                    titre: tr('Ajouter ou retirer des points'),
                    initial: const {},
                    oui: tr('Enregistrer'),
                    dit: tr('Ajustement enregistré.'),
                    resultat: (r) => r['attente'] == true ? texte(r['message']) : tr('Ajustement enregistré.'),
                    envoi: (api, c) => api.post(cheminAjustements, c),
                    fait: (api, c) async => liste(await api.get(cheminAjustements)).any((x) => !connus.contains(x['id']) && texte(x['motif']) == texte(c['motif'])),
                    cases: [
                      Case('matricule', tr('Matricule du membre'), indice: 'ETU-…'),
                      Case('points', tr('Points'), sorte: Sorte.nombre, negatif: true, aide: tr('Avec un signe moins pour retirer : -10.')),
                      Case('motif', tr('Motif'), max: 300, aide: tr('Le membre le lira dans son historique.')),
                    ]))),
        ];
      },
      enfants: (g, d) {
        final l = liste(d);
        return [
          corpsTexte(context, tr('Bonus ou sanction, toujours avec un motif. Au-delà du seuil fixé dans les réglages, l’autre côté doit valider : la coordination pour STEP-Up, STEP-Up pour la coordination. Le solde ne passe jamais sous zéro.')),
          if (l.isEmpty) EtatVide(icone: 'sliders', titre: tr('Aucun ajustement'), texte: tr('Les ajustements s’afficheront ici.')),
          for (final j in l)
            Bloc(key: ValueKey('j${j['id']}'), ecart: 8, enfants: [
              LignePoints(nombre(j['points']), isole(texte(j['nom'])), joint([sens(texte(j['matricule'])), texte(j['motif'])])),
              petitTexte(context, joint([texte(j['demande_par_nom']), moment(j['demande_le'])])),
              if (j['statut'] == 'EN_ATTENTE') ...[
                Alerte(j['a_signer'] == true ? tr('Votre accord est attendu') : tr('En attente de l’autre côté'), ton: Ton.attente),
                if (g.gerer && j['a_signer'] == true) ...decisionAjustement(context, ref, j['id']),
              ] else
                petitTexte(context, j['statut'] == 'VALIDE' ? tr('Validé par {x}', {'x': isole(texte(j['traite_par_nom']))}) : tr('Refusé par {x}', {'x': isole(texte(j['traite_par_nom']))})),
            ]),
        ];
      });
}

List<Widget> decisionAjustement(BuildContext context, WidgetRef ref, Object? id) => [
      Bouton(tr('Donner mon accord'), petit: true, icone: 'check', action: () async {
        if (await confirmer(context, titre: tr('Donner votre accord ?'), texte: tr('Les points changent aussitôt.'), oui: tr('Donner mon accord')) && context.mounted) await agir(context, ref, (api) => api.post('$cheminAjustements$id/decision/', {'valider': true}), dit: tr('Ajustement validé.'));
      }),
      Bouton(tr('Refuser'), petit: true, genre: Genre.secondaire, action: () => agir(context, ref, (api) => api.post('$cheminAjustements$id/decision/', {'valider': false}), dit: tr('Ajustement refusé.'))),
    ];

/// Compte de points d'un membre, par son matricule.
class MembreGestion extends ConsumerStatefulWidget {
  const MembreGestion({super.key});
  @override
  ConsumerState<MembreGestion> createState() => _MembreGestionState();
}

class _MembreGestionState extends ConsumerState<MembreGestion> {
  Json? _x;
  String? _erreur;

  Future<void> _chercher(String m) async {
    setState(() { _x = null; _erreur = null; });
    try {
      final x = objet(await ref.read(apiProvider).get(cheminMembre, q: {'matricule': m}));
      if (mounted) setState(() => _x = x);
    } on ErreurApi catch (e) {
      if (mounted) setState(() => _erreur = messageErreur(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final x = _x, f = objet(x?['fiche']), s = objet(x?['detail_score']), l = liste(x?['historique']);
    return Ecran(barre: Barre(tr('Compte d’un membre'), retour: () => retourGestion(context)), ecart: 12, enfants: [
      ChercheMatricule(chercher: _chercher, oui: tr('Afficher le compte')),
      if (_erreur != null) Alerte(_erreur!, ton: Ton.erreur),
      if (x != null) ...[
        TitreEcran(isole(texte(f['nom'])), texte: sens(texte(f['matricule']))),
        Bloc(enfants: [
          Wrap(spacing: 24, runSpacing: 12, children: [ChiffrePoints('${nombre(x['solde'])}', tr('disponibles')), ChiffrePoints('${nombre(x['cumul'])}', tr('gagnés à vie')), ChiffrePoints(tr(texte(x['niveau'])), tr('niveau')), ChiffrePoints('${nombre(x['score'])}', tr('score'))]),
          petitTexte(context, tr('Fiabilité {f} % · présence {p} %', {'f': nombre(s['fiabilite']), 'p': nombre(s['assiduite'])})),
        ]),
        if (l.isEmpty) corpsTexte(context, tr('Aucun mouvement.')),
        for (final m in l) LignePoints(nombre(m['points']), nomMouvement(texte(m['type'])), joint([texte(m['motif']), moment(m['cree_le']), texte(m['par_nom'])])),
      ],
    ]);
  }
}

/// Pénalités et seuil de double validation : seul STEP-Up les modifie.
class ReglagesGestion extends StatelessWidget {
  const ReglagesGestion({super.key});
  @override
  Widget build(BuildContext context) {
    final noms = {'points_info_base': tr('Information vraie : points de base quand le barème ne les fixe pas'), 'points_info_penalite': tr('Pénalité pour une fausse information'), 'seuil_double_validation': tr('Ajustement : au-delà de ce nombre, l’autre côté valide')};
    return PageGestion(
        titre: tr('Réglages'),
        chemin: cheminReglages,
        pied: (g, d) => [if (g.gerer && g.stepup) Bouton(tr('Modifier les réglages'), icone: 'pen', action: () => ouvrirPage(context, FormulaireGestion(titre: tr('Réglages'), initial: objet(d), oui: tr('Enregistrer'), dit: tr('Réglages enregistrés.'), envoi: (api, c) => api.put(cheminReglages, c), cases: [for (final e in noms.entries) Case(e.key, e.value, sorte: Sorte.nombre)])))],
        enfants: (g, d) => [
              corpsTexte(context, tr('Les points de chaque action se règlent dans « Budgets et barème ».')),
              if (!g.stepup) Alerte(tr('Seul STEP-Up modifie ces réglages.')),
              Recu([for (final e in noms.entries) (e.value, '${nombre(objet(d)[e.key])}')]),
            ]);
  }
}
