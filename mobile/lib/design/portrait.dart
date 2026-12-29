import 'package:material_ui/material_ui.dart';

import '../core/langue.dart';
import '../core/lecture.dart';
import 'composants.dart';
import 'fichier_serveur.dart';
import 'jetons.dart';
import 'theme.dart';

/// Portrait rond : photo du serveur, initiales à défaut, point vert si la personne est en ligne.
class Portrait extends StatelessWidget {
  const Portrait(this.chemin, {super.key, required this.nom, this.taille = 88, this.enLigne = false, this.accent = false});
  final String chemin, nom;
  final double taille;
  final bool enLigne, accent;

  @override
  Widget build(BuildContext context) {
    final c = context.c, initiales = nom.split(RegExp(r'\s+')).where((s) => s.isNotEmpty).map((s) => s[0]).take(2).join().toUpperCase();
    final vide = ColoredBox(color: c.wash, child: Center(child: nom.isEmpty ? Icone('user', taille: taille * .4, couleur: c.ink3) : Text(initiales, textScaler: TextScaler.noScaling, style: Textes.title.copyWith(fontSize: taille * .32, height: 1, color: c.action))));
    return Semantics(
        label: enLigne ? tr('En ligne') : null,
        child: SizedBox.square(
            dimension: taille,
            child: Stack(fit: StackFit.expand, children: [
              Container(
                  padding: EdgeInsets.all(taille < 60 ? 2 : 4),
                  decoration: BoxDecoration(shape: BoxShape.circle, color: c.surface, border: Border.all(color: accent ? c.brandIndigo : c.lineStrong, width: taille < 60 ? 1 : 2)),
                  child: ClipOval(child: ExcludeSemantics(child: chemin.isEmpty ? vide : ImageServeur(chemin, defaut: vide, largeur: (taille * 3).round(), cadrage: const Alignment(0, -.5))))),
              if (enLigne) Align(alignment: const Alignment(.82, .82), child: Container(width: taille * .16 + 4, height: taille * .16 + 4, decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFF1FAE6D), border: Border.all(color: c.surface, width: 2)))),
            ])));
  }
}

/// Une personne présentée : portrait, fonction, nom, matricule, puis les moyens de la joindre.
class Visage extends StatelessWidget {
  const Visage({super.key, required this.photo, required this.nom, required this.fonction, this.matricule = '', this.taille = 92, this.enLigne = false, this.accent = false, this.actions = const []});
  final String photo, nom, fonction, matricule;
  final double taille;
  final bool enLigne, accent;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(spacing: 4, children: [
      Portrait(photo, nom: nom, taille: taille, enLigne: enLigne, accent: accent),
      const SizedBox(height: 4),
      Text(fonction, textAlign: TextAlign.center, style: Textes.caption.copyWith(color: c.action)),
      if (nom.isNotEmpty) Text(isole(nom), textAlign: TextAlign.center, style: Textes.bodyStrong.copyWith(color: c.ink)),
      if (matricule.isNotEmpty) FittedBox(fit: BoxFit.scaleDown, child: Text(matricule, textDirection: TextDirection.ltr, style: Textes.matricule.copyWith(fontSize: 12, height: 16 / 12, color: c.ink2))),
      ...actions,
    ]);
  }
}
