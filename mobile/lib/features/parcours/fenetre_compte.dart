import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/apparence.dart';
import '../../core/economie.dart';
import '../../core/langue.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../../core/config.dart';
import '../../core/telephone.dart';
import '../../app/routes.dart';
import '../messages/file_envoi.dart';
import '../moderation/moderation.dart';
import '../scanner/sans_reseau.dart';
import 'ecran_suppression.dart';

/// Ouvre la fenêtre du compte : identité, langue, déconnexion.
void ouvrirCompte(BuildContext context) => showModalBottomSheet<void>(context: context, isScrollControlled: true, useSafeArea: true, builder: (_) => const _Compte());

class _Compte extends ConsumerStatefulWidget {
  const _Compte();
  @override
  ConsumerState<_Compte> createState() => _CompteState();
}

class _CompteState extends ConsumerState<_Compte> {
  bool _confirmer = false;

  Future<void> _deconnecter() async {
    // La fenêtre se ferme d'abord : après la déconnexion, le retour retirerait l'écran de bienvenue.
    final session = ref.read(sessionProvider.notifier);
    Navigator.pop(context);
    await session.deconnecter();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, u = ref.watch(moiProvider), langue = ref.watch(langueProvider);
    if (u == null) return const SizedBox.shrink();
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, spacing: 20, children: [
          Row(children: [
            Expanded(child: Semantics(header: true, child: Text(tr('Mon compte'), style: Textes.title.copyWith(color: c.ink)))),
            BoutonIcone('x', libelle: tr('Fermer'), action: () => Navigator.pop(context)),
          ]),
          Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
            Text([u.prenom, u.nom, u.postnom].where((x) => x.isNotEmpty).join(' '), style: Textes.subtitle.copyWith(color: c.ink)),
            Text(u.email, textDirection: TextDirection.ltr, style: context.corps.copyWith(color: c.ink2)),
            if ((u.matricule ?? '').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: PastilleMatricule(u.matricule!, mention: u.mention)),
          ]),
          if (u.etudiant || u.profilComplet)
            for (final (icone, nom, lieu) in [('pen', tr('Modifier mon profil'), R.profil), ('lock', u.aUnMotDePasse ? tr('Changer le mot de passe') : tr('Définir un mot de passe'), R.changerMotDePasse)])
              Rangee(icone: icone, titre: nom, action: () {
                final routeur = GoRouter.of(context);
                Navigator.pop(context);
                routeur.push<void>(lieu);
              }),
          Rangee(icone: 'shield', titre: tr('Personnes bloquées'), action: () {
            final nav = Navigator.of(context);
            nav.pop();
            nav.push(MaterialPageRoute<void>(builder: (_) => const EcranBloques()));
          }),
          ChoixSegments(
              libelle: tr('Langue'),
              options: langues,
              valeur: langue,
              change: (l) {
                final n = ref.read(langueProvider.notifier);
                Navigator.pop(context);
                n.choisir(l);
              }),
          ChoixSegments(
              libelle: tr('Apparence'),
              colonnes: 3,
              options: {'system': tr('Automatique'), 'light': tr('Claire'), 'dark': tr('Sombre')},
              valeur: ref.watch(apparenceProvider).name,
              change: (v) => ref.read(apparenceProvider.notifier).choisir(ThemeMode.values.byName(v))),
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 4, children: [
            Coche(tr('Économie de données'), valeur: ref.watch(economieProvider), change: (v) => ref.read(economieProvider.notifier).choisir(v)),
            Text(tr('Dans les listes, une image s’affiche seulement après avoir ouvert l’élément.'), style: Textes.caption.copyWith(color: c.ink3)),
          ]),
          if (_confirmer)
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
              Text(tr('Se déconnecter de ce téléphone ?'), style: Textes.bodyStrong.copyWith(color: c.ink)),
              if (ref.watch(entreesLocalesProvider).attente.length case final n when n > 0) Alerte(tr('{n} entrée(s) faites sans réseau et pas encore envoyée(s) seront perdues.', {'n': n}), ton: Ton.attente),
              if (ref.watch(fileMessagesProvider).value?.length case final n? when n > 0) Alerte(tr('{n} message(s) pas encore envoyé(s) seront perdus.', {'n': n}), ton: Ton.attente),
              Bouton(tr('Oui, me déconnecter'), genre: Genre.danger, action: _deconnecter),
              Bouton(tr('Annuler'), genre: Genre.discret, action: () => setState(() => _confirmer = false)),
            ])
          else
            Bouton(tr('Se déconnecter'), genre: Genre.secondaire, icone: 'logout', action: () => setState(() => _confirmer = true)),
          Wrap(alignment: WrapAlignment.center, spacing: 12, children: [
            Lien(tr('Confidentialité'), action: () => ouvrirDehors(Uri.parse('$siteUrl/confidentialite.html'))),
            Lien(tr('Supprimer mon compte'), action: () {
              final nav = Navigator.of(context);
              nav.pop();
              ouvrirSuppression(nav);
            }),
          ]),
        ]),
      ),
    );
  }
}
