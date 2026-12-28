import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/fichiers.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/reference.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/fichiers_ui.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../activites/activites.dart';
import 'activites_gestion.dart';
import 'equipe.dart';

/// Créer une activité, ou modifier [a]. Se ferme avec le code de l'activité créée.
class EcranActiviteForm extends ConsumerStatefulWidget {
  const EcranActiviteForm({super.key, this.a, required this.auditoires, this.retablissables = const []});
  final ActiviteGeree? a;
  final List<String> retablissables;
  final List<({int id, String nom, String universite})> auditoires;
  @override
  ConsumerState<EcranActiviteForm> createState() => _EcranActiviteFormState();
}

String _nombre(Object? v) {
  final n = num.tryParse('$v');
  return n == null || n == 0 ? '' : (n == n.roundToDouble() ? '${n.round()}' : '$n').replaceAll('.', ',');
}

class _EcranActiviteFormState extends ConsumerState<EcranActiviteForm> {
  late final ActiviteGeree? _a = widget.a;
  late final _titre = TextEditingController(text: _a?.titre), _description = TextEditingController(text: _a?.description), _lieu = TextEditingController(text: _a?.lieu), _prix = TextEditingController(text: _nombre(_a?.j['price'])), _places = TextEditingController(text: _nombre(_a?.places)), _heures = TextEditingController(text: _nombre(_a?.heures)), _modules = TextEditingController(text: _a?.modules.join('\n'));
  late String _nature = _a == null ? 'evenement' : texte(_a.j['kind']), _devise = _a == null ? 'CDF' : texte(_a.j['currency']);
  late DateTime? _debut = _a?.debut, _fin = _a?.fin;
  late bool _gratuite = _a?.gratuite ?? true, _actualites = _a?.diffusion['actualites'] == true, _publique = _a?.diffusion['publique'] == true;
  late final _universites = [...?_a?.universites], _auditoires = [...?_a?.auditoires], _retablies = [...?_a?.retablies];
  late int _rappel = _a?.rappel ?? 48;
  late final Json _initial = _corps();
  Fichier? _affiche;
  bool _envoi = false, _tente = false;
  String? _erreur;

  /// Création restée sans réponse : ce qui a été envoyé et les activités d'avant. Elle est recherchée avant tout nouvel envoi.
  (Set<int>, Json)? _perdue;

  @override
  void initState() {
    super.initState();
    _initial; // Lu avant toute saisie : la modification n'envoie que ce qui change.
  }

  @override
  void dispose() {
    for (final x in [_titre, _description, _lieu, _prix, _places, _heures, _modules]) {
      x.dispose();
    }
    super.dispose();
  }

  static const _academiques = {'formation', 'atelier', 'seance', 'autre_aca'};
  bool get _academique => _academiques.contains(_nature);
  bool get _carte => _nature == 'carte';
  bool get _diffusee => _actualites || _publique || _universites.isNotEmpty || _auditoires.isNotEmpty;
  num? _lu(TextEditingController t) => num.tryParse(t.text.replaceAll(RegExp(r'\s'), '').replaceAll(',', '.'));

  Json _corps() => {
        'title': _titre.text.trim(),
        'description': _description.text.trim(),
        'kind': _nature,
        'starts_at': _debut?.toUtc().toIso8601String(),
        'ends_at': _fin?.toUtc().toIso8601String(),
        'place': _lieu.text.trim(),
        'price': _gratuite ? '0' : '${_lu(_prix) ?? ''}',
        'currency': _devise,
        'capacity': _places.text.trim().isEmpty ? null : _lu(_places)?.toInt(),
        'hours': _academique ? _lu(_heures)?.toString() ?? '' : '',
        'modules': [if (_academique) for (final m in _modules.text.split('\n')) if (m.trim().isNotEmpty) m.trim()],
        'diffusion': {'actualites': _actualites, 'publique': _publique, 'universites': [..._universites], 'auditoires': [..._auditoires]},
        'reminder_hours': _rappel,
        'unlock_tasks': [..._retablies],
      };

  Map<String, String> get _fautes {
    final p = _lu(_prix), h = _lu(_heures), n = _lu(_places);
    return {
      if (_titre.text.trim().isEmpty) 'titre': tr('Donnez un titre à l’activité.'),
      if (_debut != null && _fin != null && !_fin!.isAfter(_debut!)) 'fin': tr('La fin doit être après le début.'),
      if (!_gratuite && (p == null || p <= 0)) 'prix': tr('Indiquez le montant, ou choisissez « Gratuite ».'),
      if (_places.text.trim().isNotEmpty && (n == null || n < 1 || n != n.roundToDouble())) 'places': tr('Indiquez un nombre entier.'),
      if (_academique && _heures.text.trim().isNotEmpty && (h == null || h < .5 || h > 2000)) 'heures': tr('Durée : entre 0,5 et 2 000 heures.'),
    };
  }

  Future<void> _choisirAffiche() async {
    try {
      final f = await demanderFichier(context, titre: tr('Affiche de l’activité'), pdf: false, cote: coteEcran);
      if (f != null && mounted) {
        setState(() {
          _affiche = f;
          _erreur = null;
        });
      }
    } on ErreurFichier catch (e) {
      if (mounted) setState(() => _erreur = tr(e.message));
    }
  }

  Future<void> _enregistrer() async {
    final k = ProviderScope.containerOf(context, listen: false), api = ref.read(apiProvider), a = _a;
    setState(() {
      _tente = true;
      _erreur = _fautes.isEmpty ? null : tr('Corrigez les champs signalés.');
    });
    if (_erreur != null) return;
    final corps = _corps();
    if (a != null) {
      final change = differences(_initial, corps);
      if (change.isEmpty) return Navigator.pop(context);
      setState(() => _envoi = true);
      try {
        // Réponse perdue : la modification se refait sans risque, elle donne le même résultat.
        await api.patch('/paiements/admin/${a.id}/', change);
        actualiserGestion(k, a.id);
        if (!mounted) return;
        dire(context, tr('Modifications enregistrées.'));
        fermer(context);
      } on ErreurApi catch (e) {
        if (mounted) {
          setState(() {
            _erreur = messageErreur(e);
            _envoi = false;
          });
        }
      }
      return;
    }
    if (_diffusee && !await confirmer(context, titre: tr('Créer et annoncer l’activité ?'), texte: tr('Les étudiants visés sont prévenus tout de suite. Vérifiez la date, le lieu et le montant.'), oui: tr('Créer et annoncer'))) return;
    if (!mounted) return;
    setState(() => _envoi = true);
    ActiviteGeree? neuve;
    var poste = false;
    try {
      if (_perdue != null) neuve = await _retrouver(api);
      if (neuve == null) {
        // Liste relue à l'instant : celle de l'écran précédent peut être ancienne.
        _perdue = ({for (final x in GestionActivites(await api.get('/paiements/admin/') as Json).activites) x.id}, corps);
        poste = true;
        neuve = ActiviteGeree(await api.post('/paiements/admin/', corps) as Json);
      }
    } on ErreurApi catch (e) {
      if (poste && (e.reseau || e.code >= 500)) {
        try {
          neuve = await _retrouver(api);
        } on ErreurApi {
          // Toujours pas de réponse : la recherche reprendra au prochain essai.
        }
      } else if (poste) {
        _perdue = null;
      }
      if (neuve == null) {
        if (mounted) {
          setState(() {
            _erreur = messageErreur(e);
            _envoi = false;
          });
        }
        return;
      }
    }
    var sansAffiche = false;
    if (_affiche != null) {
      try {
        await api.televerser('/paiements/admin/${neuve.id}/affiche/', _affiche);
      } on ErreurApi {
        sansAffiche = true;
      }
    }
    actualiserGestion(k);
    if (!mounted) return;
    dire(context, sansAffiche ? tr('Activité créée, mais l’affiche n’est pas partie : ajoutez-la depuis la fiche.') : tr('Activité créée.'));
    Navigator.of(context).pop(neuve.code);
  }

  /// Sans réponse à la création : un second envoi annoncerait deux fois l'activité.
  Future<ActiviteGeree?> _retrouver(Api api) async {
    final (avant, envoye) = _perdue!;
    final g = GestionActivites(await api.get('/paiements/admin/') as Json);
    return g.activites.where((x) => !avant.contains(x.id) && x.titre == envoye['title'] && x.lieu == envoye['place']).firstOrNull;
  }

  Future<void> _ajouter(String titre, List<Choix> choix, void Function(Choix) pris, {String? recherche}) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final r = await Navigator.of(context, rootNavigator: true).push<Choix>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => EcranListe(titre: titre, choix: choix, actuel: '', recherche: recherche)));
    if (r != null && mounted) setState(() => pris(r));
  }

  Widget _retirable(String nom, VoidCallback retirer) => Bloc(marge: const EdgeInsetsDirectional.only(start: 12), enfants: [
        Row(children: [Expanded(child: Text(nom, style: context.corps.copyWith(color: context.c.ink))), BoutonIcone('x', libelle: tr('Retirer : {x}', {'x': nom}), couleur: context.c.ink3, action: () => setState(retirer))]),
      ]);

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final c = context.c, a = _a, f = _tente ? _fautes : const <String, String>{}, fige = a?.prixFige ?? false, r = ref.watch(referenceProvider).value;
    void redessiner(String _) => setState(() {});
    final natures = {for (final e in naturesActivite().entries) if (e.key != 'carte') e.key: e.value};
    Future<void> quitter() async {
      final modifie = '${_corps()}' != '$_initial' || _affiche != null;
      if (modifie && !await confirmer(context, titre: tr('Quitter sans enregistrer ?'), texte: tr('Ce que vous avez saisi sera perdu.'), oui: tr('Quitter'), danger: true)) return;
      if (mounted) fermer(this.context);
    }

    return PopScope(
        canPop: false,
        onPopInvokedWithResult: (sorti, _) {
          if (!sorti && !_envoi) quitter();
        },
        child: AbsorbPointer(
            absorbing: _envoi,
            child: Ecran(
                barre: Barre(a == null ? tr('Nouvelle activité') : tr('Modifier l’activité'), retour: quitter),
                ecart: 16,
                pied: [if (_erreur != null) Alerte(_erreur!, ton: Ton.erreur), Bouton(a == null ? tr('Créer l’activité') : tr('Enregistrer'), icone: 'check', action: _enregistrer)],
                enfants: [
                  if (!_carte) ChampListe(tr('Type d’activité'), valeur: natures[_nature] ?? '', choix: [for (final e in natures.entries) Choix(e.key, e.value)], change: (x) => setState(() => _nature = x.valeur)),
                  Champ(tr('Titre'), controle: _titre, max: 140, erreur: f['titre'], capitales: TextCapitalization.sentences, change: redessiner),
                  Champ(tr('Description'), controle: _description, facultatif: true, lignes: 3, max: 600, capitales: TextCapitalization.sentences),
                  if (!_carte) ...[
                    ChampMoment(tr('Début'), valeur: _debut, facultatif: true, change: (d) => setState(() => _debut = d)),
                    ChampMoment(tr('Fin'), valeur: _fin, facultatif: true, erreur: f['fin'], min: _debut == null ? null : DateTime(_debut!.year, _debut!.month, _debut!.day), initiale: _debut?.add(const Duration(hours: 2)), change: (d) => setState(() => _fin = d)),
                    if (_academique) Text(tr('La formation se clôture seule à cette heure (sans fin : après la durée indiquée, ou 3 heures) et l’ajout au CV est proposé aux participants entrés.'), style: Textes.caption.copyWith(color: c.ink3)),
                    Champ(tr('Lieu'), controle: _lieu, facultatif: true, max: 160, capitales: TextCapitalization.sentences),
                  ],
                  if (_academique) ...[
                    Champ(tr('Durée en heures'), controle: _heures, facultatif: true, clavier: const TextInputType.numberWithOptions(decimal: true), erreur: f['heures'], aide: tr('Écrite sur le CV des participants.'), change: redessiner),
                    Champ(tr('Modules abordés'), controle: _modules, facultatif: true, lignes: 3, capitales: TextCapitalization.sentences, indice: tr('Un module par ligne')),
                  ],
                  TitrePartie(tr('Participation')),
                  if (fige)
                    Alerte(tr('Des paiements existent déjà : le montant ({x}) ne peut plus changer.', {'x': sens(a!.prix)}))
                  else ...[
                    ChoixSegments(options: {'g': tr('Gratuite'), 'p': tr('Payante')}, valeur: _gratuite ? 'g' : 'p', change: (v) => setState(() => _gratuite = v == 'g')),
                    if (!_gratuite) ...[
                      ChoixSegments(options: {'CDF': tr('Francs congolais (FC)'), 'USD': tr('Dollars (USD)')}, valeur: _devise, change: (v) => setState(() => _devise = v)),
                      Champ(tr('Montant'), controle: _prix, clavier: const TextInputType.numberWithOptions(decimal: true), erreur: f['prix'], change: redessiner),
                    ],
                  ],
                  if (!_gratuite && widget.retablissables.isNotEmpty) ...[
                    TitrePartie(tr('Tâches rétablies au paiement')),
                    Text(tr('Si l’administration a suspendu ces tâches à un étudiant pour défaut de paiement, le paiement confirmé les rétablit.'), style: context.corps.copyWith(color: c.ink2)),
                    Bloc(ecart: 4, marge: const EdgeInsets.symmetric(horizontal: 16, vertical: 8), enfants: [
                      for (final t in widget.retablissables) Coche(tachesEtudiant()[t] ?? t, valeur: _retablies.contains(t), change: (v) => setState(() => v ? _retablies.add(t) : _retablies.remove(t))),
                    ]),
                  ],
                  if (!_carte) ...[
                    Champ(tr('Nombre de places'), controle: _places, facultatif: true, clavier: TextInputType.number, erreur: f['places'], aide: tr('Vide : nombre de places non limité.'), change: redessiner),
                    if (a == null) ...[
                      TitrePartie(tr('Affiche')),
                      Rangee(icone: _affiche == null ? 'image' : 'check', titre: _affiche == null ? tr('Photographier ou choisir l’affiche') : tr('Affiche prête'), detail: _affiche == null ? tr('Facultatif · image') : poids(_affiche!.octets.length), action: _choisirAffiche),
                      if (_affiche != null) Image.memory(_affiche!.octets, height: 180, cacheWidth: 800, fit: BoxFit.contain, semanticLabel: tr('Affiche')),
                    ],
                    TitrePartie(tr('Où l’annoncer')),
                    Text(a == null ? tr('La fiche s’affiche aux endroits cochés et les personnes visées sont prévenues.') : tr('La fiche s’affiche aux endroits cochés. Personne n’est prévenu d’une modification : envoyez un rappel depuis la fiche.'), style: context.corps.copyWith(color: c.ink2)),
                    Bloc(ecart: 4, marge: const EdgeInsets.symmetric(horizontal: 16, vertical: 8), enfants: [
                      Coche(tr('Actualités · tous les étudiants'), valeur: _actualites, change: (v) => setState(() => _actualites = v)),
                      Coche(tr('e-Valve publique · tous les étudiants'), valeur: _publique, change: (v) => setState(() => _publique = v)),
                    ]),
                    for (final u in _universites) _retirable(u, () => _universites.remove(u)),
                    Bouton(tr('Ajouter une université'), icone: 'plus', petit: true, genre: Genre.secondaire, action: r == null ? null : () => _ajouter(tr('Université ou institut'), [for (final u in r.universites) if (!_universites.contains(u.nom)) u], (x) => _universites.add(x.nom), recherche: tr('Rechercher par nom ou par sigle'))),
                    for (final id in _auditoires) _retirable(widget.auditoires.where((x) => x.id == id).firstOrNull?.nom ?? tr('Auditoire'), () => _auditoires.remove(id)),
                    if (widget.auditoires.isNotEmpty) Bouton(tr('Ajouter un auditoire'), icone: 'plus', petit: true, genre: Genre.secondaire, action: () => _ajouter(tr('Auditoire'), [for (final x in widget.auditoires) if (!_auditoires.contains(x.id)) Choix('${x.id}', x.nom, detail: x.universite)], (x) => _auditoires.add(int.parse(x.valeur)))),
                    if (_diffusee) ChoixSegments(libelle: tr('Rappels aux personnes pas encore inscrites'), options: {for (final h in rythmes) '$h': h == 0 ? tr('Aucun') : tr('Toutes les {n} h', {'n': h})}, valeur: '$_rappel', change: (v) => setState(() => _rappel = int.parse(v))),
                  ],
                ])));
  }
}
