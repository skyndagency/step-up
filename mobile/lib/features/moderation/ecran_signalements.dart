import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../coordination/motif.dart';
import '../points/gestion/gestion.dart' show agir;

final signalementsProvider = FutureProvider.autoDispose.family<Json, bool>((ref, traites) async => objet(await ref.watch(apiProvider).get('/moderation/signalements/', q: {if (traites) 'statut': 'traite'})), retry: (_, _) => null);

/// Signalements reçus : retirer le contenu, suspendre le compte (super administrateur) ou classer.
class EcranSignalements extends ConsumerStatefulWidget {
  const EcranSignalements({super.key});
  @override
  ConsumerState<EcranSignalements> createState() => _EcranSignalementsState();
}

class _EcranSignalementsState extends ConsumerState<EcranSignalements> {
  bool _traites = false;

  Future<void> _decider(Json x, String action, String dit, [String? note]) async {
    await agir(context, ref, (api) => api.post('/moderation/signalements/${x['id']}/', {'action': action, 'note': ?note}),
        dit: dit, fait: (api) async => !liste(objet(await api.get('/moderation/signalements/'))['signalements']).any((y) => y['id'] == x['id']));
    ref.invalidate(signalementsProvider);
  }

  Future<void> _retirer(Json x) async {
    final m = await demanderMotif(context, titre: tr('Retirer ce contenu ?'), texte: tr('Il disparaît pour tout le monde. Son auteur reçoit votre remarque.'), modeles: [tr('Propos insultants ou menaçants.'), tr('Demande d’argent interdite sur STEP-Up.'), tr('Contenu déplacé.')], oui: tr('Retirer le contenu'), libelle: tr('Remarque envoyée à l’auteur'));
    if (m != null && mounted) await _decider(x, 'retirer', tr('Contenu retiré.'), m);
  }

  Future<void> _suspendre(Json x) async {
    final m = await demanderMotif(context, titre: tr('Suspendre {x} ?', {'x': isole(texte(x['cible']))}), texte: tr('Le contenu est retiré et la personne est déconnectée. Vous pourrez réactiver son compte dans « Utilisateurs ».'), modeles: const [], oui: tr('Suspendre le compte'), libelle: tr('Remarque'), facultatif: true);
    if (m != null && mounted) await _decider(x, 'suspendre', tr('Compte suspendu.'), m);
  }

  Future<void> _classer(Json x) async {
    final m = await demanderMotif(context, titre: tr('Classer sans suite ?'), texte: tr('Le contenu reste visible. La personne qui a signalé est prévenue.'), modeles: const [], oui: tr('Classer'), libelle: tr('Remarque'), facultatif: true, danger: false);
    if (m != null && mounted) await _decider(x, 'classer', tr('Signalement classé.'), m);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    return EcranCharge<Json>(
        etat: ref.watch(signalementsProvider(_traites)),
        titre: tr('Signalements'),
        ecart: 12,
        onglets: BandeOnglets(options: {'a': tr('À traiter'), 'b': tr('Traités')}, valeur: _traites ? 'b' : 'a', change: (v) => setState(() => _traites = v == 'b')),
        retour: () => context.canPop() ? context.pop() : context.go(R.coord),
        recharger: () => ref.refresh(signalementsProvider(_traites).future),
        enfants: (d) {
          final c = context.c, l = liste(d['signalements']);
          return [
            if (l.isEmpty) EtatVide(icone: 'shield', ton: Ton.ok, titre: _traites ? tr('Aucun signalement traité') : tr('Aucun signalement à traiter'), texte: tr('Les messages, commentaires et communiqués signalés s’affichent ici.')),
            for (final x in l)
              Bloc(key: ValueKey(x['id']), enfants: [
                Wrap(spacing: 8, runSpacing: 4, children: [
                  Etiquette(tr(texte(x['motif_label'])), ton: x['motif'] == 'danger' ? Ton.erreur : Ton.attente),
                  if (_traites) Etiquette(tr(texte(x['statut_label'])), ton: x['statut'] == 'classe' ? Ton.info : Ton.ok),
                ]),
                Text(isole(texte(x['cible'])), style: Textes.subtitle.copyWith(color: c.ink)),
                Text([tr(texte(x['type_label'])), tr(texte(x['cible_role'])), sens(texte(x['cible_matricule']))].where((s) => s.isNotEmpty).join(' · '), style: Textes.caption.copyWith(color: c.ink3)),
                if (texte(x['extrait']).isNotEmpty)
                  Container(width: double.infinity, padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: c.wash, borderRadius: rayon), child: Text(texte(x['extrait']), style: context.corps.copyWith(color: c.ink))),
                Recu([
                  (tr('Signalé par'), isole(texte(x['auteur']))),
                  (tr('Le'), moment(x['cree_le'])),
                  if (nombre(x['recus']) > 1) (tr('Signalements reçus par cette personne'), '${x['recus']}'),
                  if (texte(x['detail']).isNotEmpty) (tr('Précisions'), isole(texte(x['detail']))),
                  if (_traites && texte(x['traite_par']).isNotEmpty) (tr('Traité par'), isole(texte(x['traite_par']))),
                  if (_traites && texte(x['note']).isNotEmpty) (tr('Remarque'), isole(texte(x['note']))),
                ]),
                if (x['traitable'] == true) ...[
                  Bouton(tr('Retirer le contenu'), petit: true, genre: Genre.danger, icone: 'trash', action: () => _retirer(x)),
                  if (x['suspendable'] == true) Bouton(tr('Suspendre le compte'), petit: true, genre: Genre.secondaire, icone: 'lock', action: () => _suspendre(x)),
                  Bouton(tr('Classer sans suite'), petit: true, genre: Genre.discret, action: () => _classer(x)),
                ],
              ]),
          ];
        });
  }
}
