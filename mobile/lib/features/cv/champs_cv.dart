import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/langue.dart';
import '../../core/reference.dart';
import '../../design/composants.dart';

/// Message prêt à afficher pour une erreur de l'API.
String messageErreur(Object e) => e is ErreurApi ? tr(e.message) : tr('La demande n’a pas abouti.');

/// Champ de texte relié à une valeur du CV.
class ChampCvTexte extends StatefulWidget {
  const ChampCvTexte(this.libelle, {super.key, required this.valeur, required this.change, this.lignes = 1, this.clavier, this.indice = '', this.capitales = TextCapitalization.sentences, this.max = 200, this.focusInitial = false});
  final String libelle, valeur, indice;
  final ValueChanged<String> change;
  final int lignes, max;
  final TextInputType? clavier;
  final TextCapitalization capitales;
  final bool focusInitial;
  @override
  State<ChampCvTexte> createState() => _ChampCvTexteState();
}

class _ChampCvTexteState extends State<ChampCvTexte> {
  late final _c = TextEditingController(text: widget.valeur);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Champ(widget.libelle, controle: _c, lignes: widget.lignes, clavier: widget.clavier, indice: widget.indice, capitales: widget.capitales, max: widget.max < widget.valeur.length ? widget.valeur.length : widget.max, focusInitial: widget.focusInitial, change: widget.change);
}

/// Mois et année d'une expérience : « 2025-03 », « 2025 », ou vide.
class ChampMois extends StatefulWidget {
  const ChampMois(this.libelle, {super.key, required this.valeur, required this.change});
  final String libelle, valeur;
  final ValueChanged<String> change;
  @override
  State<ChampMois> createState() => _ChampMoisState();
}

class _ChampMoisState extends State<ChampMois> {
  late String _an = widget.valeur.split('-').first, _mois = widget.valeur.contains('-') ? widget.valeur.split('-')[1] : '';

  void _poser() {
    setState(() {});
    widget.change(_an.isEmpty ? '' : _mois.isEmpty ? _an : '$_an-$_mois');
  }

  @override
  Widget build(BuildContext context) {
    final aucun = Choix('', tr('Aucun')), n = int.tryParse(_mois) ?? 0;
    String nom(int m) => DateFormat.MMMM(langueActuelle).format(DateTime(2000, m));
    return Row(crossAxisAlignment: CrossAxisAlignment.end, spacing: 8, children: [
      Expanded(
          flex: 3,
          child: ChampListe(tr('{x} : mois', {'x': widget.libelle}), valeur: n < 1 || n > 12 ? '' : nom(n), indice: tr('Mois'), choix: [aucun, for (var m = 1; m <= 12; m++) Choix('$m'.padLeft(2, '0'), nom(m))], change: (x) {
            _mois = x.valeur;
            _poser();
          })),
      Expanded(
          flex: 2,
          child: ChampListe(tr('Année'), valeur: _an, indice: tr('Année'), choix: [aucun, for (var a = DateTime.now().year + 6; a >= 1960; a--) Choix('$a', '$a')], change: (x) {
            _an = x.valeur;
            _poser();
          })),
    ]);
  }
}
