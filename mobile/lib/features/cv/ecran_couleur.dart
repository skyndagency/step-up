import 'package:material_ui/material_ui.dart';

import '../../core/langue.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';

String codeCouleur(Color c) => '#${(c.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0')}';

/// « 1F7AE0 » ou « #1f7ae0 » ; null si ce n'est pas une couleur.
Color? lireCouleur(String s) {
  final m = RegExp(r'^#?([0-9a-fA-F]{6})$').firstMatch(s.trim());
  return m == null ? null : Color(int.parse('ff${m[1]}', radix: 16));
}

/// Du texte blanc est posé sur cette couleur : il doit rester lisible. Seuil des grands textes, que respectent les couleurs proposées.
bool tropClaire(Color c) => 1.05 / (c.computeLuminance() + .05) < 3;

/// Couleur libre du CV. Se ferme avec son code, « #1f7ae0 ».
class EcranCouleur extends StatefulWidget {
  const EcranCouleur(this.depart, {super.key});
  final Color depart;
  @override
  State<EcranCouleur> createState() => _EcranCouleurState();
}

class _EcranCouleurState extends State<EcranCouleur> {
  late HSLColor _h = HSLColor.fromColor(widget.depart);
  late final _code = TextEditingController(text: codeCouleur(widget.depart));
  bool _faux = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _regler(HSLColor h) => setState(() {
        _h = h;
        _faux = false;
        _code.text = codeCouleur(h.toColor());
      });

  Widget _curseur(String nom, double v, double max, String lu, ValueChanged<double> change) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [Expanded(child: Text(nom, style: Textes.label.copyWith(color: context.c.ink2))), Text(lu, style: Textes.caption.copyWith(color: context.c.ink3))]),
        Semantics(label: nom, child: Slider(value: v, max: max, activeColor: context.c.action, inactiveColor: context.c.line, semanticFormatterCallback: (_) => lu, onChanged: change)),
      ]);

  @override
  Widget build(BuildContext context) {
    final couleur = _h.toColor(), claire = tropClaire(couleur);
    return Ecran(barre: Barre(tr('Couleur du CV'), retour: () => Navigator.pop(context)), pied: [
      Bouton(tr('Utiliser cette couleur'), icone: 'check', action: _faux || claire ? null : () => Navigator.pop(context, codeCouleur(couleur))),
    ], enfants: [
      Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(color: couleur, borderRadius: rayon),
          child: Text(tr('Votre nom sur le CV'), style: Textes.title.copyWith(color: Colors.white))),
      if (claire) Alerte(tr('Trop claire : le texte blanc du CV ne se lirait pas. Assombrissez-la.'), ton: Ton.attente),
      _curseur(tr('Teinte'), _h.hue, 360, '${_h.hue.round()}°', (v) => _regler(_h.withHue(v))),
      _curseur(tr('Intensité'), _h.saturation, 1, '${(_h.saturation * 100).round()} %', (v) => _regler(_h.withSaturation(v))),
      _curseur(tr('Luminosité'), _h.lightness, 1, '${(_h.lightness * 100).round()} %', (v) => _regler(_h.withLightness(v))),
      Champ(tr('Code de la couleur'), controle: _code, indice: '#1f7ae0', max: 7, erreur: _faux ? tr('Six chiffres ou lettres de A à F.') : null, change: (v) => setState(() {
            final x = lireCouleur(v);
            _faux = x == null;
            if (x != null) _h = HSLColor.fromColor(x);
          })),
    ]);
  }
}
