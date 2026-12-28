import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../points/gestion/formulaire.dart';
import '../points/gestion/gestion.dart' show agir, ouvrirPage, petitTexte;
import 'jury.dart';

List<(String, String)> _dates() => [
      ('apply_open', tr('Ouverture des candidatures')),
      ('apply_close', tr('Clôture des dépôts')),
      ('selection_end', tr('Fin de sélection')),
      ('launch', tr('Lancement')),
      ('journey_end', tr('Fin du parcours')),
      ('closing', tr('Clôture')),
    ];

/// Étape suivante d'une cohorte : état, bouton, conséquence.
(String, String, String)? _suite(String etat) => switch (etat) {
      'preparation' => ('candidatures', tr('Ouvrir les candidatures'), tr('Les étudiants pourront déposer leur dossier. Les non retenus des cohortes précédentes sont invités à repostuler, formulaire prérempli.')),
      'candidatures' => ('selection', tr('Clôturer les dépôts'), tr('Plus aucun dépôt ne sera accepté. Le jury poursuit la sélection.')),
      'selection' => ('parcours', tr('Lancer le parcours'), tr('Les admis entrent dans le parcours (Training, mentorat, stages).')),
      'parcours' => ('cloturee', tr('Clôturer la cohorte'), tr('La cohorte est archivée : les dossiers restent consultables.')),
      _ => null,
    };

/// Calendrier, seuils et étapes des cohortes (frontend/src/pages/Cohorte.jsx, « Gérer les cohortes »).
class EcranCohortes extends ConsumerWidget {
  const EcranCohortes({super.key});

  Future<List<Json>> _lire(Api api) async => liste(objet(await api.get('/cohorte/sync/'))['cohorts']);

  Future<void> _creer(BuildContext context, WidgetRef ref, List<Json> avant) async {
    if (!await confirmer(context, titre: tr('Préparer la cohorte suivante ?'), texte: tr('Son calendrier reprend celui de la dernière, un an plus tard. Vous pourrez le corriger avant d’ouvrir les candidatures.'), oui: tr('Préparer la cohorte')) || !context.mounted) return;
    await agir(context, ref, (api) => api.post('/cohorte/cohortes/'), dit: tr('Cohorte créée : vérifiez son calendrier.'), fait: (api) async => (await _lire(api)).length > avant.length);
    ref.invalidate(juryProvider);
  }

  Future<void> _avancer(BuildContext context, WidgetRef ref, Json c, (String, String, String) s) async {
    if (!await confirmer(context, titre: '${s.$2} · ${nomDe(c)}', texte: s.$3, oui: s.$2) || !context.mounted) return;
    await agir(context, ref, (api) => api.patch('/cohorte/cohortes/${c['id']}/', {'state': s.$1}), dit: tr('Étape enregistrée.'), fait: (api) async => (await _lire(api)).any((x) => x['id'] == c['id'] && x['state'] == s.$1));
    ref.invalidate(juryProvider);
  }

  Future<void> _modifier(BuildContext context, Json c) async {
    final k = ProviderScope.containerOf(context, listen: false);
    await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => FormulaireGestion(
            titre: nomDe(c),
            cases: [
              for (final (cle, nom) in _dates()) Case(cle, nom, sorte: Sorte.date, facultatif: true),
              Case('seuil', tr('Seuil d’admission'), sorte: Sorte.nombre, aide: tr('Sur 100')),
              Case('seuil_etranger', tr('Seuil stage à l’étranger'), sorte: Sorte.nombre, aide: tr('Sur 100')),
              Case('places', tr('Nombre de places'), sorte: Sorte.nombre, facultatif: true, aide: tr('Vide : illimité')),
            ],
            initial: c,
            oui: tr('Enregistrer le calendrier'),
            dit: tr('Calendrier enregistré.'),
            envoi: (api, corps) => api.patch('/cohorte/cohortes/${c['id']}/', corps))));
    k.invalidate(juryProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(langueProvider);
    final c = context.c;
    return EcranCharge<Jury>(
        etat: ref.watch(juryProvider(null)),
        titre: tr('Gérer les cohortes'),
        ecart: 12,
        retour: () => Navigator.of(context).pop(),
        recharger: () => ref.refresh(juryProvider(null).future),
        pied: (j) => [
              if (!j.cohortes.any((x) => texte(x['state']) == 'preparation')) Bouton(j.cohortes.isEmpty ? tr('Préparer la première cohorte') : tr('Préparer la cohorte suivante'), icone: 'plus', action: () => _creer(context, ref, j.cohortes)),
            ],
        enfants: (j) => [
              TitreEcran(tr('Calendrier des cohortes'), texte: tr('Une cohorte dure 12 mois. Une seule accepte les dépôts à la fois ; les candidatures se ferment toutes seules à la date prévue.')),
              if (j.cohortes.isEmpty) EtatVide(icone: 'id', titre: tr('Aucune cohorte'), texte: tr('Préparez la première : son calendrier est proposé, vous pourrez le corriger.')),
              for (final x in j.cohortes.reversed)
                Bloc(key: ValueKey('c-${x['id']}'), accent: texte(x['state']) == 'candidatures', enfants: [
                  Text('${nomDe(x)} · ${sens(texte(x['year']))}', style: Textes.subtitle.copyWith(color: c.ink)),
                  Wrap(spacing: 8, runSpacing: 4, children: [
                    Etiquette(etatCohorte(x), ton: switch (texte(x['state'])) { 'candidatures' => Ton.ok, 'preparation' => Ton.attente, _ => Ton.info }),
                    Etiquette(tr('Dossiers : {n}', {'n': nombre(x['dossiers'])})),
                  ]),
                  Recu([for (final (cle, nom) in _dates()) (nom, x[cle] == null ? '—' : jour(lireDate(x[cle])))]),
                  petitTexte(context, '${tr('Seuil {a}/100 · stage à l’étranger {b}/100', {'a': nombre(x['seuil']), 'b': nombre(x['seuil_etranger'])})}\n${entier(x['places']) == null ? tr('Places : illimité') : tr('Places : {n}', {'n': entier(x['places'])!})}'),
                  Bouton(tr('Modifier le calendrier'), petit: true, icone: 'pen', genre: Genre.secondaire, action: () => _modifier(context, x)),
                  if (_suite(texte(x['state'])) case final s?) Bouton(s.$2, petit: true, genre: texte(x['state']) == 'preparation' ? Genre.principal : Genre.secondaire, action: () => _avancer(context, ref, x, s)),
                ]),
            ]);
  }
}

/// Ouvre la gestion des cohortes.
void gererCohortes(BuildContext context) => ouvrirPage(context, const EcranCohortes());
