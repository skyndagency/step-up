import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/langue.dart';
import '../../core/reference.dart';
import '../../design/composants.dart';
import '../../design/fichiers_ui.dart';
import 'champs_cv.dart';
import 'editeur.dart';

/// Une rubrique : affichage, ordre et entrées.
class EcranRubrique extends StatelessWidget {
  const EcranRubrique(this.ed, this.cle, {super.key});
  final EditeurCv ed;
  final String cle;

  void _ouvrir(BuildContext context, Json e, {bool nouvelle = false}) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => EcranEntree(ed, cle, e, nouvelle: nouvelle)));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: ed,
      builder: (context, _) {
        final r = rubriques[cle]!, s = ed.section(cle), l = ed.entrees(cle), rang = ed.sections.indexOf(s);
        return Ecran(
          ecart: 16,
          marge: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          barre: Barre(tr(r.titre), retour: () => Navigator.pop(context)),
          pied: [
            Bouton(tr(r.ajouter), icone: 'plus', action: () {
              _ouvrir(context, {'id': EditeurCv.nouvelId(), 'visible': true, for (final c in r.champs) c.cle: switch (c.type) { TypeChamp.oui => false, TypeChamp.niveau => 3, _ => '' }}, nouvelle: true);
            }),
          ],
          enfants: [
            EtatEnregistrement(ed.sauvegarde),
            if (l.isEmpty) EtatVide(icone: 'cv', titre: tr('Rien pour l’instant'), texte: tr('Une rubrique vide n’apparaît pas sur le CV.')),
            for (final e in l)
              Rangee(
                  icone: e['visible'] == false ? 'x' : 'pen',
                  titre: _texte(e, r.champs[0].cle).isEmpty ? tr('Nouvelle entrée') : _texte(e, r.champs[0].cle),
                  detail: [
                    if (r.champs[1].type == TypeChamp.niveau) '${e['level'] ?? 0}/5' else if (_texte(e, r.champs[1].cle).isNotEmpty) _texte(e, r.champs[1].cle),
                    if (e['visible'] == false) tr('Masquée'),
                  ].join(' · ').nonVide,
                  action: () => _ouvrir(context, copie(e))),
            Bloc(enfants: [
              Coche(tr('Afficher cette rubrique sur le CV'), valeur: s['visible'] != false, change: (v) => ed.modifier((_) => ed.section(cle)['visible'] = v)),
              _Ordre(monter: rang > 0 ? () => ed.deplacerSection(cle, -1) : null, descendre: rang < ed.sections.length - 1 ? () => ed.deplacerSection(cle, 1) : null),
            ]),
          ],
        );
      });
}

String _texte(Json e, String k) => '${e[k] ?? ''}'.trim();

extension on String {
  String? get nonVide => isEmpty ? null : this;
}

class _Ordre extends StatelessWidget {
  const _Ordre({required this.monter, required this.descendre});
  final VoidCallback? monter, descendre;
  @override
  Widget build(BuildContext context) => Row(spacing: 8, children: [
        Expanded(child: Bouton(tr('Monter'), genre: Genre.secondaire, petit: true, action: monter)),
        Expanded(child: Bouton(tr('Descendre'), genre: Genre.secondaire, petit: true, action: descendre)),
      ]);
}

/// Une entrée (expérience, formation, langue…). Travaille sur une copie, posée dans le CV à chaque saisie.
class EcranEntree extends StatefulWidget {
  const EcranEntree(this.ed, this.cle, this.entree, {super.key, this.nouvelle = false});
  final EditeurCv ed;
  final String cle;
  final Json entree;
  final bool nouvelle;
  @override
  State<EcranEntree> createState() => _EcranEntreeState();
}

class _EcranEntreeState extends State<EcranEntree> {
  late final Json _e = widget.entree;
  String get _id => _e['id'] as String;

  void _poser(String k, Object? v) {
    setState(() => _e[k] = v);
    widget.ed.poserEntree(widget.cle, _e);
  }

  Future<void> _supprimer() async {
    if (entreeRemplie(_e) && !await confirmer(context, titre: tr('Supprimer cette entrée ?'), texte: tr('Elle sera retirée du CV. Pour la garder sans l’afficher, décochez plutôt « Afficher cette entrée ».'), oui: tr('Supprimer'), danger: true)) return;
    if (!mounted) return;
    Navigator.pop(context);
    widget.ed.retirerEntree(widget.cle, _id);
  }

  @override
  Widget build(BuildContext context) {
    final r = rubriques[widget.cle]!, l = widget.ed.entrees(widget.cle), rang = l.indexWhere((x) => x['id'] == _id);
    return Ecran(
      ecart: 16,
      marge: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      barre: Barre(tr(r.titre), retour: () => Navigator.pop(context)),
      pied: [Bouton(tr('Terminé'), action: () => Navigator.pop(context))],
      enfants: [
        EtatEnregistrement(widget.ed.sauvegarde),
        for (final (i, c) in r.champs.indexed)
          if (!(c.cle == 'end' && _e['current'] == true)) _champ(c, premier: i == 0),
        if (rang >= 0)
          Bloc(enfants: [
            Coche(tr('Afficher cette entrée sur le CV'), valeur: _e['visible'] != false, change: (v) => _poser('visible', v)),
            if (l.length > 1)
              _Ordre(
                monter: rang > 0 ? () => setState(() => widget.ed.deplacerEntree(widget.cle, _id, -1)) : null,
                descendre: rang < l.length - 1 ? () => setState(() => widget.ed.deplacerEntree(widget.cle, _id, 1)) : null,
              ),
            Bouton(tr('Supprimer'), genre: Genre.discret, icone: 'trash', action: () {
              _supprimer();
            }),
          ]),
      ],
    );
  }

  Widget _champ(ChampCv c, {required bool premier}) {
    final v = _texte(_e, c.cle), nom = tr(c.nom), cle = ValueKey(c.cle);
    return switch (c.type) {
      TypeChamp.texte => ChampCvTexte(nom, key: cle, valeur: v, focusInitial: premier && widget.nouvelle, change: (x) => _poser(c.cle, x)),
      TypeChamp.long => ChampCvTexte(nom, key: cle, valeur: v, lignes: 4, max: 4000, change: (x) => _poser(c.cle, x)),
      TypeChamp.lien => ChampCvTexte(nom, key: cle, valeur: v, clavier: TextInputType.url, indice: 'https://', capitales: TextCapitalization.none, change: (x) => _poser(c.cle, x)),
      TypeChamp.mois => ChampMois(nom, key: cle, valeur: v, change: (x) => _poser(c.cle, x)),
      TypeChamp.oui => Coche(nom, key: cle, valeur: _e[c.cle] == true, change: (x) => _poser(c.cle, x)),
      TypeChamp.niveau => ChoixSegments(key: cle, libelle: tr('Niveau sur 5'), colonnes: 5, options: {for (var n = 1; n <= 5; n++) '$n': '$n'}, valeur: v, change: (x) => _poser(c.cle, int.parse(x))),
      TypeChamp.langue => ChampListe(nom, key: cle, valeur: v, choix: [for (final n in niveauxLangue) Choix(n, n)], change: (x) => _poser(c.cle, x.valeur)),
    };
  }
}
