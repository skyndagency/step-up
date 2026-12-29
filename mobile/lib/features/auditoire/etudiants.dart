import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/portrait.dart';
import '../../design/theme.dart';
import 'auditoire.dart';

/// Tous les étudiants de l'auditoire, pour le CP et son adjoint : nom, matricule, en ligne ou non.
class EcranEtudiants extends ConsumerStatefulWidget {
  const EcranEtudiants({super.key});
  @override
  ConsumerState<EcranEtudiants> createState() => _EcranEtudiantsState();
}

class _EcranEtudiantsState extends ConsumerState<EcranEtudiants> {
  final _q = TextEditingController();
  final _occupes = <Object?>{};
  String _vue = 'tous';
  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _faire(Object? id, String chemin, String fait) async {
    if (!_occupes.add(id)) return;
    setState(() {});
    try {
      await ref.read(apiProvider).post(chemin, const <String, dynamic>{});
      if (mounted) dire(context, fait);
    } catch (e) {
      if (mounted) dire(context, messageErreur(e));
    }
    if (!mounted) return;
    ref.invalidate(auditoireProvider);
    try {
      await ref.refresh(gestionProvider.future).then<void>((_) {});
    } catch (_) {
      // L'écran montre déjà la panne.
    }
    if (mounted) setState(() => _occupes.remove(id));
  }

  @override
  Widget build(BuildContext context) => EcranCharge<Gestion>(
      etat: ref.watch(gestionProvider),
      titre: tr('Liste des étudiants'),
      retour: () => Navigator.pop(context),
      recharger: () => ref.refresh(gestionProvider.future),
      ecart: 8,
      longue: true,
      enfants: (g) {
        final c = context.c, ligne = g.membres.where((m) => m['online'] == true).length, adjoint = g.membres.any((m) => roleDe(m) == Role.adjoint);
        final l = [for (final m in g.membres) if ((_vue == 'tous' || (m['online'] == true) == (_vue == 'oui')) && trouve(_q.text, [texte(m['name'])], [texte(m['matricule'])])) m]..sort((a, b) => texte(a['name']).compareTo(texte(b['name'])));
        return [
          ChoixSegments(colonnes: 3, options: {'tous': tr('Tous ({n})', {'n': g.membres.length}), 'oui': tr('En ligne ({n})', {'n': ligne}), 'non': tr('Hors ligne ({n})', {'n': g.membres.length - ligne})}, valeur: _vue, change: (v) => setState(() => _vue = v)),
          Champ(tr('Rechercher un étudiant'), controle: _q, indice: tr('Nom ou matricule'), icone: 'search', action: TextInputAction.search, change: (_) => setState(() {})),
          if (l.isEmpty) EtatVide(icone: 'users', titre: tr('Aucun résultat'), texte: tr('Aucun étudiant ne correspond.')),
          for (final (i, m) in l.indexed)
            Bloc(key: ValueKey(m['id']), ecart: 4, marge: EdgeInsets.fromLTRB(12, 12, 12, g.role == Role.chef && roleDe(m) != Role.chef ? 0 : 12), enfants: [
              Row(spacing: 12, children: [
                SizedBox(width: 22, child: Text('${i + 1}', textAlign: TextAlign.end, style: Textes.caption.copyWith(color: c.ink3))),
                Portrait(texte(m['photo']), nom: texte(m['name']), taille: 44, enLigne: m['online'] == true),
                Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(isole(texte(m['name'])), style: Textes.bodyStrong.copyWith(color: c.ink)),
                  FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: Text(sens(texte(m['matricule'])), maxLines: 1, style: Textes.matricule.copyWith(fontSize: 12, height: 16 / 12, color: c.ink2))),
                  Text(m['online'] == true ? tr('En ligne') : texte(m['last_seen']).isEmpty ? tr('Jamais connecté') : tr('Vu le {x}', {'x': moment(m['last_seen'])}), style: Textes.caption.copyWith(color: m['online'] == true ? c.ok : c.ink3)),
                ])),
                if (roleDe(m) != Role.membre) Etiquette(roleDe(m) == Role.chef ? tr('CP') : tr('CP adjoint')),
              ]),
              if (g.role == Role.chef && roleDe(m) != Role.chef)
                Wrap(spacing: 16, children: [
                  if (!adjoint || roleDe(m) == Role.adjoint) Lien(roleDe(m) == Role.adjoint ? tr('Retirer le rôle d’adjoint') : tr('Nommer adjoint'), action: _occupes.contains(m['id']) ? null : () => _faire(m['id'], '/auditoires/members/${m['id']}/adjoint/', tr('Rôle mis à jour.'))),
                  Lien(tr('Retirer'), action: _occupes.contains(m['id'])
                      ? null
                      : () async {
                          if (await confirmer(context, titre: tr('Retirer ce membre ?'), texte: tr('{x} n’aura plus accès à l’auditoire.', {'x': isole(texte(m['name']))}), oui: tr('Retirer'), danger: true)) await _faire(m['id'], '/auditoires/members/${m['id']}/remove/', tr('Membre retiré.'));
                        }),
                ]),
            ]),
          Text(tr('« En ligne » : la personne a utilisé STEP-Up il y a moins de cinq minutes.'), textAlign: TextAlign.center, style: Textes.caption.copyWith(color: c.ink3)),
        ];
      });
}
