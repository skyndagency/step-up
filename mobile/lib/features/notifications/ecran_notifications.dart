import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/avis.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/site.dart';
import '../../design/theme.dart';
import '../scanner/scanner.dart';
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
      final u = ref.read(moiProvider);
      var vers = adresseDe(n.lien, u);
      // Une page que cet espace n'a pas encore s'ouvre sur le site.
      if (vers != null && vers != R.accueil && u != null && !accessible(u, vers)) vers = null;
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
        // Accès au scanner donné à l'instant : la liste déjà lue ne contient pas l'activité.
        if (vers == R.scanner) ref.invalidate(entreesProvider);
        context.push(vers);
      } else if (n.lien.startsWith('#/')) {
        await ouvrirSurSite(context, n.lien);
      }
    }

    return EcranCharge<Notifications>(
        etat: ref.watch(notificationsProvider),
        titre: tr('Notifications'),
        retour: () => context.canPop() ? context.pop() : context.go(R.accueil),
        recharger: () => ref.refresh(notificationsProvider.future),
        ecart: 8,
        longue: true, enfants: (x) => [
              const _Reglage(),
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

/// Notifications du téléphone, application fermée. Rien ne s'affiche tant que le serveur ne les propose pas.
class _Reglage extends ConsumerWidget {
  const _Reglage();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final etat = ref.watch(avisProvider), avis = ref.read(avisProvider.notifier);
    Future<void> faire(Future<void> Function() f) async {
      try {
        await f();
      } catch (e) {
        if (context.mounted) dire(context, messageErreur(e));
      }
    }

    return switch (etat) {
      EtatAvis.absent => const SizedBox.shrink(),
      EtatAvis.actif => Row(children: [
          Expanded(child: Text(tr('Ce téléphone vous prévient, même application fermée.'), style: Textes.caption.copyWith(color: context.c.ink3))),
          Lien(tr('Désactiver'), action: () => faire(avis.couper)),
        ]),
      _ => Bloc(accent: true, enfants: [
          Text(tr('Être prévenu même quand l’application est fermée'), style: Textes.subtitle.copyWith(color: context.c.ink)),
          Text(etat == EtatAvis.refuse ? tr('Votre téléphone bloque les notifications de STEP-Up. Autorisez-les dans les réglages du téléphone, puis réessayez.') : tr('Messages, rendez-vous, résultats : votre téléphone vous avertit aussitôt.'),
              style: context.corps.copyWith(color: context.c.ink2)),
          Bouton(etat == EtatAvis.refuse ? tr('Réessayer') : tr('Activer les notifications'), icone: 'bell', petit: true, action: () => faire(avis.activer)),
        ]),
    };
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
