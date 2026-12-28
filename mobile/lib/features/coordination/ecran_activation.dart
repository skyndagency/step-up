import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../core/telephone.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/site.dart';
import '../../design/theme.dart';
import 'coordination.dart';

/// Demande d'activation : messages des étudiants, puis réponse commune.
class EcranActivation extends ConsumerStatefulWidget {
  const EcranActivation(this.genre, this.cle, {super.key});
  final String genre, cle;
  @override
  ConsumerState<EcranActivation> createState() => _EcranActivationState();
}

class _EcranActivationState extends ConsumerState<EcranActivation> {
  static const _pas = 20;
  final _note = TextEditingController();
  bool _envoi = false;
  int _montres = _pas;
  String? _erreur;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _traiter(Demande d) async {
    if (!await confirmer(context, titre: tr('Marquer comme traitée ?'), texte: tr('Les étudiants concernés ({n}) sont prévenus aussitôt.', {'n': d.etudiants.length}), oui: tr('Marquer et prévenir')) || !mounted) return;
    final k = ProviderScope.containerOf(context, listen: false);
    setState(() {
      _envoi = true;
      _erreur = null;
    });
    try {
      final n = await traiter(ref.read(apiProvider), d, _note.text.trim());
      if (!mounted) return k.invalidate(activationsProvider);
      dire(context, tr('Demande traitée. Étudiants prévenus : {n}', {'n': n}));
      fermer(context);
      k.invalidate(activationsProvider);
    } on ErreurApi catch (e) {
      // 404 : traitée entre-temps par un autre membre ; la liste relue le montre.
      if (e.code == 404) k.invalidate(activationsProvider);
      if (mounted) {
        setState(() => _erreur = messageErreur(e));
        dire(context, messageErreur(e)); // l'alerte est en haut, le bouton en bas
      }
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final c = context.c, u = ref.watch(moiProvider), peut = u?.peut('coord.act.resolve') ?? false;
    return PopScope(
        canPop: !_envoi,
        child: AbsorbPointer(
            absorbing: _envoi,
            child: EcranCharge<Activations>(
                etat: ref.watch(activationsProvider),
                titre: tr('Demande d’activation'),
                retour: () => Navigator.maybePop(context),
                recharger: () => ref.refresh(activationsProvider.future),
                pied: (a) {
                  final d = a.trouver(widget.genre, widget.cle);
                  return [if (d != null && peut) Bouton(tr('Marquer comme traitée'), icone: 'check', action: () => _traiter(d))];
                },
                enfants: (a) {
                  final d = a.trouver(widget.genre, widget.cle);
                  if (d == null) return [EtatVide(icone: 'check', ton: Ton.ok, titre: tr('Demande déjà traitée'), texte: tr('Elle n’est plus en attente : les étudiants ont été prévenus.'))];
                  return [
                    TitreEcran(d.libelle, texte: '${natureActivation(d.genre)} · ${tr('Depuis le {d}', {'d': jour(d.depuis)})}'),
                    if (_erreur != null) Alerte(_erreur!, ton: Ton.erreur),
                    Alerte(switch (d.genre) {
                      'universite' => tr('Inscrivez l’établissement sur STEP-Up, puis marquez la demande comme traitée.'),
                      'stage' => tr('Attribuez un représentant au Département des stages, puis marquez la demande comme traitée.'),
                      _ => tr('Désignez le CP de cette promotion, puis marquez la demande comme traitée.'),
                    }),
                    if (d.genre == 'auditoire' && (u?.peut('coord.aud.chefs') ?? false)) Bouton(tr('Désigner le CP'), genre: Genre.secondaire, icone: 'users', action: () => context.push(R.auditoiresGestion)),
                    if (d.genre != 'auditoire' && u?.role == 'superadmin') Bouton(tr('Créer le compte de l’établissement'), genre: Genre.secondaire, icone: 'ext', action: () => ouvrirSurSite(context, '#/admin/utilisateurs?create=universite&org=${Uri.encodeQueryComponent(d.universite)}')),
                    if (peut) Champ(tr('Message aux étudiants'), controle: _note, facultatif: true, lignes: 2, max: 400, capitales: TextCapitalization.sentences, indice: d.genre == 'auditoire' ? tr('Votre CP est désigné : rejoignez votre auditoire.') : tr('Votre établissement est inscrit : demandez votre stage.')),
                    TitrePartie(tr('Étudiants ({n})', {'n': d.etudiants.length})),
                    for (final s in d.etudiants.take(_montres))
                      Bloc(ecart: 4, marge: const EdgeInsets.all(12), enfants: [
                        Text(texte(s['name']).isEmpty ? texte(s['email']) : texte(s['name']), style: Textes.bodyStrong.copyWith(color: c.ink)),
                        if (texte(s['matricule']).isNotEmpty) Text(texte(s['matricule']), textAlign: TextAlign.start, style: Textes.matricule.copyWith(fontSize: 13, letterSpacing: .3, color: c.ink2)),
                        Text(texte(s['email']), style: Textes.caption.copyWith(color: c.ink3)),
                        if (texte(s['message']).isNotEmpty) Text(tr('« {x} »', {'x': isole(texte(s['message']))}), style: context.corps.copyWith(color: c.ink2)),
                        Text(moment(s['at']), style: Textes.caption.copyWith(color: c.ink3)),
                        if (texte(s['telephone']).isNotEmpty)
                          Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: Lien(tr('Appeler le {x}', {'x': sens(telephone(texte(s['telephone'])))}), action: () async {
                                if (!await ouvrirDehors(appel(texte(s['telephone']))) && context.mounted) dire(context, tr('Appel impossible depuis cet appareil.'));
                              })),
                      ]),
                    if (d.etudiants.length > _montres) Bouton(tr('Afficher la suite'), genre: Genre.secondaire, action: () => setState(() => _montres += _pas)),
                  ];
                })));
  }
}
