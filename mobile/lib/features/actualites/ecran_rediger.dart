import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/envoi.dart';
import '../../core/fichiers.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/modeles.dart';
import '../../core/reference.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/fichier_serveur.dart';
import '../../design/fichiers_ui.dart';
import '../../design/formulaire.dart';
import '../../design/theme.dart';
import 'actualites.dart';

/// Même règle que le serveur : seul un compte Coordination rédige, selon ses tâches.
bool redige(Utilisateur u, [String tache = 'coord.news.write']) => u.role == 'coordination' && u.peut(tache);

/// Sans le droit de publier, on ne modifie que les brouillons : l'enregistrement retirerait l'actualité aux lecteurs.
bool modifiable(Utilisateur u, Actualite n) => redige(u) && (n.brouillon || redige(u, 'coord.news.publish'));

/// Écrire une actualité ou un sondage, ou modifier [n].
class EcranRediger extends ConsumerStatefulWidget {
  const EcranRediger({super.key, this.n});
  final Actualite? n;
  @override
  ConsumerState<EcranRediger> createState() => _EcranRedigerState();
}

class _EcranRedigerState extends ConsumerState<EcranRediger> {
  late final Actualite? _n = widget.n;
  late final _titre = TextEditingController(text: _n?.titre), _resume = TextEditingController(text: _n?.resume), _corps = TextEditingController(text: _n?.corps), _lieu = TextEditingController(text: _n?.lieuEvenement);
  late final _reponses = [for (final x in _n?.sondage?.options ?? const [{}, {}]) TextEditingController(text: texte(x['label']))];
  late String _categorie = _n?.categorie ?? '', _jour = _n?.dateEvenement ?? '';
  late bool _une = _n?.une ?? false, _multiple = _n?.sondage?.multiple ?? false;
  late DateTime? _cloture = lireDate(_n?.sondage?.cloture);
  late final Map<String, String> _initial = _champs('');
  Fichier? _image;
  bool _sansImage = false, _envoi = false, _tente = false;
  String? _erreur;

  /// Création restée sans réponse : les actualités d'avant, le titre et le type envoyés. Elle est recherchée avant tout nouvel envoi.
  (Set<int>, String, String)? _perdue;

  bool get _sondage => _categorie == 'sondage';
  bool get _publiee => _n != null && !_n.brouillon;

  /// Des personnes ont déjà répondu : le serveur n'accepte plus d'autres réponses.
  bool get _fige => (_n?.sondage?.votants ?? 0) > 0;

  @override
  void initState() {
    super.initState();
    _initial; // Lu avant toute saisie, pour savoir ce qui a changé.
  }

  @override
  void dispose() {
    for (final x in [_titre, _resume, _corps, _lieu, ..._reponses]) {
      x.dispose();
    }
    super.dispose();
  }

  List<String> get _choix => [for (final x in _reponses) if (x.text.trim().isNotEmpty) x.text.trim()];

  Map<String, String> _champs(String statut) => {
        'title': _titre.text.trim(),
        'category': _categorie,
        'excerpt': _resume.text.trim(),
        'body': _corps.text.trim(),
        'status': statut,
        'is_featured': _une ? '1' : '',
        'remove_cover': _sansImage ? '1' : '',
        if (_categorie == 'evenements') ...{'event_date': _jour, 'event_lieu': _lieu.text.trim()},
        if (_sondage) ...{'options': jsonEncode(_choix), 'poll_multiple': _multiple ? '1' : '', 'poll_closes_at': _cloture?.toUtc().toIso8601String() ?? ''},
      };

  Map<String, String> get _fautes => {
        if (_categorie.isEmpty) 'type': tr('Choisissez un type d’actualité.'),
        if (_titre.text.trim().length < 6) 'titre': tr('Titre trop court : 6 caractères au moins.'),
        if (!_sondage && _corps.text.trim().length < 40) 'corps': tr('Texte trop court : 40 caractères au moins.'),
        if (_fige) ...{} else if (_sondage && _choix.length < 2) 'reponses': tr('Écrivez au moins deux réponses.') else if (_sondage && _choix.toSet().length < _choix.length) 'reponses': tr('Deux réponses sont identiques.'),
        if (_sondage && !_publiee && _cloture != null && !_cloture!.isAfter(DateTime.now())) 'cloture': tr('La clôture doit être dans le futur.'),
      };

  Future<void> _choisirImage() async {
    try {
      final f = await demanderFichier(context, titre: tr('Image de couverture'), pdf: false, cote: coteEcran);
      if (f == null || !mounted) return;
      setState(() {
        _image = f;
        _sansImage = false;
        _erreur = null;
      });
    } on ErreurFichier catch (e) {
      if (mounted) setState(() => _erreur = tr(e.message));
    }
  }

  static Future<List<Actualite>> _lire(Api api) async => [for (final x in liste((await api.get('/news/sync/') as Json)['news'])) Actualite(x)];
  Actualite? _retrouver(List<Actualite> l) => l.where((x) => !_perdue!.$1.contains(x.id) && x.titre == _perdue!.$2 && x.categorie == _perdue!.$3).firstOrNull;

  Future<void> _enregistrer(String statut) async {
    final k = ProviderScope.containerOf(context, listen: false), api = ref.read(apiProvider), publie = statut == 'publie';
    setState(() {
      _tente = true;
      _erreur = _fautes.isEmpty ? null : tr('Corrigez les champs signalés.');
    });
    if (_erreur != null) return;
    // Seule la première publication prévient les comptes.
    if (publie && texte(_n?.date).isEmpty && !await confirmer(context, titre: tr('Publier maintenant ?'), texte: tr('Tous les comptes STEP-Up reçoivent une notification. Relisez le titre et le texte.'), oui: tr('Publier'))) return;
    if (_publiee && !publie && mounted && !await confirmer(context, titre: tr('Retirer de la publication ?'), texte: tr('L’actualité redevient un brouillon : les étudiants ne la voient plus.'), oui: tr('Repasser en brouillon'), danger: true)) return;
    if (!mounted) return;
    setState(() => _envoi = true);
    var id = _n?.id, poste = false;
    try {
      if (id == null && _perdue != null) id = _retrouver(await _lire(api))?.id;
      if (id == null) _perdue = ({for (final x in await _lire(api)) x.id}, _titre.text.trim(), _categorie);
      poste = true;
      // Avec un identifiant, un second envoi donne le même résultat.
      await api.televerser('/news/', _image, champ: 'cover', champs: {if (id != null) 'id': '$id', ..._champs(statut)});
    } on ErreurApi catch (e) {
      Actualite? trouvee;
      if (poste && id == null) {
        if (incertain(e)) {
          try {
            trouvee = _retrouver(await _lire(api));
          } on ErreurApi {
            // Toujours pas de réponse : la recherche reprendra au prochain essai.
          }
        } else {
          _perdue = null;
        }
      }
      if (trouvee == null) {
        k.invalidate(actualitesProvider);
        if (mounted) {
          setState(() {
            _erreur = poste ? messageEnvoi(e) : messageErreur(e);
            _envoi = false;
          });
        }
        return;
      }
      id = trouvee.id;
    } catch (_) {
      if (mounted) setState(() => _envoi = false);
      rethrow;
    }
    k.invalidate(actualitesProvider);
    if (id != null) imageChangee(k, '/news/$id/cover/');
    if (!mounted) return;
    dire(context, publie ? (_publiee ? tr('Modifications enregistrées.') : tr('Actualité publiée.')) : tr('Brouillon enregistré.'));
    fermer(context);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final u = ref.watch(moiProvider), n = _n, f = _tente ? _fautes : const <String, String>{}, noms = categoriesActualite(), c = context.c, auj = DateTime.now();
    if (u == null) return const Scaffold();
    final droitPublier = redige(u, 'coord.news.publish'), garde = n != null && n.couverture && !_sansImage;
    void redessiner(String _) => setState(() {});
    return EcranFormulaire(
        titre: n == null ? tr('Nouvelle actualité') : tr('Modifier l’actualité'),
        modifie: () => '${_champs('')}' != '$_initial' || _image != null,
        envoi: _envoi,
        erreur: _erreur,
        boutons: [
          if (droitPublier) Bouton(_publiee ? tr('Enregistrer') : tr('Publier'), icone: _publiee ? 'check' : 'send', action: () => _enregistrer('publie')),
          Bouton(_publiee ? tr('Repasser en brouillon') : tr('Enregistrer en brouillon'), genre: droitPublier ? Genre.discret : Genre.principal, action: () => _enregistrer('brouillon')),
        ],
        enfants: [
          if (!droitPublier) Alerte(tr('Vous pouvez rédiger. La publication revient à une personne qui en a la tâche.')),
          if (_fige)
            Alerte(tr('Des personnes ont déjà répondu : les réponses du sondage ne peuvent plus changer.'))
          else
            ChampListe(tr('Type d’actualité'), valeur: noms[_categorie] ?? '', choix: [for (final e in noms.entries) Choix(e.key, e.value)], erreur: f['type'], change: (x) => setState(() => _categorie = x.valeur)),
          Champ(_sondage ? tr('Question') : tr('Titre'), controle: _titre, max: 160, erreur: f['titre'], capitales: TextCapitalization.sentences, change: redessiner),
          Champ(tr('Résumé'), controle: _resume, facultatif: true, lignes: 2, max: 240, aide: tr('Affiché dans la liste. Vide : le début du texte.'), capitales: TextCapitalization.sentences),
          if (_sondage) ...[
            if (!_fige) ...[
              TitrePartie(tr('Réponses proposées')),
              for (final (i, r) in _reponses.indexed)
                Row(key: ObjectKey(r), crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Expanded(child: Champ(tr('Réponse {n}', {'n': i + 1}), controle: r, max: 160, capitales: TextCapitalization.sentences, change: redessiner)),
                  if (_reponses.length > 2)
                    BoutonIcone('x', libelle: tr('Retirer : {x}', {'x': tr('Réponse {n}', {'n': i + 1})}), couleur: c.ink3, action: () {
                      setState(() => _reponses.remove(r));
                      WidgetsBinding.instance.addPostFrameCallback((_) => r.dispose());
                    }),
                ]),
              if (f['reponses'] != null) Alerte(f['reponses']!, ton: Ton.erreur),
              if (_reponses.length < 6) Bouton(tr('Ajouter une réponse'), icone: 'plus', petit: true, genre: Genre.secondaire, action: () => setState(() => _reponses.add(TextEditingController()))),
              Coche(tr('Plusieurs réponses possibles'), valeur: _multiple, change: (v) => setState(() => _multiple = v)),
            ],
            ChampMoment(tr('Clôture du sondage'), valeur: _cloture, facultatif: true, erreur: f['cloture'], change: (d) => setState(() => _cloture = d)),
          ],
          Champ(_sondage ? tr('Présentation') : tr('Texte'), controle: _corps, facultatif: _sondage, lignes: _sondage ? 3 : 8, max: 20000, erreur: f['corps'], aide: tr('Un paragraphe par ligne.'), capitales: TextCapitalization.sentences, change: redessiner),
          if (_categorie == 'evenements') ...[
            ChampDate(tr('Date de l’événement (facultatif)'), valeur: _jour, min: DateTime(auj.year - 1), max: DateTime(auj.year + 3, 12, 31), initiale: auj, change: (v) => setState(() => _jour = v)),
            if (_jour.isNotEmpty) Bouton(tr('Sans date'), genre: Genre.discret, petit: true, action: () => setState(() => _jour = '')),
            Champ(tr('Lieu'), controle: _lieu, facultatif: true, max: 200, capitales: TextCapitalization.sentences),
          ],
          TitrePartie(tr('Image de couverture')),
          if (_image != null) ClipRRect(borderRadius: rayon, child: AspectRatio(aspectRatio: 16 / 9, child: Image.memory(_image!.octets, cacheWidth: 800, fit: BoxFit.cover, semanticLabel: tr('Image de couverture')))) else if (garde) ClipRRect(borderRadius: rayon, child: AspectRatio(aspectRatio: 16 / 9, child: ImageServeur('/news/${n.id}/cover/', defaut: ColoredBox(color: c.wash)))),
          Rangee(icone: 'image', titre: _image != null || garde ? tr('Changer l’image') : tr('Photographier ou choisir une image'), detail: tr('Facultatif · image'), action: _choisirImage),
          if (_image != null || garde)
            Bouton(tr('Retirer l’image'), genre: Genre.discret, petit: true, action: () => setState(() {
                  _sansImage = n?.couverture ?? false;
                  _image = null;
                })),
          if (redige(u, 'coord.news.feature')) Coche(tr('Mettre à la une'), valeur: _une, change: (v) => setState(() => _une = v)),
        ]);
  }
}
