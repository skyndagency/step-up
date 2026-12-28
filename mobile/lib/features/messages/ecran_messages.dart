import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import 'ecran_ecrire.dart';
import 'ecran_message.dart';
import 'file_envoi.dart';
import 'messages.dart';

/// Messagerie : reçus, envoyés, corbeille.
class EcranMessages extends ConsumerStatefulWidget {
  const EcranMessages({super.key, this.onglet = false});

  /// Vrai dans la barre du bas de la Coordination : pas de flèche de retour.
  final bool onglet;
  @override
  ConsumerState<EcranMessages> createState() => _EcranMessagesState();
}

class _EcranMessagesState extends ConsumerState<EcranMessages> {
  final _q = TextEditingController();
  var _dossier = Dossier.recus;
  String _filtre = 'tous';
  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final nonLus = ref.watch(messagesProvider).value?.nonLus ?? 0;
    return EcranCharge<Messagerie>(
        onglets: BandeOnglets(options: {Dossier.recus.name: nonLus == 0 ? tr('Reçus') : tr('Reçus ({n})', {'n': nonLus}), Dossier.envoyes.name: tr('Envoyés'), Dossier.corbeille.name: tr('Corbeille')}, valeur: _dossier.name, change: (v) => setState(() => _dossier = Dossier.values.byName(v))),
        etat: ref.watch(messagesProvider),
        titre: tr('Messages'),
        retour: widget.onglet ? null : () => context.canPop() ? context.pop() : context.go(R.accueil),
        recharger: () => ref.refresh(messagesProvider.future),
        ecart: 12,
        pied: (_) => [Bouton(tr('Écrire un message'), icone: 'pen', action: () {
              Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const EcranEcrire()));
            })],
        longue: true, enfants: (b) {
          final l = b.dans(_dossier), envoyes = _dossier == Dossier.envoyes, staff = const {'coordination', 'superadmin'}.contains(ref.watch(moiProvider)?.role);
          bool passe(Courrier m) => envoyes || switch (_filtre) { 'nonlus' => !m.lu, 'personnes' => !m.automatique, 'auto' => m.automatique, _ => true };
          final vus = [for (final m in l) if (passe(m) && m.correspond(_q.text)) m];
          return [
            for (final m in ref.watch(fileMessagesProvider).value ?? const <EnAttente>[]) _EnFile(m, key: ValueKey(m.cle)),
            if (l.isNotEmpty) Champ(tr('Rechercher un message'), controle: _q, indice: staff ? tr('Nom, matricule, e-mail ou mot') : tr('Nom, e-mail ou mot'), icone: 'search', action: TextInputAction.search, change: (_) => setState(() {})),
            if (l.isNotEmpty && !envoyes) Filtres(options: {'tous': tr('Tous'), 'nonlus': tr('Non lus'), 'personnes': tr('Écrits par une personne'), 'auto': tr('Automatiques')}, valeur: _filtre, change: (v) => setState(() => _filtre = v)),
            if (vus.isEmpty) EtatVide(icone: 'mail', titre: tr('Aucun message'), texte: l.isEmpty ? tr('Ce dossier est vide.') : tr('Aucun message ne correspond à votre recherche.')),
            for (final m in vus) _Ligne(m, _dossier, key: ValueKey(m.id)),
          ];
        });
  }
}

/// Message pas encore parti : attend le réseau, ou a été refusé par le serveur.
class _EnFile extends ConsumerWidget {
  const _EnFile(this.m, {super.key});
  final EnAttente m;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c, file = ref.read(fileMessagesProvider.notifier), refuse = m.erreur.isNotEmpty;
    return Bloc(accent: true, enfants: [
      Align(alignment: AlignmentDirectional.centerStart, child: Etiquette(refuse ? tr('Non envoyé') : tr('En attente du réseau'), ton: refuse ? Ton.erreur : Ton.attente)),
      Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
        Text(tr('À : {x}', {'x': isole(m.destinataires)}), style: Textes.label.copyWith(color: c.ink2)),
        Text(m.sujet, style: Textes.bodyStrong.copyWith(color: c.ink)),
        Text(m.corps.replaceAll(RegExp(r'\s+'), ' '), maxLines: 2, overflow: TextOverflow.ellipsis, style: context.corps.copyWith(color: c.ink3)),
        if (refuse) Text(tr(m.erreur), style: Textes.caption.copyWith(color: c.err)),
      ]),
      Wrap(spacing: 8, runSpacing: 8, children: [
        Bouton(refuse ? tr('Réessayer') : tr('Envoyer maintenant'), petit: true, genre: Genre.secondaire, action: () async {
          await file.relancer(m);
          if (!context.mounted) return;
          final reste = ref.read(fileMessagesProvider).value?.where((x) => x.cle == m.cle).firstOrNull;
          dire(context, reste == null ? tr('Message envoyé.') : reste.erreur.isEmpty ? tr('Toujours pas de réseau : le message reste en attente.') : tr(reste.erreur));
        }),
        Bouton(tr('Supprimer'), petit: true, genre: Genre.discret, action: () async {
          if (await confirmer(context, titre: tr('Supprimer ce message ?'), texte: tr('Il n’a pas encore été envoyé. Le texte sera perdu.'), oui: tr('Supprimer'), danger: true)) await file.retirer(m.cle);
        }),
      ]),
    ]);
  }
}

class _Ligne extends StatelessWidget {
  const _Ligne(this.m, this.dossier, {super.key});
  final Courrier m;
  final Dossier dossier;
  @override
  Widget build(BuildContext context) {
    final c = context.c, qui = dossier == Dossier.envoyes ? m.destinataires : m.expediteur;
    return Semantics(
        button: true,
        label: m.lu ? null : tr('Non lu'),
        child: Material(
            color: m.lu ? c.surface : c.wash,
            shape: RoundedRectangleBorder(borderRadius: rayon, side: BorderSide(color: m.lu ? c.line : c.lineStrong)),
            child: InkWell(
                borderRadius: rayon,
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EcranMessage(m.id))),
                child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
                      Row(children: [
                        if (!m.lu) Container(margin: const EdgeInsetsDirectional.only(end: 8), width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: c.action)),
                        Expanded(child: Text(qui, maxLines: 1, overflow: TextOverflow.ellipsis, style: Textes.label.copyWith(color: c.ink2))),
                      ]),
                      Text(m.sujet.isEmpty ? tr('Sans objet') : m.sujet, style: Textes.bodyStrong.copyWith(color: c.ink)),
                      Text(m.corps.replaceAll(RegExp(r'\s+'), ' '), maxLines: 1, overflow: TextOverflow.ellipsis, style: context.corps.copyWith(color: c.ink3)),
                      Text(moment(m.date), style: Textes.caption.copyWith(color: c.ink3)),
                    ])))));
  }
}
