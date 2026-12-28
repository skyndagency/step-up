import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/langue.dart';
import 'composants.dart';

/// Partie d'écran qui vient du serveur : les filtres et la recherche placés au-dessus restent affichés pendant l'attente.
List<Widget> partie<T>(AsyncValue<T> etat, List<Widget> Function(T) enfants, {required Future<void> Function() recharger}) => etat.hasValue
    ? enfants(etat.requireValue)
    : etat.hasError && !etat.isLoading
        ? [
            Alerte(messageErreur(etat.error), ton: Ton.erreur),
            Bouton(tr('Réessayer'), genre: Genre.secondaire, petit: true, action: () async {
              try {
                await recharger();
              } catch (_) {
                // L'alerte montre déjà la panne.
              }
            }),
          ]
        : const [Squelette(hauteur: 90), Squelette(hauteur: 90), Squelette(hauteur: 90)];

/// Écran dont le contenu vient du serveur : attente, panne avec « Réessayer », puis le contenu, que l'on actualise en tirant vers le bas.
/// Une actualisation manquée garde ce qui est déjà affiché.
class EcranCharge<T> extends StatelessWidget {
  const EcranCharge({super.key, required this.etat, required this.titre, this.retour, required this.recharger, required this.enfants, this.pied, this.panne, this.ecart = 16, this.longue = false, this.onglets});

  /// Voir [Barre.onglets].
  final Widget? onglets;

  /// Voir [Ecran.longue].
  final bool longue;
  final AsyncValue<T> etat;
  final String titre;

  /// null : écran d'un onglet, sans flèche de retour.
  final VoidCallback? retour;
  final Future<void> Function() recharger;
  final List<Widget> Function(T) enfants;
  final List<Widget> Function(T)? pied;

  /// Autre issue que « Réessayer » pour certaines pannes.
  final Widget? Function(Object)? panne;
  final double ecart;

  @override
  Widget build(BuildContext context) {
    final barre = Barre(titre, retour: retour, onglets: onglets);
    if (!etat.hasValue) {
      return Scaffold(
          appBar: barre,
          body: SafeArea(
              child: etat.hasError && !etat.isLoading
                  ? EtatVide(icone: 'x', ton: Ton.erreur, titre: tr('Contenu indisponible'), texte: messageErreur(etat.error), action: panne?.call(etat.error!) ?? Bouton(tr('Réessayer'), petit: true, action: () async {
                      try {
                        await recharger();
                      } catch (_) {
                        // L'écran montre déjà la panne.
                      }
                    }))
                  : const SingleChildScrollView(padding: EdgeInsets.all(16), child: Column(spacing: 16, children: [Squelette(hauteur: 90), Squelette(hauteur: 180), Squelette(hauteur: 180)]))));
    }
    final v = etat.requireValue;
    return Ecran(
        barre: barre,
        ecart: ecart,
        longue: longue,
        rafraichir: () async {
          try {
            await recharger();
          } catch (e) {
            if (context.mounted) dire(context, messageErreur(e));
          }
        },
        enfants: enfants(v),
        pied: pied?.call(v) ?? const []);
  }
}
