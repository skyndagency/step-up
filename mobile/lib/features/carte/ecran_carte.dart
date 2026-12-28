import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/langue.dart';
import '../../core/modeles.dart';
import '../../core/session.dart';
import '../../design/apercu_pdf.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/lumiere.dart';
import '../../design/theme.dart';
import 'carte_face.dart';
import 'carte_pdf.dart';

/// Carte en plein écran, à présenter à l'entrée. Réservée aux cartes payées : sinon, retour à l'accueil.
class EcranCarte extends ConsumerWidget {
  const EcranCarte({super.key});

  void _pdf(BuildContext context, WidgetRef ref, CarteMembre m) {
    final api = ref.read(apiProvider);
    Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => EcranPdf(
            titre: tr('Carte de membre'),
            fichier: 'Carte de membre STEP-Up - ${m.matricule}',
            faire: () async {
              Uint8List? photo;
              var avis = '';
              try {
                photo = await octetsPhoto(api, m.photo);
              } on ErreurApi {
                avis = tr('La photo n’a pas pu être chargée : la carte est créée sans elle.');
              }
              return (octets: await cartePdf(m, photo: photo), avis: avis);
            })));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(langueProvider);
    final c = context.c, e = ref.watch(carteProvider), carte = e.value?.carte;
    void fermer() => context.canPop() ? context.pop() : context.go(R.accueil);
    final payee = carte?.payee ?? false;
    // Pendant une relecture (juste après un paiement), on attend la réponse avant de refuser l'accès.
    if (!payee && !e.isLoading && !e.hasError) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) context.go(R.accueil);
      });
    }
    return AnnotatedRegion(
      value: barres(context, surMarque: true).copyWith(systemNavigationBarColor: c.brandNight, systemNavigationBarIconBrightness: Brightness.light),
      child: Scaffold(
        backgroundColor: c.brandNight,
        body: SafeArea(
          child: Column(children: [
            Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  BoutonIcone('x', libelle: tr('Fermer'), couleur: c.onBrand, action: fermer),
                  if (payee) BoutonIcone('dl', libelle: tr('Ma carte en PDF'), couleur: c.onBrand, action: () => _pdf(context, ref, carte!)),
                ])),
            Expanded(
              child: payee
                  ? _Presentation(carte!)
                  : e.hasError && !e.isLoading
                      ? Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(mainAxisAlignment: MainAxisAlignment.center, spacing: 16, children: [
                            Text(e.error is ErreurApi ? tr((e.error! as ErreurApi).message) : tr('La demande n’a pas abouti.'), textAlign: TextAlign.center, style: Textes.bodyStrong.copyWith(color: c.onBrand)),
                            Bouton(tr('Réessayer'), petit: true, genre: Genre.secondaire, action: () => ref.invalidate(carteProvider)),
                          ]))
                      : Center(child: CircularProgressIndicator(color: c.onBrand, semanticsLabel: tr('Chargement…'))),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Luminosité au maximum tant que la carte est affichée au premier plan.
class _Presentation extends StatefulWidget {
  const _Presentation(this.carte);
  final CarteMembre carte;
  @override
  State<_Presentation> createState() => _PresentationState();
}

class _PresentationState extends State<_Presentation> with PleineLumiere {
  @override
  Widget build(BuildContext context) {
    final c = context.c, m = widget.carte;
    Text texte(String t, TextStyle s, Color x) => Text(t, textAlign: TextAlign.center, style: s.copyWith(color: x));
    return LayoutBuilder(
      builder: (_, b) => Column(children: [
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
              child: Column(children: [
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const LogoStepUp(taille: 20, surMarque: true),
                  const SizedBox(width: 8),
                  Flexible(child: texte(tr('STEP-Up · Carte de membre').toUpperCase(), Textes.overline, c.onBrand2)),
                ]),
                const SizedBox(height: 12),
                Semantics(header: true, child: texte('${nomsCarte(m)} ${m.prenom}'.trim(), Textes.titleLg, c.onBrand)),
                const SizedBox(height: 4),
                texte(m.universite, Textes.bodyStrong, c.onBrand2),
                const SizedBox(height: 20),
                CodeQr(m.matricule, taille: (b.maxWidth - 48).clamp(120, 288)),
                const SizedBox(height: 20),
                FittedBox(fit: BoxFit.scaleDown, child: Text(m.matricule, textDirection: TextDirection.ltr, style: Textes.matricule.copyWith(fontSize: 20, height: 26 / 20, color: c.onBrand))),
                const SizedBox(height: 8),
                texte(nomCohorte(m.cohorte), Textes.label, c.brandYellow),
              ]),
            ),
          ),
        ),
        if (claire)
          Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [Icone('sun', taille: 20, couleur: c.onBrand2), const SizedBox(width: 8), Flexible(child: texte(tr('Luminosité au maximum pour le scan'), Textes.label, c.onBrand2))])),
      ]),
    );
  }
}
