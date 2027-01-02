import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/envoi.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/fichier_serveur.dart';
import '../activites/activites.dart';
import '../activites/carte_activite.dart';
import '../rendezvous/bande_direction.dart';
import '../rendezvous/rendezvous.dart';
import 'ecran_avis_form.dart';
import 'valve.dart';

/// e-Valve : avis de la Coordination et de l'établissement.
class EcranValve extends ConsumerStatefulWidget {
  const EcranValve({super.key});
  @override
  ConsumerState<EcranValve> createState() => _EcranValveState();
}

class _EcranValveState extends ConsumerState<EcranValve> {
  /// Une université arrive sur ses propres avis.
  late bool _etablissement = ref.read(moiProvider)?.role == 'universite';

  final _q = TextEditingController();
  String _format = 'tous';
  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    // La Coordination et les entreprises n'ont ni établissement ni auditoire : elles voient les avis de STEP-Up.
    final u = ref.watch(moiProvider), etudiant = u?.etudiant ?? true, ecole = u?.role == 'universite', deux = etudiant || ecole;
    final publie = u != null && (_etablissement ? ecole && u.peut('uni.valve.publish') : u.coordination && u.peut('coord.valve.publish')), lieu = _etablissement ? Lieu.universite : Lieu.publique;
    String onglet(String t, bool e) {
      final n = (ref.watch(valveProvider).value ?? const <Avis>[]).where((a) => a.etablissement == e && !a.lu).length;
      return n == 0 ? t : '$t ($n)';
    }

    return EcranCharge<List<Avis>>(
        etat: ref.watch(valveProvider),
        titre: tr('e-Valve'),
        onglets: deux ? BandeOnglets(options: {'p': onglet(tr('STEP-Up'), false), 'e': onglet(tr('Mon établissement'), true)}, valeur: _etablissement ? 'e' : 'p', change: (v) => setState(() => _etablissement = v == 'e')) : null,
        retour: () => context.canPop() ? context.pop() : context.go(R.accueil),
        recharger: () {
          ref.invalidate(diffusionProvider(lieu));
          ref.invalidate(directionProvider);
          return ref.refresh(valveProvider.future);
        },
        longue: true, enfants: (tous) {
          ref.watch(diffusionProvider(lieu)); // la bande garde ses activités quand elle sort de l'écran
          final ici = [for (final a in tous) if (a.etablissement == _etablissement) a];
          String compte(String t, bool Function(Avis) f) => '$t (${ici.where(f).length})';
          final vus = [for (final a in ici) if ((_format == 'tous' || a.pdf == (_format == 'pdf')) && trouve(_q.text, [a.titre, a.description, a.auteur])) a];
          return [
            BandeDirection(etablissement: _etablissement),
            if (publie) Bouton(tr('Publier un avis'), icone: 'plus', action: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EcranAvisForm(etablissement: _etablissement)))),
            if (etudiant) Rangee(icone: 'users', titre: tr('Mon auditoire'), detail: tr('Les communiqués de votre promotion'), action: () => context.push(R.auditoire)),
            BandeActivites(lieu),
            if (ici.length > 3) ...[
              Champ(tr('Rechercher un avis'), controle: _q, icone: 'search', action: TextInputAction.search, change: (_) => setState(() {})),
              Filtres(options: {'tous': compte(tr('Tous'), (_) => true), 'pdf': compte(tr('PDF'), (a) => a.pdf), 'image': compte(tr('Images'), (a) => !a.pdf)}, valeur: _format, change: (v) => setState(() => _format = v)),
            ],
            if (ici.isNotEmpty && vus.isEmpty) EtatVide(icone: 'search', titre: tr('Aucun résultat'), texte: tr('Aucun avis ne correspond à votre recherche.'))
            else if (vus.isEmpty) EtatVide(icone: 'board', titre: tr('Aucun avis pour le moment'), texte: _etablissement ? (etudiant && u?.inscription != null && u!.inscription != 'validee' ? tr('Les avis de votre université s’ouvrent dès que votre inscription est validée.') : tr('Les avis de votre établissement s’affichent ici.')) : tr('Les avis officiels de la Coordination s’affichent ici.')),
            for (final (nom, l) in [
              (tr('À lire'), [for (final a in vus) if (!a.lu) a]),
              (tr('Épinglés'), [for (final a in vus) if (a.lu && a.epingle) a]),
              (tr('Autres avis'), [for (final a in vus) if (a.lu && !a.epingle) a]),
            ])
              if (l.isNotEmpty) ...[TitreGroupe(nom, l.length), for (final a in l) _Carte(a, key: ValueKey(a.id))],
          ];
        });
  }
}

class _Carte extends ConsumerStatefulWidget {
  const _Carte(this.a, {super.key});
  final Avis a;
  @override
  ConsumerState<_Carte> createState() => _CarteState();
}

class _CarteState extends ConsumerState<_Carte> with AutomaticKeepAliveClientMixin {
  bool _envoi = false;

  /// Pendant un envoi, la carte reste en place même si la liste défile.
  @override
  bool get wantKeepAlive => _envoi;

  Future<Avis?> _relu(Api api) async => (await lireAvis(api)).where((x) => x.id == widget.a.id).firstOrNull;

  Future<void> _faire(Future<void> Function(Api api) action, String dit) async {
    final k = ProviderScope.containerOf(context, listen: false), api = ref.read(apiProvider), bandeau = ScaffoldMessenger.of(context);
    setState(() => _envoi = true);
    updateKeepAlive();
    var message = dit;
    try {
      await action(api);
    } on ErreurApi catch (e) {
      message = messageErreur(e);
    }
    k.invalidate(valveProvider);
    if (mounted) {
      setState(() => _envoi = false);
      updateKeepAlive();
    }
    // La carte a pu disparaître de la liste : le message passe par l'écran.
    bandeau
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// Un serveur plus ancien inverse l'état à chaque envoi : on n'envoie que si l'état n'est pas déjà celui voulu.
  Future<void> _epingler(bool voulu) => _faire((api) async {
        Future<bool> fait() async => (await _relu(api))?.epingle == voulu;
        if (!await fait()) await envoyer(() => api.post('/valve/${widget.a.id}/', {'action': 'pin', 'value': voulu}), fait: fait);
      }, voulu ? tr('Avis épinglé en tête.') : tr('Avis désépinglé.'));

  Future<void> _retirer() async {
    if (!await confirmer(context, titre: tr('Retirer cet avis ?'), texte: tr('« {x} » et son document sont supprimés pour tout le monde. Cette action est définitive.', {'x': isole(widget.a.titre)}), oui: tr('Retirer'), danger: true) || !mounted) return;
    await _faire((api) => envoyer(() => api.supprimer('/valve/${widget.a.id}/'), fait: () async => await _relu(api) == null), tr('Avis retiré.'));
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return _carte(widget.a);
  }

  Widget _carte(Avis a) => CarteFichier(
      titre: a.titre,
      texte: a.description,
      detail: [if (a.auteur.isNotEmpty) a.auteur, jour(lireDate(a.date)), poids(a.taille), if (a.gere) tr('{n} ouverture(s)', {'n': a.telechargements})].join(' · '),
      pdf: a.pdf,
      nouveau: !a.lu,
      epingle: a.epingle,
      miniature: a.pdf ? null : '${a.chemin}?thumb=1',
      actions: [
        if (a.gere) ...[
          Lien(a.epingle ? tr('Désépingler') : tr('Épingler en tête'), action: _envoi ? null : () => _epingler(!a.epingle)),
          Lien(tr('Retirer'), action: _envoi ? null : _retirer),
        ],
      ],
      ouvrir: () async {
        await ouvrirFichier(context, ref, chemin: a.chemin, titre: a.titre, nom: a.nom, pdf: a.pdf);
        // L'ouverture marque l'avis comme lu.
        if (context.mounted) ref.invalidate(valveProvider);
      });
}
