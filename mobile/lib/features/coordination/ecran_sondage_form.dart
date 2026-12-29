import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/envoi.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/reference.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/formulaire.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import 'elections_gestion.dart' show AuditoireRef, porteesElection;
import 'sondages_gestion.dart';

/// Créer un sondage, ou modifier le brouillon [s]. Se ferme avec son numéro.
class EcranSondageForm extends ConsumerStatefulWidget {
  const EcranSondageForm({super.key, this.s, required this.auditoires});
  final SondageGere? s;
  final List<AuditoireRef> auditoires;
  @override
  ConsumerState<EcranSondageForm> createState() => _EcranSondageFormState();
}

class _EcranSondageFormState extends ConsumerState<EcranSondageForm> {
  late final SondageGere? _s = widget.s;
  late final _titre = TextEditingController(text: _s?.titre), _description = TextEditingController(text: _s?.description), _points = TextEditingController(text: '${_s?.points ?? 0}');
  late String _portee = _s?.portee ?? 'tous', _valeur = _s?.porteeValeur ?? '';
  late DateTime? _debut = _s?.debut, _fin = _s?.fin;
  late bool _direct = _s?.resultatsDirect ?? false;
  late final _questions = [for (final q in _s?.questions ?? const []) QuestionSaisie.de(q)];
  late final String _initial = jsonEncode(_corps());
  bool _envoi = false, _tente = false;
  String? _erreur;

  /// Création restée sans réponse : les sondages d'avant et le titre envoyé. Elle est recherchée avant tout nouvel envoi.
  (Set<String>, String)? _perdue;

  @override
  void initState() {
    super.initState();
    _initial; // Lu avant toute saisie.
  }

  @override
  void dispose() {
    for (final x in [_titre, _description, _points]) {
      x.dispose();
    }
    super.dispose();
  }

  int? get _nombrePoints => _points.text.trim().isEmpty ? 0 : int.tryParse(_points.text.trim());

  Json _corps() => {
        'titre': serrer(_titre.text),
        'description': _description.text.trim(),
        'scope': _portee,
        'scope_value': _portee == 'tous' ? '' : _valeur,
        'debut': _debut?.toUtc().toIso8601String(),
        'fin': _fin?.toUtc().toIso8601String(),
        'points': _nombrePoints ?? _points.text.trim(),
        'resultats_direct': _direct,
        'questions': [for (final q in _questions) q.corps],
      };

  Map<String, String> get _fautes {
    final p = _nombrePoints;
    return {
      if (serrer(_titre.text).length < 3) 'titre': tr('Donnez un titre au sondage.'),
      if (_portee != 'tous' && _valeur.isEmpty) 'portee': tr('Précisez l’université ou l’auditoire concerné.'),
      if (_fin != null)
        if (_debut != null && !_fin!.isAfter(_debut!)) 'fin': tr('La fin doit suivre le début') else if (!_fin!.isAfter(DateTime.now())) 'fin': tr('La fin doit être dans le futur'),
      if (p == null || p < 0 || p > maxPoints) 'points': tr('Entre 0 et 1 000 points'),
      if (_questions.isEmpty) 'questions': tr('Ajoutez au moins une question.'),
      for (final (i, q) in _questions.indexed) 'q$i': ?(q.fauteEnonce ?? q.fauteChoix),
    };
  }

  static Future<List<SondageGere>> _lire(Api api) async => SondagesGestion(await api.get(cheminSondages) as Json).sondages;
  Future<String?> _retrouver(Api api) async => _perdue == null ? null : (await _lire(api)).where((x) => x.brouillon && !_perdue!.$1.contains(x.id) && x.titre == _perdue!.$2).firstOrNull?.id;

  Future<String> _envoyer(Api api, Json corps) async {
    // Un brouillon déjà créé par un envoi sans réponse reçoit la dernière version, au lieu d'un second sondage.
    final id = _s?.id ?? await _retrouver(api);
    if (id != null) {
      await api.put('$cheminSondages$id/', corps);
      return id;
    }
    _perdue = ({for (final x in await _lire(api)) x.id}, '${corps['titre']}');
    try {
      return '${(await api.post(cheminSondages, corps) as Json)['id']}';
    } on ErreurApi catch (e) {
      if (!incertain(e)) {
        _perdue = null;
        rethrow;
      }
      final String? cree;
      try {
        cree = await _retrouver(api);
      } on ErreurApi {
        throw e;
      }
      if (cree == null) rethrow;
      return cree;
    }
  }

  Future<void> _enregistrer() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final k = ProviderScope.containerOf(context, listen: false), api = ref.read(apiProvider), corps = _corps();
    setState(() {
      _tente = true;
      _erreur = _fautes.isEmpty ? null : tr('Corrigez les champs signalés.');
    });
    if (_erreur != null) return;
    if (_s != null && jsonEncode(corps) == _initial) return fermer(context);
    setState(() => _envoi = true);
    final String id;
    try {
      id = await _envoyer(api, corps);
    } on ErreurApi catch (e) {
      actualiserSondages(k);
      if (!mounted) return;
      return setState(() {
        _erreur = messageEnvoi(e);
        _envoi = false;
      });
    } catch (_) {
      if (mounted) setState(() => _envoi = false);
      rethrow;
    }
    actualiserSondages(k);
    if (!mounted) return;
    dire(context, _s == null ? tr('Brouillon créé') : tr('Sondage enregistré'));
    Navigator.of(context).pop(id);
  }

  Future<void> _question([int? i]) async {
    final q = await Navigator.of(context).push<QuestionSaisie>(MaterialPageRoute(builder: (_) => EcranQuestion(q: i == null ? null : _questions[i])));
    if (q == null || !mounted) return;
    setState(() => i == null ? _questions.add(q) : _questions[i] = q);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final c = context.c, f = _tente ? _fautes : const <String, String>{}, r = ref.watch(referenceProvider).value, d = _debut;
    void redessiner(String _) => setState(() {});
    return EcranFormulaire(
        titre: _s == null ? tr('Nouveau sondage') : tr('Modifier le sondage'),
        modifie: () => jsonEncode(_corps()) != _initial,
        envoi: _envoi,
        erreur: _erreur,
        boutons: [Bouton(_s == null ? tr('Créer le brouillon') : tr('Enregistrer'), icone: 'check', action: _enregistrer)],
        enfants: [
          if (_s?.auConseil ?? false) Alerte(tr('Ce sondage est au conseil : le modifier efface les signatures, il faudra le proposer à nouveau.'), ton: Ton.attente),
          Champ(tr('Titre'), controle: _titre, max: 150, indice: tr('Ex. « Votre avis sur les stages »'), erreur: f['titre'], capitales: TextCapitalization.sentences, change: redessiner),
          Champ(tr('Présentation'), controle: _description, facultatif: true, lignes: 2, max: 2000, capitales: TextCapitalization.sentences),
          TitrePartie(tr('Questions')),
          if (_questions.isEmpty) Text(tr('Chaque étudiant répond à toutes les questions, une seule fois.'), style: context.corps.copyWith(color: c.ink2)),
          for (final (i, q) in _questions.indexed)
            ApercuQuestion(i, q, key: ObjectKey(q), erreur: f['q$i'], actions: [
              Bouton(tr('Modifier'), icone: 'pen', petit: true, genre: Genre.secondaire, action: () => _question(i)),
              if (i > 0) Bouton(tr('Monter'), petit: true, genre: Genre.discret, action: () => setState(() => _questions.insert(i - 1, _questions.removeAt(i)))),
              if (i < _questions.length - 1) Bouton(tr('Descendre'), petit: true, genre: Genre.discret, action: () => setState(() => _questions.insert(i + 1, _questions.removeAt(i)))),
              Bouton(tr('Retirer'), petit: true, genre: Genre.discret, action: () => setState(() => _questions.removeAt(i))),
            ]),
          if (f['questions'] != null) Alerte(f['questions']!, ton: Ton.erreur),
          if (_questions.length < maxQuestions) Bouton(tr('Ajouter une question'), icone: 'plus', petit: true, genre: Genre.secondaire, action: () => _question()),
          TitrePartie(tr('Qui répond ?')),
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
          TitrePartie(tr('Dates et points')),
          Text(tr('Sans début : ouvert dès la publication. Sans fin : ouvert jusqu’à ce que vous le cloriez.'), style: context.corps.copyWith(color: c.ink2)),
          ChampMoment(tr('Début'), valeur: d, facultatif: true, change: (x) => setState(() => _debut = x)),
          ChampMoment(tr('Fin'), valeur: _fin, facultatif: true, erreur: f['fin'], min: d == null ? null : DateTime(d.year, d.month, d.day), change: (x) => setState(() => _fin = x)),
          Champ(tr('Points gagnés en répondant'), controle: _points, clavier: TextInputType.number, max: 4, erreur: f['points'], aide: tr('0 : aucun point, publication directe. Avec des points : accord de STEP-Up et de la coordination.'), change: redessiner),
          Coche(tr('Montrer les résultats en direct à ceux qui ont déjà répondu'), valeur: _direct, change: (v) => setState(() => _direct = v)),
        ]);
  }
}

/// Une question telle que l'étudiant la lira, sans les cases.
class ApercuQuestion extends StatelessWidget {
  const ApercuQuestion(this.i, this.q, {super.key, this.erreur, this.actions = const []});
  final int i;
  final QuestionSaisie q;
  final String? erreur;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) {
    final c = context.c, corps = context.corps.copyWith(color: c.ink2);
    return Bloc(ecart: 8, enfants: [
      TitrePartie('${i + 1}. ${isole(q.enonce)}', petit: true),
      Text(q.multiple ? tr('Plusieurs réponses possibles') : tr('Une seule réponse'), style: Textes.caption.copyWith(color: c.ink3)),
      for (final x in q.choix) Text('• ${isole(x)}', style: corps),
      if (q.autre) Text('• ${tr('Autre (réponse libre)')}', style: corps),
      if (erreur != null) Alerte(erreur!, ton: Ton.erreur),
      if (actions.isNotEmpty) Wrap(spacing: 8, runSpacing: 8, children: actions),
    ]);
  }
}

/// Rédiger une question. Se ferme avec la question, que le formulaire du sondage enregistrera.
class EcranQuestion extends ConsumerStatefulWidget {
  const EcranQuestion({super.key, this.q});
  final QuestionSaisie? q;
  @override
  ConsumerState<EcranQuestion> createState() => _EcranQuestionState();
}

class _EcranQuestionState extends ConsumerState<EcranQuestion> {
  late final _enonce = TextEditingController(text: widget.q?.enonce);
  late final _choix = [for (final x in widget.q?.choix ?? const ['', '']) TextEditingController(text: x)];
  late bool _multiple = widget.q?.multiple ?? false, _autre = widget.q?.autre ?? false;
  late final String _initial = jsonEncode(_lue.corps);
  bool _tente = false;

  QuestionSaisie get _lue => QuestionSaisie(enonce: serrer(_enonce.text), multiple: _multiple, autre: _autre, choix: [for (final x in _choix) if (serrer(x.text).isNotEmpty) serrer(x.text)]);

  @override
  void initState() {
    super.initState();
    _initial;
  }

  @override
  void dispose() {
    for (final x in [_enonce, ..._choix]) {
      x.dispose();
    }
    super.dispose();
  }

  void _garder() {
    final q = _lue;
    setState(() => _tente = true);
    if (q.fauteEnonce == null && q.fauteChoix == null) Navigator.of(context).pop(q);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final q = _lue;
    void redessiner(String _) => setState(() {});
    return EcranFormulaire(
        titre: widget.q == null ? tr('Nouvelle question') : tr('Modifier la question'),
        modifie: () => jsonEncode(_lue.corps) != _initial,
        envoi: false,
        boutons: [Bouton(widget.q == null ? tr('Ajouter la question') : tr('Garder la question'), icone: 'check', action: _garder)],
        enfants: [
          Champ(tr('Votre question'), controle: _enonce, lignes: 2, max: 400, erreur: _tente ? q.fauteEnonce : null, capitales: TextCapitalization.sentences, change: redessiner),
          ChoixSegments(options: {'une': tr('Une seule réponse'), 'plusieurs': tr('Plusieurs réponses')}, valeur: _multiple ? 'plusieurs' : 'une', change: (v) => setState(() => _multiple = v == 'plusieurs')),
          for (final (i, x) in _choix.indexed)
            Row(key: ObjectKey(x), crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(child: Champ(tr('Réponse {n}', {'n': i + 1}), controle: x, max: 200, capitales: TextCapitalization.sentences, change: redessiner)),
              if (_choix.length > 1)
                BoutonIcone('x', libelle: tr('Retirer : {x}', {'x': tr('Réponse {n}', {'n': i + 1})}), couleur: context.c.ink3, action: () {
                  setState(() => _choix.remove(x));
                  WidgetsBinding.instance.addPostFrameCallback((_) => x.dispose());
                }),
            ]),
          if (_tente && q.fauteChoix != null) Alerte(q.fauteChoix!, ton: Ton.erreur),
          if (_choix.length < maxChoix) Bouton(tr('Ajouter une réponse'), icone: 'plus', petit: true, genre: Genre.secondaire, action: () => setState(() => _choix.add(TextEditingController()))),
          Coche(tr('Ajouter « Autre » à écrire'), valeur: _autre, change: (v) => setState(() => _autre = v)),
        ]);
  }
}
