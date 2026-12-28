import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/fichier_serveur.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../activites/activites.dart';
import '../activites/carte_activite.dart';
import '../moderation/moderation.dart';
import 'auditoire.dart';
import 'ecran_gestion.dart';
import 'ecran_publier.dart';

/// Valve de l'auditoire. Le CP et son adjoint y publient et ouvrent l'espace CP.
class Tableau extends ConsumerWidget {
  const Tableau(this.m, this.a, this.relire, {super.key});
  final MonAuditoire m;
  final Adhesion a;
  final VoidCallback relire;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c, e = ref.watch(communiquesProvider), l = e.value;
    final demandes = a.gere ? ref.watch(gestionProvider).value?.demandes.length ?? 0 : 0;
    Future<void> ouvrir(Widget w) async {
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => w));
      if (context.mounted) ref.invalidate(communiquesProvider);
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
      TitreEcran(a.nom, texte: a.universite),
      Recu([
        (tr('Année'), m.annee),
        (tr('Chef de promotion'), a.role == Role.chef ? tr('Vous') : a.chef),
        if (a.role == Role.adjoint) (tr('Votre rôle'), a.role.nom),
        (tr('Membres'), '${a.membres}'),
      ]),
      if (a.gere) ...[
        Rangee(icone: 'users', titre: tr('Espace CP'), detail: demandes == 0 ? tr('Demandes, membres et QR code de l’auditoire') : tr('{n} demande(s) à valider', {'n': demandes}), action: () => ouvrir(const EcranGestion())),
        Row(spacing: 8, children: [
          Expanded(child: Bouton(tr('Post-it'), petit: true, icone: 'pen', action: () => ouvrir(const EcranPublier(postit: true)))),
          Expanded(child: Bouton(tr('Fichier'), petit: true, icone: 'plus', genre: Genre.secondaire, action: () => ouvrir(const EcranPublier(postit: false)))),
        ]),
      ],
      const BandeActivites(Lieu.auditoire),
      TitrePartie(tr('Communiqués')),
      if (l == null && e.hasError) ...[
        Alerte(messageErreur(e.error), ton: Ton.erreur),
        Bouton(tr('Réessayer'), genre: Genre.secondaire, action: () => ref.invalidate(communiquesProvider)),
      ] else if (l == null)
        const Squelette(hauteur: 160)
      else if (l.tous.isEmpty)
        EtatVide(icone: 'board', titre: tr('Aucun communiqué'), texte: a.gere ? tr('Publiez un post-it ou un fichier pour votre promotion.') : tr('Les communiqués de votre CP s’affichent ici.')),
      for (final x in l?.tous ?? const <Communique>[]) x.postit ? _Postit(x, a.gere ? l!.membres : null, key: ValueKey(x.id)) : _Fichier(x, a.gere ? l!.membres : null, key: ValueKey(x.id)),
      if (!a.gere) Bouton(tr('Quitter l’auditoire'), genre: Genre.discret, action: quitter),
      Text(tr('Réservé aux membres de l’auditoire. La valve est vidée à la fin de l’année académique.'), textAlign: TextAlign.center, style: Textes.caption.copyWith(color: c.ink3)),
    ]);
  }
}

/// Couleurs des post-it du site : papier clair, encre foncée, dans les deux modes.
const couleursPostit = {'jaune': Color(0xFFFFF3B8), 'rose': Color(0xFFFFDDE6), 'vert': Color(0xFFD9F2E1), 'bleu': Color(0xFFD9E8FF), 'lilas': Color(0xFFE8E0FF)};

String _lectures(Communique x, int? membres) => membres == null || x.lectures == null ? '' : tr('lu par {a} sur {b}', {'a': x.lectures!, 'b': membres});

/// Actions du CP sur un communiqué. Une seule à la fois : « Épingler » touché deux fois s'annulerait.
class _Actions extends ConsumerStatefulWidget {
  const _Actions(this.x);
  final Communique x;
  @override
  ConsumerState<_Actions> createState() => _ActionsState();
}

class _ActionsState extends ConsumerState<_Actions> {
  bool _occupe = false;

  Future<void> _faire(Future<void> Function() f, String fait) async {
    if (_occupe) return;
    setState(() => _occupe = true);
    try {
      await f();
      if (mounted) dire(context, fait);
    } catch (e) {
      if (mounted) dire(context, messageErreur(e));
    }
    try {
      if (mounted) {
        ref.invalidate(communiquesProvider);
        await ref.read(communiquesProvider.future);
      }
    } catch (_) {
      // La liste montre déjà la panne.
    }
    if (mounted) setState(() => _occupe = false);
  }

  @override
  Widget build(BuildContext context) {
    final x = widget.x, api = ref.read(apiProvider);
    return Wrap(spacing: 16, runSpacing: 4, children: [
      Lien(x.epingle ? tr('Désépingler') : tr('Épingler'), action: _occupe ? null : () => _faire(() => api.post(x.chemin, {'action': 'pin'}), x.epingle ? tr('Communiqué désépinglé.') : tr('Communiqué épinglé en tête.'))),
      Lien(tr('Retirer'), action: _occupe ? null : () async {
        if (await confirmer(context, titre: tr('Retirer ce communiqué ?'), texte: tr('Il sera supprimé pour tous les membres.'), oui: tr('Retirer'), danger: true)) await _faire(() => api.supprimer(x.chemin), tr('Communiqué retiré.'));
      }),
    ]);
  }
}

class _Postit extends ConsumerStatefulWidget {
  const _Postit(this.x, this.membres, {super.key});
  final Communique x;

  /// Nombre de membres ; null pour un simple membre, qui ne gère pas.
  final int? membres;
  @override
  ConsumerState<_Postit> createState() => _PostitState();
}

class _PostitState extends ConsumerState<_Postit> {
  @override
  void initState() {
    super.initState();
    // Un post-it se lit en l'affichant.
    if (!widget.x.lu) ref.read(apiProvider).post(widget.x.chemin).then<void>((_) {}, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) {
    final x = widget.x, encre = Couleurs.clair.ink;
    return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: couleursPostit[x.couleur] ?? couleursPostit['jaune'], borderRadius: rayon),
        child: Theme(
            data: theme(Brightness.light),
            child: Builder(
                builder: (context) => Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
                      if (x.titre.isNotEmpty) Text(x.titre, style: Textes.subtitle.copyWith(color: encre)),
                      Text(x.contenu, style: context.corps.copyWith(color: encre)),
                      Text([if (x.epingle) tr('Épinglé'), x.auteur, moment(x.date), if (x.expire.isNotEmpty) tr('jusqu’au {x}', {'x': jour(lireDate(x.expire))}), _lectures(x, widget.membres)].where((s) => s.isNotEmpty).join(' · '), style: Textes.caption.copyWith(color: Couleurs.clair.ink2)),
                      if (widget.membres != null) _Actions(x) else _Signaler(x),
                    ]))));
  }
}

class _Fichier extends ConsumerWidget {
  const _Fichier(this.x, this.membres, {super.key});
  final Communique x;
  final int? membres;
  @override
  Widget build(BuildContext context, WidgetRef ref) => CarteFichier(
      titre: x.titre,
      texte: x.contenu,
      detail: [x.auteur, jour(lireDate(x.date)), poids(x.taille), _lectures(x, membres)].where((s) => s.isNotEmpty).join(' · '),
      pdf: x.pdf,
      nouveau: !x.lu,
      epingle: x.epingle,
      ouvrir: () async {
        await ouvrirFichier(context, ref, chemin: x.chemin, titre: x.titre, nom: x.fichier, pdf: x.pdf);
        if (context.mounted) ref.invalidate(communiquesProvider);
      },
      actions: [membres == null ? _Signaler(x) : _Actions(x)]);
}

class _Signaler extends StatelessWidget {
  const _Signaler(this.x);
  final Communique x;
  @override
  Widget build(BuildContext context) => Lien(tr('Signaler'), action: () => signaler(context, Contenu.communique, x.id, auteur: x.auteur));
}
