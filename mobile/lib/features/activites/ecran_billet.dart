import 'package:material_ui/material_ui.dart';

import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/lumiere.dart';
import '../../design/theme.dart';
import 'activites.dart';

/// Billet d'entrée en plein écran, à présenter au contrôle.
class EcranBillet extends StatefulWidget {
  const EcranBillet(this.billet, {super.key});
  final Billet billet;
  @override
  State<EcranBillet> createState() => _EcranBilletState();
}

class _EcranBilletState extends State<EcranBillet> with PleineLumiere {
  @override
  Widget build(BuildContext context) {
    final c = context.c, b = widget.billet;
    return LayoutBuilder(
        builder: (_, x) => Ecran(barre: Barre(tr('Mon billet'), retour: () => Navigator.pop(context)), ecart: 16, enfants: [
              TitreEcran(b.titre, texte: [quand(b.debut), if (b.lieu.isNotEmpty) b.lieu].join(' · ')),
              if (b.entree.isNotEmpty) Alerte(tr('Entrée validée le {x}.', {'x': moment(b.entree)}), ton: Ton.ok),
              Center(child: CodeQr(b.code, taille: (x.maxWidth - 48).clamp(120, 288))),
              Text(b.code, textAlign: TextAlign.center, textDirection: TextDirection.ltr, style: Textes.matricule.copyWith(color: c.ink)),
              Text(b.carte.isEmpty ? tr('Présentez ce QR code à l’entrée.') : tr('Présentez ce QR code à l’entrée. Votre carte de membre est aussi acceptée.'), textAlign: TextAlign.center, style: context.corps.copyWith(color: c.ink2)),
            ]));
  }
}
