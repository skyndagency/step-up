import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/fichiers.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/reference.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/fichiers_ui.dart';
import '../../design/formulaire.dart';
import '../../design/jetons.dart';
import '../../design/portrait.dart';
import '../../design/theme.dart';
import 'rendezvous.dart';

const _modeles = {'Président': 1, 'Vice-président': 2, 'Coordonnateur': 1, 'Coordonnateur adjoint': 2, 'Secrétariat': 3};

/// Une personne de la direction : photo, fonction, présence dans l'e-Valve, jours et heures de réception.
class EcranPersonne extends ConsumerStatefulWidget {
  const EcranPersonne(this.j, {super.key, required this.coordination});

  /// null : nouvelle fiche.
  final Json? j;
  final bool coordination;
  @override
  ConsumerState<EcranPersonne> createState() => _EcranPersonneState();
}

class _EcranPersonneState extends ConsumerState<EcranPersonne> {
  late Json _r = {
    'nom': '', 'fonction': '', 'rang': 1, 'affiche': true, 'recoit': false, 'jours': [1, 2, 3, 4, 5], 'debut': '09:00', 'fin': '15:00', 'pause_debut': '12:00', 'pause_fin': '13:00',
    'duree': 30, 'par_creneau': 1, 'tolerance': 15, 'lieu': '', 'fermetures': <String>[], 'university': '', ...?widget.j,
  };
  late final _nom = TextEditingController(text: texte(_r['nom'])), _lieu = TextEditingController(text: texte(_r['lieu']));
  bool _envoi = false, _modifie = false;
  String? _erreur;

  bool get _nouvelle => _r['id'] == null;
  String get _photoUrl => '/rendez-vous/responsables/${_r['id']}/photo/';
  void _poser(String k, Object v) => setState(() {
        _r = {..._r, k: v};
        _modifie = true;
      });

  @override
  void dispose() {
    _nom.dispose();
    _lieu.dispose();
    super.dispose();
  }

  Future<void> _faire(Future<void> Function() f) async {
    if (_envoi) return;
    setState(() {
      _envoi = true;
      _erreur = null;
    });
    try {
      await f();
    } catch (e) {
      if (mounted) setState(() => _erreur = messageErreur(e));
    }
    if (mounted) setState(() => _envoi = false);
  }

  Future<void> _enregistrer() async {
    if (_nom.text.trim().isEmpty || texte(_r['fonction']).isEmpty) return setState(() => _erreur = tr('Écrivez le nom et la fonction.'));
    final neuve = _nouvelle;
    await _faire(() async {
      final x = await ref.read(apiProvider).post(neuve ? '/rendez-vous/responsables/' : '/rendez-vous/responsables/${_r['id']}/', {..._r, 'nom': _nom.text.trim(), 'lieu': _lieu.text.trim()}) as Json;
      ref.invalidate(directionProvider);
      if (!mounted) return;
      _modifie = false;
      if (neuve) {
        setState(() => _r = {..._r, ...x});
        return dire(context, tr('Enregistré. Ajoutez maintenant sa photo.'));
      }
      final hors = nombre(x['hors']);
      dire(context, hors > 0 ? tr('Enregistré. {n} rendez-vous déjà pris tombent hors des nouveaux horaires : déplacez-les.', {'n': hors}) : tr('Enregistré.'));
      fermer(context);
    });
  }

  Future<void> _photo() async {
    try {
      final f = await demanderFichier(context, titre: tr('Photo'), pdf: false, cote: 1000);
      if (f == null || !mounted) return;
      await _faire(() async => _nouvellePhoto(await ref.read(apiProvider).televerser(_photoUrl, f, champ: 'photo')));
    } on ErreurFichier catch (e) {
      if (mounted) setState(() => _erreur = tr(e.message));
    }
  }

  void _nouvellePhoto(Object? x) {
    ref.invalidate(directionProvider);
    if (mounted) setState(() => _r = {..._r, 'photo': texte(objet(x)['photo'])});
  }

  Future<void> _supprimer() async {
    if (!await confirmer(context, titre: tr('Retirer cette personne ?'), texte: tr('Sa fiche et sa photo sont supprimées.'), oui: tr('Retirer'), danger: true)) return;
    await _faire(() async {
      await ref.read(apiProvider).supprimer('/rendez-vous/responsables/${_r['id']}/');
      ref.invalidate(directionProvider);
      if (mounted) fermer(context);
    });
  }

  Widget _heure(String k, String nom, {bool vide = false}) => ChampListe(nom,
      valeur: texte(_r[k]),
      indice: '–',
      choix: [if (vide) Choix('', tr('Aucune')), for (var m = 360; m <= 1260; m += 15) if (_hm(m) case final h) Choix(h, h)],
      change: (x) => _poser(k, x.valeur));
  static String _hm(int m) => '${'${m ~/ 60}'.padLeft(2, '0')}:${'${m % 60}'.padLeft(2, '0')}';

  Widget _minutes(String k, String nom, List<int> l) => ChampListe(nom, valeur: '${_r[k]} min', choix: [for (final n in {...l, nombre(_r[k])}.toList()..sort()) Choix('$n', '$n min')], change: (x) => _poser(k, int.parse(x.valeur)));

  @override
  Widget build(BuildContext context) {
    final c = context.c, t = DateTime.now(), jours = [for (final x in _r['jours'] as List) x as int], fermes = [for (final x in _r['fermetures'] as List) '$x'], photo = texte(_r['photo']);
    final lundi = DateTime(2024), semaine = [for (var i = 0; i < 7; i++) DateFormat('E', langueActuelle).format(lundi.add(Duration(days: i)))];
    Widget paire(Widget a, Widget b) => Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [Expanded(child: a), Expanded(child: b)]);
    return EcranFormulaire(
        titre: _nouvelle ? tr('Ajouter une personne') : tr('Modifier la fiche'),
        modifie: () => _modifie || _nom.text.trim() != texte(_r['nom']) || _lieu.text.trim() != texte(_r['lieu']),
        envoi: _envoi,
        erreur: _erreur,
        boutons: [Bouton(tr('Enregistrer'), icone: 'check', action: _enregistrer)],
        enfants: [
          if (!_nouvelle) ...[
            Center(child: Portrait(photo, nom: _nom.text, taille: 132, accent: true)),
            Bouton(photo.isEmpty ? tr('Ajouter une photo') : tr('Changer la photo'), icone: 'image', petit: true, genre: Genre.secondaire, action: _photo),
            if (photo.isNotEmpty) Bouton(tr('Retirer la photo'), petit: true, genre: Genre.discret, action: () => _faire(() async => _nouvellePhoto(await ref.read(apiProvider).supprimer(_photoUrl)))),
          ],
          Champ(tr('Nom complet'), controle: _nom, max: 80, indice: tr('Ex. Prof. Jeanne Mbuyi'), capitales: TextCapitalization.words),
          ChampListe(tr('Fonction'), valeur: texte(_r['fonction']), libre: true, choix: [for (final m in _modeles.keys) Choix(m, m)], change: (x) {
            _poser('fonction', x.valeur);
            if (_modeles[x.valeur] case final n?) _poser('rang', n);
          }),
          ChoixSegments(libelle: tr('Place dans l’équipe'), colonnes: 1, options: {'1': tr('Président ou coordonnateur'), '2': tr('Vice-président ou adjoint'), '3': tr('Équipe')}, valeur: '${_r['rang']}', change: (v) => _poser('rang', int.parse(v))),
          if (widget.coordination && _nouvelle) ChampListe(tr('Établissement'), valeur: texte(_r['university']), indice: tr('Coordination STEP-Up'), libre: true, facultatif: true, choix: [Choix('', tr('Coordination STEP-Up')), ...?ref.watch(referenceProvider).value?.universites], change: (x) => _poser('university', x.valeur.isEmpty ? '' : x.nom)),
          Coche(tr('Visible dans l’e-Valve, avec sa photo'), valeur: _r['affiche'] == true, change: (v) => _poser('affiche', v)),
          Coche(tr('Reçoit les étudiants sur rendez-vous'), valeur: _r['recoit'] == true, change: (v) => _poser('recoit', v)),
          if (_r['recoit'] == true) ...[
            Text(tr('Jours de réception'), style: Textes.label.copyWith(color: c.ink2)),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (i, n) in semaine.indexed)
                FilterChip(
                    label: Text(n),
                    selected: jours.contains(i + 1),
                    labelStyle: Textes.label.copyWith(color: jours.contains(i + 1) ? c.action : c.ink2),
                    backgroundColor: c.surface,
                    side: BorderSide(color: jours.contains(i + 1) ? c.brandIndigo : c.lineControl),
                    selectedColor: c.wash,
                    checkmarkColor: c.action,
                    onSelected: (oui) => _poser('jours', oui ? ([...jours, i + 1]..sort()) : [for (final x in jours) if (x != i + 1) x])),
            ]),
            paire(_heure('debut', tr('De')), _heure('fin', tr('À'))),
            paire(_heure('pause_debut', tr('Pause : de'), vide: true), _heure('pause_fin', tr('Pause : à'), vide: true)),
            _minutes('duree', tr('Durée d’un rendez-vous'), const [10, 15, 20, 30, 45, 60, 90, 120]),
            _minutes('tolerance', tr('Retard accepté'), const [0, 5, 10, 15, 20, 30, 45, 60]),
            ChampNombre(tr('Étudiants reçus en même temps'), valeur: nombre(_r['par_creneau']), min: 1, max: 100, change: (v) => _poser('par_creneau', v)),
            Champ(tr('Lieu'), controle: _lieu, max: 200, indice: tr('Ex. Bâtiment A, bureau 12'), facultatif: true, capitales: TextCapitalization.sentences),
            ChampDate(tr('Fermer un jour'), valeur: '', min: DateTime(t.year, t.month, t.day), max: DateTime(t.year + 1, 12, 31), initiale: t, change: (v) => _poser('fermetures', ({...fermes, v}.toList()..sort()))),
            if (fermes.isNotEmpty) Wrap(spacing: 8, runSpacing: 8, children: [for (final f in fermes) InputChip(label: Text(jour(DateTime.tryParse(f))), labelStyle: Textes.label.copyWith(color: c.ink2), backgroundColor: c.surface, side: BorderSide(color: c.lineControl), deleteIconColor: c.ink2, deleteButtonTooltipMessage: tr('Rouvrir ce jour'), onDeleted: () => _poser('fermetures', [...fermes]..remove(f)))]),
          ],
          if (!_nouvelle) Bouton(tr('Retirer cette personne'), genre: Genre.discret, action: _supprimer),
        ]);
  }
}
