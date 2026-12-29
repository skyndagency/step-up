import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/envoi.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../points/gestion/gestion.dart' show agir;

/// Contenus que l'on peut signaler ; les noms sont ceux du serveur.
enum Contenu { message, commentaire, communique, staff }

Map<String, String> motifsSignalement() => {
      'harcelement': tr('Harcèlement ou menace'),
      'haine': tr('Propos haineux ou insultes'),
      'sexuel': tr('Contenu sexuel'),
      'arnaque': tr('Arnaque ou demande d’argent'),
      'usurpation': tr('Usurpation d’identité'),
      'danger': tr('Personne en danger'),
      'autre': tr('Autre raison'),
    };

/// Ouvre le signalement d'un contenu. Vrai : son auteur vient d'être bloqué, l'écran doit se relire.
Future<bool> signaler(BuildContext context, Contenu type, int id, {String auteur = '', bool blocable = true}) async =>
    await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => EcranSignaler(type, id, auteur: auteur, blocable: blocable))) ?? false;

/// Bloque l'auteur d'un contenu, après confirmation. Vrai : c'est fait.
Future<bool> bloquer(BuildContext context, WidgetRef ref, Contenu type, int id, String auteur) async {
  if (!await confirmer(context,
      titre: auteur.isEmpty ? tr('Bloquer cette personne ?') : tr('Bloquer {x} ?', {'x': isole(auteur)}), texte: tr('Elle ne pourra plus vous écrire et vous ne verrez plus ses commentaires. Elle n’est pas prévenue.'), oui: tr('Bloquer'), danger: true)) {
    return false;
  }
  if (!context.mounted) return false;
  return agir(context, ref, (api) => api.post('/moderation/blocages/', {'type': type.name, 'id': id}), dit: tr('Personne bloquée. Vous pouvez la débloquer dans « Mon compte ».'));
}

class EcranSignaler extends ConsumerStatefulWidget {
  const EcranSignaler(this.type, this.id, {super.key, this.auteur = '', this.blocable = true});
  final Contenu type;
  final int id;
  final String auteur;
  final bool blocable;
  @override
  ConsumerState<EcranSignaler> createState() => _EcranSignalerState();
}

class _EcranSignalerState extends ConsumerState<EcranSignaler> {
  final _detail = TextEditingController();
  String? _motif, _erreurDetail, _erreur;
  bool _bloquer = false;

  @override
  void dispose() {
    _detail.dispose();
    super.dispose();
  }

  Future<void> _envoyer() async {
    final detail = _detail.text.trim();
    setState(() {
      _erreur = _motif == null ? tr('Choisissez une raison.') : null;
      _erreurDetail = _motif == 'autre' && detail.length < 5 ? tr('Expliquez en quelques mots ce qui ne va pas.') : null;
    });
    if (_erreur != null || _erreurDetail != null) return;
    try {
      final r = objet(await ref.read(apiProvider).post('/moderation/signaler/', {'type': widget.type.name, 'id': widget.id, 'motif': _motif, 'detail': detail, 'bloquer': _bloquer}));
      if (!mounted) return;
      dire(context, r['bloque'] == true ? tr('Signalement envoyé. Cette personne est bloquée.') : tr('Signalement envoyé. L’équipe STEP-Up va l’examiner.'));
      Navigator.pop(context, r['bloque'] == true);
    } on ErreurApi catch (e) {
      // Un second envoi remplace le premier : réessayer est sans risque.
      if (mounted) setState(() => _erreur = messageEnvoi(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    return Ecran(
        barre: Barre(tr('Signaler'), retour: () => Navigator.pop(context)),
        ecart: 16,
        pied: [if (_erreur != null) Alerte(_erreur!, ton: Ton.erreur), Bouton(tr('Envoyer le signalement'), icone: 'send', action: _envoyer)],
        enfants: [
          TitreEcran(tr('Que se passe-t-il ?'), texte: tr('L’équipe STEP-Up lit seulement ce contenu, jamais vos autres messages. La personne ne saura pas que vous l’avez signalée.')),
          for (final m in motifsSignalement().entries) Rangee(icone: 'shield', titre: m.value, choisie: _motif == m.key, action: () => setState(() {
                _motif = m.key;
                _erreur = null;
              })),
          Champ(_motif == 'autre' ? tr('Expliquez') : tr('Précisions (facultatif)'), controle: _detail, lignes: 3, max: 500, capitales: TextCapitalization.sentences, erreur: _erreurDetail),
          if (widget.blocable) Coche(widget.auteur.isEmpty ? tr('Bloquer aussi cette personne') : tr('Bloquer aussi {x}', {'x': isole(widget.auteur)}), valeur: _bloquer, change: (v) => setState(() => _bloquer = v)),
          Alerte(tr('En cas de danger immédiat, contactez d’abord les secours ou un responsable de votre université.')),
        ]);
  }
}

final blocagesProvider = FutureProvider.autoDispose<List<Json>>((ref) async => liste(objet(await ref.watch(apiProvider).get('/moderation/blocages/'))['blocages']), retry: (_, _) => null);

/// Personnes bloquées, à débloquer.
class EcranBloques extends ConsumerWidget {
  const EcranBloques({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(langueProvider);
    return EcranCharge<List<Json>>(
        etat: ref.watch(blocagesProvider),
        titre: tr('Personnes bloquées'),
        retour: () => Navigator.pop(context),
        recharger: () => ref.refresh(blocagesProvider.future),
        enfants: (l) => [
              Text(tr('Elles ne peuvent pas vous écrire et vous ne voyez pas leurs commentaires.'), style: context.corps.copyWith(color: context.c.ink2)),
              if (l.isEmpty) EtatVide(icone: 'check', titre: tr('Personne n’est bloqué'), texte: tr('Pour bloquer quelqu’un, ouvrez son message ou son commentaire.')),
              for (final x in l)
                Bloc(key: ValueKey(x['id']), enfants: [
                  Text(texte(x['nom']), style: Textes.bodyStrong.copyWith(color: context.c.ink)),
                  Text(tr('Depuis le {x}', {'x': moment(x['cree_le'])}), style: Textes.caption.copyWith(color: context.c.ink3)),
                  Bouton(tr('Débloquer'), petit: true, genre: Genre.secondaire, action: () async {
                    await agir(context, ref, (api) => api.supprimer('/moderation/blocages/${x['id']}/'), dit: tr('Personne débloquée.'));
                    ref.invalidate(blocagesProvider);
                  }),
                ]),
            ]);
  }
}
