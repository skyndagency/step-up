import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import 'ecran_ecrire.dart';
import 'ecran_message.dart';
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
  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    return EcranCharge<Messagerie>(
        etat: ref.watch(messagesProvider),
        titre: tr('Messages'),
        retour: widget.onglet ? null : () => context.canPop() ? context.pop() : context.go(R.accueil),
        recharger: () => ref.refresh(messagesProvider.future),
        ecart: 12,
        pied: (_) => [Bouton(tr('Écrire un message'), icone: 'pen', action: () {
              Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const EcranEcrire()));
            })],
        enfants: (b) {
          final l = b.dans(_dossier), vus = _q.text.trim().isEmpty ? l : [for (final m in l) if (m.correspond(_q.text)) m];
          return [
            Filtres(options: {Dossier.recus.name: b.nonLus == 0 ? tr('Reçus') : tr('Reçus ({n})', {'n': b.nonLus}), Dossier.envoyes.name: tr('Envoyés'), Dossier.corbeille.name: tr('Corbeille')}, valeur: _dossier.name, change: (v) => setState(() => _dossier = Dossier.values.byName(v))),
            if (l.isNotEmpty) Champ(tr('Rechercher un message'), controle: _q, indice: tr('Nom, objet ou mot'), icone: 'search', action: TextInputAction.search, change: (_) => setState(() {})),
            if (vus.isEmpty) EtatVide(icone: 'mail', titre: tr('Aucun message'), texte: l.isEmpty ? tr('Ce dossier est vide.') : tr('Aucun message ne correspond à votre recherche.')),
            for (final m in vus) _Ligne(m, _dossier, key: ValueKey(m.id)),
          ];
        });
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
