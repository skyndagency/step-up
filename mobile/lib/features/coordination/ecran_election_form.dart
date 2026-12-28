import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/envoi.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/reference.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/formulaire.dart';
import '../../design/theme.dart';
import '../elections/elections.dart';
import 'activites_gestion.dart' show differences;
import 'elections_gestion.dart';

/// Créer une élection, ou modifier [e]. À la création, se ferme avec son numéro.
class EcranElectionForm extends ConsumerStatefulWidget {
  const EcranElectionForm({super.key, this.e, required this.auditoires});
  final ElectionGeree? e;
  final List<AuditoireRef> auditoires;
  @override
  ConsumerState<EcranElectionForm> createState() => _EcranElectionFormState();
}

class _PosteSaisi {
  _PosteSaisi(String t, this.sieges) : titre = TextEditingController(text: t);
  final TextEditingController titre, conditions = TextEditingController();
  int sieges;
  bool blanc = true;
}

String _prix(Object? v) {
  final n = num.tryParse('$v') ?? 0;
  return (n == n.roundToDouble() ? '${n.round()}' : '$n').replaceAll('.', ',');
}

class _EcranElectionFormState extends ConsumerState<EcranElectionForm> {
  late final ElectionGeree? _e = widget.e;
  late final _titre = TextEditingController(text: _e?.titre), _description = TextEditingController(text: _e?.description), _tarif = TextEditingController(text: _prix(_e?.j['enrol_price'])), _chaine = TextEditingController(text: _e?.chaine);
  late final _postes = [if (_e == null) ...[_PosteSaisi('Président(e)', 1), _PosteSaisi('Délégués', 3)]];
  late String _portee = _e?.portee ?? 'tous', _valeur = _e?.porteeValeur ?? '', _devise = _e == null ? 'CDF' : texte(_e.j['currency']);
  late DateTime? _debutDepot = _e?.debutDepot ?? _dans(0, 1), _finDepot = _e?.finDepot ?? _dans(7), _debutVote = _e?.debutVote ?? _dans(10), _finVote = _e?.finVote ?? _dans(11);
  late final Json _initial = _corps();
  late final String _postesInitiaux = _textePostes;
  bool _envoi = false, _tente = false;
  String? _erreur;

  /// Création restée sans réponse : les élections d'avant et ce qui a été envoyé. Elle est recherchée avant tout nouvel envoi.
  (Set<String>, Json, String)? _perdue;

  /// Même calendrier proposé que sur le site, à l'heure pleine.
  static DateTime _dans(int jours, [int heures = 0]) {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day + jours, n.hour + 1 + heures);
  }

  bool get _vote => _e?.figee ?? false;
  bool get _clos => _e?.phase == Phase.resultats;
  String get _textePostes => [for (final p in _postes) '${p.titre.text}|${p.sieges}|${p.blanc}|${p.conditions.text}'].join('\n');

  @override
  void initState() {
    super.initState();
    _initial; // Lus avant toute saisie : la modification n'envoie que ce qui change.
    _postesInitiaux;
  }

  @override
  void dispose() {
    for (final x in [_titre, _description, _tarif, _chaine, for (final p in _postes) ...[p.titre, p.conditions]]) {
      x.dispose();
    }
    super.dispose();
  }

  num? get _montant => _tarif.text.trim().isEmpty ? 0 : num.tryParse(_tarif.text.replaceAll(RegExp(r'\s'), '').replaceAll(',', '.'));

  Json _corps() {
    String? iso(DateTime? d) => d?.toUtc().toIso8601String();
    return {
      'title': _titre.text.trim(),
      'description': _description.text.trim(),
      'scope': _portee,
      'scope_value': _portee == 'tous' ? '' : _valeur,
      'cand_start': iso(_debutDepot),
      'cand_end': iso(_finDepot),
      'vote_start': iso(_debutVote),
      'vote_end': iso(_finVote),
      'enrol_price': '${_montant ?? ''}',
      'currency': _devise,
      'youtube_channel': _chaine.text.trim(),
    };
  }

  Map<String, String> get _fautes {
    final n = DateTime.now(), p = _montant;
    bool avant(DateTime? a, DateTime? b, {bool egal = false}) => a != null && b != null && (a.isBefore(b) || egal && a.isAtSameMomentAs(b));
    return {
      if (_titre.text.trim().isEmpty) 'titre': tr('Donnez un titre à l’élection.'),
      if (_portee != 'tous' && _valeur.isEmpty) 'portee': tr('Précisez l’université ou l’auditoire concerné.'),
      if (!_vote) ...{
        if (_debutDepot == null) 'd1': tr('Indiquez cette date.'),
        if (_finDepot == null) 'd2': tr('Indiquez cette date.') else if (_debutDepot != null && !avant(_debutDepot, _finDepot)) 'd2': tr('Le dépôt doit finir après son ouverture.'),
        if (_debutVote == null) 'd3': tr('Indiquez cette date.') else if (_finDepot != null && !avant(_finDepot, _debutVote, egal: true)) 'd3': tr('Le vote ouvre après la fin du dépôt.'),
      },
      if (!_clos)
        if (_finVote == null) 'd4': tr('Indiquez cette date.') else if (_debutVote != null && !avant(_debutVote, _finVote)) 'd4': tr('Le vote doit finir après son ouverture.') else if (!_finVote!.isAfter(n)) 'd4': tr('La clôture du vote doit être dans le futur.'),
      if (p == null || p < 0) 'prix': tr('Indiquez un montant, ou 0.'),
      if (_e == null && !_postes.any((x) => x.titre.text.trim().isNotEmpty)) 'postes': tr('Ajoutez au moins un poste à pourvoir.'),
    };
  }

  static Future<List<ElectionGeree>> _lire(Api api) async => ElectionsGestion(await api.get('/elections/admin/') as Json).elections;
  Future<String?> _retrouver(Api api) async => (await _lire(api)).where((x) => !_perdue!.$1.contains(x.id) && x.titre == _perdue!.$2['title'] && x.debutVote == lireDate(_perdue!.$2['vote_start'])).firstOrNull?.id;

  Future<void> _enregistrer() async {
    final k = ProviderScope.containerOf(context, listen: false), api = ref.read(apiProvider), e = _e;
    setState(() {
      _tente = true;
      _erreur = _fautes.isEmpty ? null : tr('Corrigez les champs signalés.');
    });
    if (_erreur != null) return;
    final corps = _corps();
    void echec(ErreurApi x, {bool envoye = true}) {
      // La phase a pu changer, ou l'envoi passer quand même : tout est relu.
      e == null ? k.invalidate(electionsGestionProvider) : actualiserElections(k, e.id);
      if (!mounted) return;
      setState(() {
        _erreur = envoye ? messageEnvoi(x) : messageErreur(x);
        _envoi = false;
      });
    }

    if (e != null) {
      final change = differences(_initial, corps);
      if (change.isEmpty) return fermer(context);
      // L'université ou l'auditoire se lit avec la portée.
      if (change.containsKey('scope') || change.containsKey('scope_value')) change.addAll({'scope': corps['scope'], 'scope_value': corps['scope_value']});
      setState(() => _envoi = true);
      try {
        // Réponse perdue : la modification se refait sans risque, elle donne le même résultat.
        await api.patch('/elections/admin/${e.id}/', change);
      } on ErreurApi catch (x) {
        return echec(x);
      } catch (_) {
        if (mounted) setState(() => _envoi = false);
        rethrow;
      }
      actualiserElections(k, e.id);
      if (!mounted) return;
      dire(context, tr('Modifications enregistrées.'));
      return fermer(context);
    }
    setState(() => _envoi = true);
    String? id;
    var poste = false, ancienne = false;
    try {
      if (_perdue != null) id = await _retrouver(api);
      ancienne = id != null && ('${_perdue!.$2}' != '$corps' || _perdue!.$3 != _textePostes);
      if (id == null) {
        _perdue = ({for (final x in await _lire(api)) x.id}, corps, _textePostes);
        poste = true;
        id = '${(await api.post('/elections/admin/', {...corps, 'posts': [for (final p in _postes) if (p.titre.text.trim().isNotEmpty) {'title': p.titre.text.trim(), 'seats': p.sieges, 'allow_blank': p.blanc, if (p.conditions.text.trim().isNotEmpty) 'conditions': p.conditions.text.trim()}]}) as Json)['id']}';
      }
    } on ErreurApi catch (x) {
      if (poste && incertain(x)) {
        try {
          id = await _retrouver(api);
        } on ErreurApi {
          // Toujours pas de réponse : la recherche reprendra au prochain essai.
        }
      } else if (poste) {
        _perdue = null;
      }
      if (id == null) return echec(x, envoye: poste);
    } catch (_) {
      if (mounted) setState(() => _envoi = false);
      rethrow;
    }
    k.invalidate(electionsGestionProvider);
    if (!mounted) return;
    dire(context, ancienne ? tr('L’élection était déjà créée, dans sa première version : vérifiez-la et corrigez-la ici.') : tr('Élection créée : distribuez le code d’accès.'));
    Navigator.of(context).pop(id);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final c = context.c, f = _tente ? _fautes : const <String, String>{}, r = ref.watch(referenceProvider).value;
    final aide = context.corps.copyWith(color: c.ink2);
    void redessiner(String _) => setState(() {});
    DateTime? jourDe(DateTime? d) => d == null ? null : DateTime(d.year, d.month, d.day);
    return EcranFormulaire(
        titre: _e == null ? tr('Nouvelle élection') : tr('Modifier l’élection'),
        modifie: () => differences(_initial, _corps()).isNotEmpty || _textePostes != _postesInitiaux,
        envoi: _envoi,
        erreur: _erreur,
        boutons: [Bouton(_e == null ? tr('Créer l’élection') : tr('Enregistrer'), icone: 'check', action: _enregistrer)],
        enfants: [
          if (_vote) Alerte(_clos ? tr('Le vote est clos : ses dates, sa portée et son prix ne changent plus.') : tr('Le vote a commencé : seuls le titre, la présentation, la chaîne et la clôture peuvent encore changer.')),
          Champ(tr('Titre'), controle: _titre, max: 160, indice: tr('Ex. Bureau des étudiants 2027'), erreur: f['titre'], capitales: TextCapitalization.sentences, change: redessiner),
          Champ(tr('Présentation'), controle: _description, facultatif: true, lignes: 2, max: 1200, capitales: TextCapitalization.sentences),
          if (!_vote) ...[
            TitrePartie(tr('Qui vote ?')),
            for (final p in porteesElection().entries)
              Rangee(icone: switch (p.key) { 'tous' => 'globe', 'universite' => 'home', _ => 'users' }, titre: p.value, choisie: _portee == p.key, action: () => setState(() {
                    if (_portee != p.key) _valeur = '';
                    _portee = p.key;
                  })),
            if (_portee == 'universite') ChampListe(tr('Université ou institut'), valeur: _valeur, choix: r?.universites ?? const [], erreur: f['portee'], recherche: tr('Rechercher par nom ou par sigle'), change: (x) => setState(() => _valeur = x.nom)),
            if (_portee == 'auditoire') ...[
              if (widget.auditoires.isEmpty) Alerte(tr('Aucun auditoire ouvert cette année.'), ton: Ton.attente),
              ChampListe(tr('Auditoire'), valeur: widget.auditoires.where((x) => '${x.id}' == _valeur).firstOrNull?.nom ?? (_valeur.isEmpty ? '' : tr('Auditoire')), choix: [for (final x in widget.auditoires) Choix('${x.id}', x.nom, detail: x.universite)], erreur: f['portee'], change: (x) => setState(() => _valeur = x.valeur)),
            ],
          ],
          if (!_clos) TitrePartie(tr('Calendrier')),
          if (!_vote) ...[
            Text(tr('Entre la fin du dépôt et l’ouverture du vote : la campagne, avec les discours et les programmes.'), style: aide),
            ChampMoment(tr('Ouverture du dépôt des candidatures'), valeur: _debutDepot, erreur: f['d1'], change: (d) => setState(() => _debutDepot = d)),
            ChampMoment(tr('Fin du dépôt des candidatures'), valeur: _finDepot, erreur: f['d2'], min: jourDe(_debutDepot), change: (d) => setState(() => _finDepot = d)),
            ChampMoment(tr('Ouverture du vote'), valeur: _debutVote, erreur: f['d3'], min: jourDe(_finDepot), change: (d) => setState(() => _debutVote = d)),
          ],
          if (!_clos) ChampMoment(tr('Clôture du vote'), valeur: _finVote, erreur: f['d4'], min: _vote ? null : jourDe(_debutVote), change: (d) => setState(() => _finVote = d)),
          if (!_vote) ...[
            TitrePartie(tr('Enrôlement des électeurs')),
            Champ(tr('Prix du code d’enrôlement'), controle: _tarif, clavier: const TextInputType.numberWithOptions(decimal: true), erreur: f['prix'], aide: tr('0 : enrôlement gratuit.'), change: redessiner),
            if ((_montant ?? 0) > 0) ChoixSegments(options: {'CDF': tr('Francs congolais (FC)'), 'USD': tr('Dollars (USD)')}, valeur: _devise, change: (v) => setState(() => _devise = v)),
          ],
          Champ(tr('Chaîne YouTube de l’élection'), controle: _chaine, facultatif: true, clavier: TextInputType.url, indice: 'https://www.youtube.com/@…'),
          if (_e == null) ...[
            TitrePartie(tr('Postes à pourvoir')),
            for (final p in _postes)
              Bloc(key: ObjectKey(p), marge: const EdgeInsets.all(12), ecart: 8, enfants: [
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Expanded(child: Champ(tr('Nom du poste'), controle: p.titre, max: 120, capitales: TextCapitalization.sentences, change: redessiner)),
                  if (_postes.length > 1)
                    BoutonIcone('x', libelle: tr('Retirer : {x}', {'x': p.titre.text.trim().isEmpty ? tr('Nom du poste') : p.titre.text.trim()}), couleur: c.ink3, action: () {
                      setState(() => _postes.remove(p));
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        p.titre.dispose();
                        p.conditions.dispose();
                      });
                    }),
                ]),
                ReglagesPoste(sieges: p.sieges, blanc: p.blanc, change: (s, b) => setState(() {
                      p.sieges = s;
                      p.blanc = b;
                    })),
                Champ(tr('Conditions pour être candidat'), controle: p.conditions, facultatif: true, lignes: 2, max: 1000, aide: tr('Une condition par ligne.'), action: TextInputAction.newline, capitales: TextCapitalization.sentences),
              ]),
            if (f['postes'] != null) Alerte(f['postes']!, ton: Ton.erreur),
            if (_postes.length < 20) Bouton(tr('Ajouter un poste'), icone: 'plus', petit: true, genre: Genre.secondaire, action: () => setState(() => _postes.add(_PosteSaisi('', 1)))),
          ],
        ]);
  }
}

/// Nombre de sièges et vote blanc.
class ReglagesPoste extends StatelessWidget {
  const ReglagesPoste({super.key, required this.sieges, required this.blanc, required this.change});
  final int sieges;
  final bool blanc;
  final void Function(int sieges, bool blanc) change;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ChampNombre(tr('Sièges à pourvoir'), valeur: sieges, min: 1, max: 30, aide: sieges > 1 ? tr('Jusqu’à {n} choix par électeur', {'n': sieges}) : tr('Un seul choix par électeur'), change: (v) => change(v, blanc)),
        Coche(tr('Vote blanc autorisé'), valeur: blanc, change: (v) => change(sieges, v)),
      ]);
}

/// Ajouter un poste à [e], ou changer les conditions de [p].
class EcranPoste extends ConsumerStatefulWidget {
  const EcranPoste(this.e, {super.key, this.p});
  final ElectionGeree e;
  final PosteGere? p;
  @override
  ConsumerState<EcranPoste> createState() => _EcranPosteState();
}

class _EcranPosteState extends ConsumerState<EcranPoste> {
  final _titre = TextEditingController();
  late final _conditions = TextEditingController(text: texte(widget.p?.j['conditions']));
  int _sieges = 1;
  bool _blanc = true, _envoi = false;
  String? _erreur;

  /// Poste resté sans réponse : ceux d'avant et ce qui a été envoyé. Il est recherché avant tout nouvel envoi.
  (Set<int>, String, String)? _perdu;

  @override
  void dispose() {
    _titre.dispose();
    _conditions.dispose();
    super.dispose();
  }

  Future<void> _enregistrer() async {
    final k = ProviderScope.containerOf(context, listen: false), api = ref.read(apiProvider), id = widget.e.id, p = widget.p, t = _titre.text.trim(), conditions = _conditions.text.trim();
    setState(() => _erreur = p == null && t.isEmpty ? tr('Donnez un nom au poste.') : null);
    if (_erreur != null) return;
    setState(() => _envoi = true);
    final saisi = '$_sieges|$_blanc|$conditions';
    var ancien = false, poste = p != null;
    try {
      if (p != null) {
        await api.patch('/elections/admin/$id/postes/${p.id}/', {'conditions': conditions});
      } else {
        Future<bool> ajoute() async => (await lireElection(api, id)).postes.any((x) => !_perdu!.$1.contains(x.id) && x.titre == _perdu!.$2);
        if (_perdu == null || !await ajoute()) {
          _perdu = ({for (final x in (await lireElection(api, id)).postes) x.id}, t, saisi);
          poste = true;
          await envoyer(() => api.post('/elections/admin/$id/postes/', {'title': t, 'seats': _sieges, 'allow_blank': _blanc, 'conditions': conditions}), fait: ajoute);
        } else {
          ancien = _perdu!.$2 != t || _perdu!.$3 != saisi;
        }
      }
    } on ErreurApi catch (e) {
      if (poste && !incertain(e)) _perdu = null;
      actualiserElections(k, id);
      if (mounted) {
        setState(() {
          _erreur = poste ? messageEnvoi(e) : messageErreur(e);
          _envoi = false;
        });
      }
      return;
    } catch (_) {
      if (mounted) setState(() => _envoi = false);
      rethrow;
    }
    actualiserElections(k, id);
    if (!mounted) return;
    dire(context, ancien ? tr('Le poste était déjà ajouté, dans sa première version : vérifiez-le.') : p == null ? tr('Poste ajouté.') : tr('Conditions enregistrées.'));
    fermer(context);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final p = widget.p;
    return EcranFormulaire(
        titre: p == null ? tr('Nouveau poste') : tr('Conditions du poste'),
        modifie: () => _titre.text.trim().isNotEmpty || _conditions.text.trim() != texte(p?.j['conditions']),
        envoi: _envoi,
        erreur: _erreur,
        boutons: [Bouton(p == null ? tr('Ajouter le poste') : tr('Enregistrer'), icone: 'check', action: _enregistrer)],
        enfants: [
          if (p == null) ...[
            Champ(tr('Nom du poste'), controle: _titre, max: 120, capitales: TextCapitalization.sentences),
            ReglagesPoste(sieges: _sieges, blanc: _blanc, change: (s, b) => setState(() {
                  _sieges = s;
                  _blanc = b;
                })),
          ] else
            TitreEcran(p.titre),
          Champ(tr('Conditions pour être candidat'), controle: _conditions, facultatif: true, lignes: 5, max: 1000, aide: tr('Une condition par ligne. Les étudiants les lisent avant de postuler ; vous les vérifiez avant de valider.'), capitales: TextCapitalization.sentences),
        ]);
  }
}
