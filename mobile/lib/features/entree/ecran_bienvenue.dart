import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/langue.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';

class EcranBienvenue extends ConsumerWidget {
  const EcranBienvenue({super.key});

  Future<void> _choisirLangue(BuildContext context, WidgetRef ref) async {
    final langue = ref.read(langueProvider.notifier), actuelle = ref.read(langueProvider);
    final code = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
          child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, spacing: 8, children: [
                Semantics(header: true, child: Text(tr('Langue'), style: Textes.title.copyWith(color: ctx.c.ink))),
                for (final MapEntry(:key, :value) in langues.entries) Rangee(icone: 'globe', titre: value, choisie: key == actuelle, action: () => Navigator.pop(ctx, key)),
              ]))),
    );
    if (code != null && code != actuelle) await langue.choisir(code);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c, langue = ref.watch(langueProvider);
    // Sans renvoyer le Future de push : le bouton resterait en attente jusqu'au retour.
    void aller(String lieu) => context.push(lieu);
    final entete = SafeArea(
        bottom: false,
        minimum: const EdgeInsets.fromLTRB(24, 16, 24, 0),
        child: Row(spacing: 8, children: [
          const LogoStepUp(surMarque: true),
          Expanded(child: Text('STEP-Up', style: Textes.subtitle.copyWith(color: c.onBrand))),
          Semantics(
              button: true,
              label: '${tr('Langue')} : ${langues[langue]}',
              excludeSemantics: true,
              onTap: () => _choisirLangue(context, ref),
              child: InkWell(
                  borderRadius: rayon,
                  onTap: () => _choisirLangue(context, ref),
                  child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Row(mainAxisSize: MainAxisSize.min, spacing: 8, children: [Icone('globe', taille: 20, couleur: c.onBrand), Text(langues[langue] ?? '', style: Textes.label.copyWith(color: c.onBrand))]))))),
        ]));
    final marque = SafeArea(
        top: false,
        bottom: false,
        child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 32, 24, 32),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 16, children: [
              const LogoStepUp(taille: 120, surMarque: true),
              // Coupe la ligne après « amphi », comme sur la maquette (sans effet dans les autres langues).
              Semantics(header: true, child: Text(tr('De l’amphi à l’emploi.').replaceFirst(' à l’', '\nà l’'), style: Textes.display.copyWith(fontSize: 44, height: 46 / 44, letterSpacing: -1.1, color: c.onBrand))),
              ConstrainedBox(constraints: const BoxConstraints(maxWidth: 320), child: Text(tr('Votre premier emploi se prépare ici : stages, formations, mentorat et entreprises partenaires.'), style: Textes.bodyStrong.copyWith(color: c.onBrand))),
            ])));
    final actions = ColoredBox(
      color: c.surface,
      child: SafeArea(
          top: false,
          child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
                        Bouton(tr('Créer un compte'), action: () => aller(R.inscription)),
                        Bouton(tr('Se connecter'), genre: Genre.secondaire, action: () => aller(R.connexion)),
                        Wrap(alignment: WrapAlignment.center, spacing: 16, children: [
                          Lien(tr('Entreprise ou université'), action: () => aller(R.inscriptionOrganisation)),
                          Lien(tr('J’ai une invitation'), action: () => aller(R.invitation)),
                          Lien(tr('J’ai un code de campagne'), action: () => aller(R.rejoindreVide)),
                        ]),
                      ]))))),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: barres(context, surMarque: true),
      child: Scaffold(
        backgroundColor: c.brandIndigo,
        // Texte et boutons en bas si l'écran est assez haut ; tout défile sinon.
        body: LayoutBuilder(
            builder: (_, k) => SingleChildScrollView(
                child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: k.maxHeight),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      entete,
                      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [marque, actions]),
                    ])))),
      ),
    );
  }
}
