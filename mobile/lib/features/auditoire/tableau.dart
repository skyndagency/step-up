import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/langue.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../activites/activites.dart';
import '../activites/carte_activite.dart';
import 'auditoire.dart';
import 'communiques.dart';
import 'contact.dart';
import 'ecran_gestion.dart';
import 'ecran_publier.dart';
import 'staff.dart';

/// Valve de l'auditoire. Le CP et son adjoint y publient et ouvrent l'espace CP.
class Tableau extends ConsumerWidget {
  const Tableau(this.m, this.a, this.relire, {super.key});
  final MonAuditoire m;
  final Adhesion a;
  final VoidCallback relire;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c, _ = ref.watch(langueProvider);
    final demandes = a.gere ? ref.watch(gestionProvider).value?.demandes.length ?? 0 : 0;
    Future<void> ouvrir(Widget w) async {
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => w));
      if (!context.mounted) return;
      ref.invalidate(communiquesProvider);
      ref.invalidate(auditoireProvider);
    }

    Future<void> quitter() async {
      if (!await confirmer(context, titre: tr('Quitter l’auditoire ?'), texte: tr('Vous n’aurez plus accès aux communiqués de votre promotion.'), oui: tr('Quitter'), danger: true)) return;
      try {
        await ref.read(apiProvider).post('/auditoires/leave/');
      } catch (x) {
        if (context.mounted) dire(context, messageErreur(x));
      }
      if (context.mounted) relire();
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: [
      TeteAuditoire(m, a),
      if (a.gere) ...[
        Rangee(icone: 'users', titre: tr('Espace CP'), detail: demandes == 0 ? tr('Demandes, membres et QR code de l’auditoire') : tr('{n} demande(s) à valider', {'n': demandes}), action: () => ouvrir(const EcranGestion())),
        Row(spacing: 8, children: [
          Expanded(child: Bouton(tr('Post-it'), petit: true, icone: 'pen', action: () => ouvrir(const EcranPublier(postit: true)))),
          Expanded(child: Bouton(tr('Fichier'), petit: true, icone: 'plus', genre: Genre.secondaire, action: () => ouvrir(const EcranPublier(postit: false)))),
        ]),
      ],
      TableauCommuniques(a.gere),
      const BandeActivites(Lieu.auditoire),
      Rangee(icone: 'users', titre: tr('Staff du CP'), detail: a.staffNonLus > 0 ? tr('{n} message(s) non lu(s) dans le groupe', {'n': a.staffNonLus}) : a.role == Role.chef ? tr('Votre adjoint, vos responsables et leur groupe') : a.staff ? tr('Les responsables et leur groupe') : tr('L’adjoint et les responsables de la promotion'), action: () async {
        await ouvrir(const EcranStaff());
        if (context.mounted) ref.invalidate(auditoireProvider);
      }),
      if (!a.gere) Bouton(tr('Quitter l’auditoire'), genre: Genre.discret, action: quitter),
      Text(tr('Réservé aux membres de l’auditoire. La valve est vidée à la fin de l’année académique.'), textAlign: TextAlign.center, style: Textes.caption.copyWith(color: c.ink3)),
    ]);
  }
}
