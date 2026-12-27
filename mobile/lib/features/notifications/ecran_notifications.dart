import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/config.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../core/telephone.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../carte/carte_face.dart';
import 'notifications.dart';

/// Notifications du compte. Toucher une notification la marque comme lue et ouvre l'écran concerné.
class EcranNotifications extends ConsumerWidget {
  const EcranNotifications({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(langueProvider);
    // Le conteneur survit à l'écran : la réponse peut arriver après sa fermeture.
    final api = ref.read(apiProvider), k = ProviderScope.containerOf(context, listen: false);

    Future<void> ouvrir(Notif n) async {
      final vers = adresseDe(n.lien);
      if (!n.lue) {
        // L'écran s'ouvre sans attendre ; une lecture non enregistrée reste simplement « non lue ».
        api.post('/notifications/read/', {'ids': [n.id]}).then<void>((_) => k.invalidate(notificationsProvider), onError: (_) {}).ignore();
      }
      if (vers == R.accueil) {
        // La nouvelle concerne le parcours : l'accueil doit la montrer.
        ref.read(sessionProvider.notifier).actualiser().ignore();
        ref.invalidate(carteProvider);
        return context.go(R.accueil);
      }
      if (vers != null) {
        context.push(vers);
      } else if (n.lien.startsWith('#/')) {
        final oui = await confirmer(context, titre: tr('Ouvrir sur le site ?'), texte: tr('Cette page se consulte pour l’instant sur stepup.oyobiso.org.'), oui: tr('Ouvrir le site'));
        if (oui && !await ouvrirDehors(Uri.parse('$siteUrl/${n.lien}')) && context.mounted) dire(context, tr('Lien impossible à ouvrir.'));
      }
    }

    return EcranCharge<Notifications>(
        etat: ref.watch(notificationsProvider),
        titre: tr('Notifications'),
        retour: () => context.canPop() ? context.pop() : context.go(R.accueil),
        recharger: () => ref.refresh(notificationsProvider.future),
        ecart: 8,
        enfants: (x) => [
              if (x.nonLues > 0)
                Bouton(tr('Tout marquer comme lu ({n})', {'n': x.nonLues}), genre: Genre.secondaire, petit: true, icone: 'check', action: () async {
                  try {
                    await api.post('/notifications/read/', {'all': true});
                    k.invalidate(notificationsProvider);
                  } catch (e) {
                    if (context.mounted) dire(context, messageErreur(e));
                  }
                }),
              if (x.toutes.isEmpty) EtatVide(icone: 'bell', titre: tr('Aucune notification'), texte: tr('Les nouvelles de votre parcours, de votre auditoire et des activités s’affichent ici.')),
              for (final n in x.toutes) _Ligne(n, key: ValueKey(n.id), action: () => ouvrir(n)),
            ]);
  }
}

class _Ligne extends StatelessWidget {
  const _Ligne(this.n, {super.key, required this.action});
  final Notif n;
  final VoidCallback action;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
        button: true,
        label: n.lue ? null : tr('Non lue'),
        child: Material(
            color: n.lue ? c.surface : c.wash,
            shape: RoundedRectangleBorder(borderRadius: rayon, side: BorderSide(color: n.lue ? c.line : c.lineStrong)),
            child: InkWell(
                borderRadius: rayon,
                onTap: action,
                child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Padding(padding: const EdgeInsets.only(top: 7), child: Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: n.lue ? Colors.transparent : c.action))),
                      const SizedBox(width: 10),
                      Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
                        Text(n.titre, style: Textes.bodyStrong.copyWith(color: c.ink)),
                        if (n.corps.isNotEmpty) Text(n.corps, style: context.corps.copyWith(color: c.ink2)),
                        Text(moment(n.date), style: Textes.caption.copyWith(color: c.ink3)),
                      ])),
                    ])))));
  }
}
