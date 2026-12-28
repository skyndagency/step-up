import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../coordination/ecran_coordination.dart' show Chiffre;
import '../points/gestion/gestion.dart' show agir, corpsTexte, gestionProvider, joint, ouvrirPage, petitTexte;
import 'ecran_utilisateurs.dart';

/// Connexions refusées, personnes en ligne et comptes à traiter.
class EcranSecurite extends ConsumerStatefulWidget {
  const EcranSecurite({super.key});
  @override
  ConsumerState<EcranSecurite> createState() => _EcranSecuriteState();
}

class _EcranSecuriteState extends ConsumerState<EcranSecurite> {
  static const _pas = 25;
  String _heures = '24', _vue = 's';
  int _montres = _pas;
  final _q = TextEditingController();
  String _genre = '';

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _couper(Json s) async {
    if (!await confirmer(context, titre: tr('Couper cette connexion ?'), texte: tr('{x} devra se reconnecter sur cet appareil.', {'x': isole(texte(s['user']))}), oui: tr('Couper'), danger: true) || !mounted) return;
    await agir(context, ref, (api) => api.post('/auth/admin/sessions/${s['sid']}/revoke/'), dit: tr('Connexion coupée'));
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final u = ref.watch(moiProvider), chemin = '/auth/admin/security/?hours=$_heures';
    return EcranCharge<Object?>(
        etat: ref.watch(gestionProvider(chemin)),
        titre: tr('Sécurité'),
        ecart: 12,
        onglets: BandeOnglets(options: {'s': tr('Connexions'), 'e': tr('Refus'), 'c': tr('Comptes')}, valeur: _vue, change: (v) => setState(() {
              _vue = v;
              _montres = _pas;
            })),
        retour: () => context.canPop() ? context.pop() : context.go(R.coord),
        recharger: () => ref.refresh(gestionProvider(chemin).future),
        enfants: (d) {
          final x = objet(d), r = objet(x['summary']), c = context.c;
          final tous = switch (_vue) { 's' => [...liste(x['sessions']).where((s) => s['online'] == true), ...liste(x['sessions']).where((s) => s['online'] != true)], 'e' => liste(x['events']), _ => liste(x['accounts']) };
          final mots = normaliser(_q.text).split(' ');
          final l = [for (final e in tous) if ((_vue != 'e' || _genre.isEmpty || (e['kind'] == 'signup_failed') == (_genre == 'i')) && mots.every(normaliser([for (final k in const ['user', 'name', 'email', 'ip', 'browser', 'os', 'reason']) texte(e[k])].join(' ')).contains)) e];
          return [
            Filtres(options: {'24': tr('24 heures'), '168': tr('7 jours'), '720': tr('30 jours')}, valeur: _heures, change: (v) => setState(() {
                  _heures = v;
                  _montres = _pas;
                })),
            for (final p in [
              [(r['online'], tr('En ligne')), (r['login_failed'], tr('Connexions refusées'))],
              [(r['locked'], tr('Comptes bloqués')), (r['pending'], tr('Comptes à valider'))],
            ])
              IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [for (final (n, nom) in p) Expanded(child: Chiffre('${nombre(n)}', nom))])),
            if (tous.isNotEmpty) Champ(tr('Rechercher'), controle: _q, icone: 'search', indice: tr('Nom, e-mail, adresse ou appareil'), action: TextInputAction.search, change: (_) => setState(() => _montres = _pas)),
            if (_vue == 'e' && tous.isNotEmpty) Filtres(options: {'': tr('Tous'), 'c': tr('Connexions'), 'i': tr('Inscriptions')}, valeur: _genre, change: (v) => setState(() => _genre = v)),
            if (tous.isEmpty) EtatVide(icone: 'shield', ton: Ton.ok, titre: tr('Rien à signaler'), texte: tr('Aucun élément sur cette période.')) else if (l.isEmpty) EtatVide(icone: 'search', titre: tr('Aucun résultat'), texte: tr('Essayez un autre mot ou un autre filtre.')),
            for (final e in l.take(_montres))
              switch (_vue) {
                's' => Bloc(key: ValueKey(e['sid']), ecart: 4, enfants: [
                    Align(alignment: AlignmentDirectional.centerStart, child: e['online'] == true ? Etiquette(tr('En ligne'), ton: Ton.ok) : Etiquette(e['ended_at'] == null ? tr('Inactif') : tr('Terminée'), ton: Ton.info)),
                    Text(texte(e['user']), style: Textes.subtitle.copyWith(color: c.ink)),
                    corpsTexte(context, joint([roles()[e['role']], texte(e['browser']), texte(e['os'])])),
                    petitTexte(context, joint([moment(e['last_seen']), sens(texte(e['ip'])), if (texte(e['end_reason']).isNotEmpty) tr(texte(e['end_reason']))])),
                    if (e['ended_at'] == null && (u?.peut('admin.sec.revoke') ?? false)) Lien(tr('Couper cette connexion'), action: () => _couper(e)),
                  ]),
                'e' => Bloc(key: ValueKey('e${e['id']}'), ecart: 4, enfants: [
                    Text(sens(texte(e['email']).isEmpty ? '—' : texte(e['email'])), style: Textes.bodyStrong.copyWith(color: c.ink)),
                    corpsTexte(context, joint([e['kind'] == 'signup_failed' ? tr('Inscription refusée') : tr('Connexion refusée'), tr(texte(e['reason']))])),
                    petitTexte(context, joint([moment(e['at']), sens(texte(e['ip'])), texte(e['browser']), texte(e['os'])])),
                  ]),
                _ => Rangee(key: ValueKey('c${e['id']}'), icone: 'user', titre: texte(e['name']), detail: joint([roles()[e['role']], if (e['locked_until'] != null && (lireDate(e['locked_until'])?.isAfter(DateTime.now()) ?? false)) tr('Bloqué') else nomStatut(texte(e['statut'])).$1, sens(texte(e['email']))]), action: (u?.peut('admin.users.view') ?? false) ? () => ouvrirPage(context, EcranFicheCompte(nombre(e['id']))) : null),
              },
            if (l.length > _montres) Bouton(tr('Afficher la suite'), genre: Genre.secondaire, action: () => setState(() => _montres += _pas)),
          ];
        });
  }
}

/// Journal des actions : les 200 dernières.
class EcranJournal extends ConsumerStatefulWidget {
  const EcranJournal({super.key});
  @override
  ConsumerState<EcranJournal> createState() => _EcranJournalState();
}

class _EcranJournalState extends ConsumerState<EcranJournal> {
  static const _chemin = '/auth/audit/', _pas = 40;
  final _q = TextEditingController();
  int _montres = _pas;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    return EcranCharge<Object?>(
        etat: ref.watch(gestionProvider(_chemin)),
        titre: tr('Journal'),
        ecart: 8,
        retour: () => context.canPop() ? context.pop() : context.go(R.coord),
        recharger: () => ref.refresh(gestionProvider(_chemin).future),
        enfants: (d) {
          final mots = normaliser(_q.text).split(' ');
          final l = [for (final x in liste(d)) if (mots.every(normaliser('${x['actor']} ${x['action']} ${x['target']} ${x['detail']}').contains)) x];
          return [
            Champ(tr('Rechercher'), controle: _q, icone: 'search', indice: tr('Auteur, action ou cible'), action: TextInputAction.search, change: (_) => setState(() => _montres = _pas)),
            petitTexte(context, tr('Les 200 dernières actions. Le journal ne se modifie pas.')),
            if (l.isEmpty) EtatVide(icone: 'book', titre: tr('Aucun résultat'), texte: tr('Essayez un autre mot ou un autre filtre.')),
            for (final x in l.take(_montres))
              Bloc(ecart: 2, enfants: [
                Text(tr(texte(x['action'])), style: Textes.bodyStrong.copyWith(color: context.c.ink)),
                if (texte(x['target']).isNotEmpty) corpsTexte(context, isole(texte(x['target']))),
                if (texte(x['detail']).isNotEmpty) corpsTexte(context, isole(texte(x['detail']))),
                petitTexte(context, joint([isole(texte(x['actor'])), moment(x['at'])])),
              ]),
            if (l.length > _montres) Bouton(tr('Afficher la suite'), genre: Genre.secondaire, action: () => setState(() => _montres += _pas)),
          ];
        });
  }
}
