import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/langue.dart';
import '../../core/reference.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../cohorte/cohorte.dart' show anneeAcademique;
import '../emplois/emplois.dart' show texte;
import 'stage.dart';

String _iso(DateTime d) => d.toIso8601String().substring(0, 10);

/// Demande d'un code d'autorisation de stage académique : 2 entreprises et une période.
class EcranDemande extends ConsumerStatefulWidget {
  const EcranDemande(this.etat, {super.key});
  final EtatStage etat;
  @override
  ConsumerState<EcranDemande> createState() => _EcranDemandeState();
}

class _EcranDemandeState extends ConsumerState<EcranDemande> {
  final _message = TextEditingController(), _aujourdhui = DateUtils.dateOnly(DateTime.now());
  late DateTime _debut = DateTime(_aujourdhui.year, _aujourdhui.month, _aujourdhui.day + 30), _fin = plusMois(_debut, 2);
  late String _annee = anneeAcademique(_debut);
  Choix? _un, _deux;
  String? _erreurUn, _erreurDeux, _erreur;

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  /// Une période choisie en mois suit le début du stage.
  int? get _mois => [1, 2, 3].where((m) => plusMois(_debut, m) == _fin).firstOrNull;

  List<Choix> _choix(Choix? autre) => [
        for (final e in widget.etat.entreprises)
          if (texte(e['id']) != autre?.valeur)
            Choix(texte(e['id']), texte(e['name']),
                detail: [
                  if (texte(e['ville']).isNotEmpty) texte(e['ville']),
                  if ((e['capacity'] as num? ?? 0) > 0) tr('{n} place(s)', {'n': e['capacity']}),
                  ...(e['fields'] as List? ?? const []).take(3).map(texte),
                ].join(' · '))
      ];

  Future<void> _envoyer() async {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _erreurUn = _un == null ? tr('Choisissez une entreprise.') : null;
      _erreurDeux = _deux == null ? tr('Choisissez une entreprise.') : null;
      _erreur = !_fin.isAfter(_debut) ? tr('La fin doit être après le début.') : null;
    });
    if (_erreurUn != null || _erreurDeux != null || _erreur != null) return;
    if (!await confirmer(context, titre: tr('Soumettre votre demande ?'), texte: tr('Elle sera examinée par le Département des stages de votre établissement. Vous serez prévenu(e) de sa réponse.'), oui: tr('Soumettre'))) return;
    if (!mounted) return;
    final api = ref.read(apiProvider), boite = ProviderScope.containerOf(context, listen: false);
    try {
      await api.post('/stages/demande/', {'company_choice_1_id': _un!.valeur, 'company_choice_2_id': _deux!.valeur, 'academic_year': _annee, 'debut': _iso(_debut), 'fin': _iso(_fin), 'motivation': _message.text.trim()});
    } on ErreurApi catch (e) {
      // Réponse perdue en route, maintenant ou à l'essai précédent : la demande est peut-être déjà enregistrée.
      if (!await _dejaRecue(api)) {
        if (mounted) setState(() => _erreur = messageErreur(e));
        return;
      }
    }
    boite.invalidate(stageProvider);
    if (!mounted) return;
    dire(context, tr('Demande envoyée au Département des stages'));
    Navigator.pop(context);
  }

  Future<bool> _dejaRecue(Api api) async {
    try {
      return EtatStage(await api.get('/stages/sync/') as Json).enAttente;
    } on ErreurApi {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, x = widget.etat.contexte, r = ref.watch(referenceProvider).value, jours = (_fin.difference(_debut).inHours / 24).round();
    final an = _aujourdhui.year, max = DateTime(an + 2, 12, 31), demain = DateTime(an, _aujourdhui.month, _aujourdhui.day + 1);
    return Ecran(
      ecart: 20,
      barre: Barre(tr('Demande de code de stage'), retour: () => Navigator.pop(context)),
      pied: [if (_erreur != null) Alerte(_erreur!, ton: Ton.erreur), Bouton(tr('Soumettre ma demande'), icone: 'send', action: _envoyer)],
      enfants: [
        Recu([
          (tr('Université / institut'), texte((x['university'] as Map?)?['name'])),
          if (texte(x['filiere']).isNotEmpty) (tr('Filière'), texte(x['filiere'])),
          if (texte(x['niveau']).isNotEmpty) (tr('Niveau d’étude'), r?.nomNiveau(texte(x['niveau'])) ?? texte(x['niveau'])),
        ]),
        if (widget.etat.entreprises.length < 2) Alerte(tr('Il faut au moins 2 entreprises ouvertes aux stages académiques. Réessayez plus tard.'), ton: Ton.attente),
        ChampListe(tr('Entreprise · choix n° 1'), valeur: _un?.nom ?? '', choix: _choix(_deux), erreur: _erreurUn, recherche: tr('Rechercher une entreprise'), change: (v) => setState(() {
              _un = v;
              _erreurUn = null;
            })),
        ChampListe(tr('Entreprise · choix n° 2'), valeur: _deux?.nom ?? '', choix: _choix(_un), erreur: _erreurDeux, recherche: tr('Rechercher une entreprise'), change: (v) => setState(() {
              _deux = v;
              _erreurDeux = null;
            })),
        Text(tr('Seules les entreprises ouvertes aux stages académiques sont proposées.'), style: Textes.caption.copyWith(color: c.ink3)),
        ChampDate(tr('Début souhaité'), valeur: _iso(_debut), min: demain, max: max, change: (v) => setState(() {
              final m = _mois;
              _debut = DateTime.parse(v);
              _annee = anneeAcademique(_debut);
              if (m != null) _fin = plusMois(_debut, m);
              _erreur = null;
            })),
        ChoixSegments(libelle: tr('Durée'), colonnes: 3, options: {'1': tr('1 mois'), '2': tr('2 mois'), '3': tr('3 mois')}, valeur: '${_mois ?? ''}', change: (v) => setState(() {
              _fin = plusMois(_debut, int.parse(v));
              _erreur = null;
            })),
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 4, children: [
          ChampDate(tr('Fin souhaitée'), valeur: _iso(_fin), min: demain, max: DateTime(an + 3, 12, 31), change: (v) => setState(() {
                _fin = DateTime.parse(v);
                _erreur = null;
              })),
          Text(jours > 0 ? tr('{n} jours, soit environ {s} semaines', {'n': jours, 's': (jours / 7).round()}) : tr('La fin doit être après le début.'), style: Textes.caption.copyWith(color: jours > 0 ? c.ink3 : c.err)),
        ]),
        ChampListe(tr('Année académique'), valeur: _annee, choix: [for (final a in ['${an - 1}-$an', '$an-${an + 1}', '${an + 1}-${an + 2}']) Choix(a, a)], change: (v) => setState(() => _annee = v.valeur)),
        Champ(tr('Message au Département des stages'), controle: _message, lignes: 3, max: 3000, facultatif: true, capitales: TextCapitalization.sentences, indice: tr('Objectif du stage, contraintes de calendrier…')),
      ],
    );
  }
}
