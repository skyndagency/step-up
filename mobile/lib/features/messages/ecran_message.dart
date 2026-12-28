import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../moderation/moderation.dart';
import 'ecran_ecrire.dart';
import 'messages.dart';

/// Un message en entier. L'ouvrir le marque comme lu.
class EcranMessage extends ConsumerStatefulWidget {
  const EcranMessage(this.id, {super.key});
  final int id;
  @override
  ConsumerState<EcranMessage> createState() => _EcranMessageState();
}

class _EcranMessageState extends ConsumerState<EcranMessage> {
  @override
  void initState() {
    super.initState();
    final m = _lire(ref.read(messagesProvider).value);
    if (m != null && !m.lu) _marquer().ignore();
  }

  Courrier? _lire(Messagerie? b) => b?.tous.where((x) => x.id == widget.id).firstOrNull;

  Future<void> _marquer() async {
    await ref.read(apiProvider).post('/messages/${widget.id}/etat/', {'read': true});
    if (mounted) ref.invalidate(messagesProvider);
  }

  Future<void> _etat(Map<String, Object> corps, String fait) async {
    try {
      await ref.read(apiProvider).post('/messages/${widget.id}/etat/', corps);
      if (!mounted) return;
      ref.invalidate(messagesProvider);
      dire(context, fait);
      fermer(context);
    } catch (e) {
      if (mounted) dire(context, messageErreur(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final etat = ref.watch(messagesProvider), m = _lire(etat.value);
    return EcranCharge<Messagerie>(
        etat: etat,
        titre: tr('Message'),
        retour: () => Navigator.pop(context),
        recharger: () => ref.refresh(messagesProvider.future),
        pied: (_) => [
              if (m != null && !m.automatique && !m.envoye)
                Bouton(tr('Répondre'), icone: 'reply', action: () {
                  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EcranEcrire(a: {m.de: m.expediteur}, sujet: RegExp(r'^re ?:', caseSensitive: false).hasMatch(m.sujet) ? m.sujet : 'Re : ${m.sujet}')));
                }),
              if (m != null) m.jete ? Bouton(tr('Restaurer'), genre: Genre.discret, action: () => _etat({'trash': false}, tr('Message restauré.'))) : Bouton(tr('Mettre à la corbeille'), genre: Genre.discret, icone: 'trash', action: () => _etat({'trash': true}, tr('Message mis à la corbeille.'))),
            ],
        enfants: (_) {
          final c = context.c;
          if (m == null) return [EtatVide(icone: 'mail', titre: tr('Message introuvable'), texte: tr('Il a peut-être été supprimé.'))];
          return [
            TitreEcran(m.sujet.isEmpty ? tr('Sans objet') : m.sujet),
            Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
              Text([tr('De : {x}', {'x': isole(m.expediteur)}), if (m.matriculeDe(m.de).isNotEmpty) sens(m.matriculeDe(m.de))].join(' · '), style: Textes.label.copyWith(color: c.ink2)),
              Text(tr('À : {x}', {'x': isole(m.destinataires)}), style: Textes.label.copyWith(color: c.ink2)),
              Text(moment(m.date), style: Textes.caption.copyWith(color: c.ink3)),
            ]),
            SelectionArea(child: Text(m.corps, style: context.corps.copyWith(color: c.ink))),
            if (m.recu && !m.envoye && !m.automatique)
              Wrap(spacing: 20, runSpacing: 4, children: [
                Lien(tr('Signaler'), action: () => signaler(context, Contenu.message, m.id, auteur: m.expediteur)),
                Lien(tr('Bloquer'), action: () => bloquer(context, ref, Contenu.message, m.id, m.expediteur)),
              ]),
          ];
        });
  }
}
