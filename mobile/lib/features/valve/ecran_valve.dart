import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/fichier_serveur.dart';
import '../activites/activites.dart';
import '../activites/carte_activite.dart';
import 'valve.dart';

/// e-Valve : avis de la Coordination et de l'établissement.
class EcranValve extends ConsumerStatefulWidget {
  const EcranValve({super.key});
  @override
  ConsumerState<EcranValve> createState() => _EcranValveState();
}

class _EcranValveState extends ConsumerState<EcranValve> {
  bool _etablissement = false;

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    // La Coordination n'a ni établissement ni auditoire : elle voit les avis de STEP-Up.
    final etudiant = !(ref.watch(moiProvider)?.coordination ?? false), lieu = _etablissement ? Lieu.universite : Lieu.publique;
    return EcranCharge<List<Avis>>(
        etat: ref.watch(valveProvider),
        titre: tr('e-Valve'),
        retour: () => context.canPop() ? context.pop() : context.go(R.accueil),
        recharger: () {
          ref.invalidate(diffusionProvider(lieu));
          return ref.refresh(valveProvider.future);
        },
        enfants: (tous) {
          final vus = [for (final a in tous) if (a.etablissement == _etablissement) a];
          String onglet(String t, bool e) {
            final n = tous.where((a) => a.etablissement == e && !a.lu).length;
            return n == 0 ? t : '$t ($n)';
          }

          return [
            if (etudiant) ChoixSegments(options: {'p': onglet(tr('STEP-Up'), false), 'e': onglet(tr('Mon établissement'), true)}, valeur: _etablissement ? 'e' : 'p', change: (v) => setState(() => _etablissement = v == 'e')),
            if (etudiant) Rangee(icone: 'users', titre: tr('Mon auditoire'), detail: tr('Les communiqués de votre promotion'), action: () => context.push(R.auditoire)),
            BandeActivites(lieu),
            if (vus.isEmpty) EtatVide(icone: 'board', titre: tr('Aucun avis pour le moment'), texte: _etablissement ? tr('Les avis de votre établissement s’affichent ici.') : tr('Les avis officiels de la Coordination s’affichent ici.')),
            for (final a in vus) _Carte(a, key: ValueKey(a.id)),
          ];
        });
  }
}

class _Carte extends ConsumerWidget {
  const _Carte(this.a, {super.key});
  final Avis a;
  @override
  Widget build(BuildContext context, WidgetRef ref) => CarteFichier(
      titre: a.titre,
      texte: a.description,
      detail: [if (a.auteur.isNotEmpty) a.auteur, jour(lireDate(a.date)), poids(a.taille)].join(' · '),
      pdf: a.pdf,
      nouveau: !a.lu,
      epingle: a.epingle,
      miniature: a.pdf ? null : '${a.chemin}?thumb=1',
      ouvrir: () async {
        await ouvrirFichier(context, ref, chemin: a.chemin, titre: a.titre, nom: a.nom, pdf: a.pdf);
        // L'ouverture marque l'avis comme lu.
        if (context.mounted) ref.invalidate(valveProvider);
      });
}
