import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/apercu_pdf.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../campagnes/campagnes.dart';
import '../campagnes/campagnes_gestion.dart' show Campagne, affichePdf;
import '../campagnes/ecran_presentation.dart';
import 'auditoire.dart';

/// Espace CP : demandes à valider, QR code de la campagne de 72 heures, membres.
class EcranGestion extends ConsumerStatefulWidget {
  const EcranGestion({super.key});
  @override
  ConsumerState<EcranGestion> createState() => _EcranGestionState();
}

class _EcranGestionState extends ConsumerState<EcranGestion> {
  final _q = TextEditingController();
  final _occupes = <Object?>{};
  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _relire() async {
    ref.invalidate(campagneCpProvider);
    ref.invalidate(auditoireProvider);
    ref.invalidate(gestionProvider);
    await ref.read(gestionProvider.future);
  }

  /// Une action à la fois par personne ; la liste est relue dans tous les cas.
  Future<void> _faire(Object? cle, String chemin, Json corps, String fait) async {
    if (!_occupes.add(cle)) return;
    setState(() {});
    try {
      await ref.read(apiProvider).post(chemin, corps);
      if (mounted) dire(context, fait);
    } catch (e) {
      if (mounted) dire(context, messageErreur(e));
    }
    if (!mounted) return;
    await _relire().catchError((_) {});
    if (mounted) setState(() => _occupes.remove(cle));
  }

  Future<void> _refuser(Json r) async {
    final motif = await showModalBottomSheet<String>(context: context, isScrollControlled: true, useSafeArea: true, builder: (_) => _Motif(texte(r['name'])));
    if (motif != null && mounted) await _faire('d${r['id']}', '/auditoires/requests/${r['id']}/decide/', {'accept': false, 'motif': motif}, tr('Demande refusée.'));
  }

  @override
  Widget build(BuildContext context) => EcranCharge<Gestion>(
      etat: ref.watch(gestionProvider),
      titre: tr('Espace CP'),
      retour: () => Navigator.pop(context),
      recharger: _relire,
      enfants: (g) {
        final c = context.c, q = normaliser(_q.text.trim());
        final membres = [for (final m in g.membres) if (q.isEmpty || normaliser('${m['name']} ${m['matricule']}').contains(q)) m];
        return [
          TitrePartie(g.demandes.isEmpty ? tr('Demandes à valider') : tr('Demandes à valider ({n})', {'n': g.demandes.length})),
          if (g.demandes.isEmpty) Text(tr('Aucune demande en attente.'), style: context.corps.copyWith(color: c.ink3)),
          for (final r in g.demandes)
            Bloc(key: ValueKey('d${r['id']}'), ecart: 8, accent: true, enfants: [
              Text(texte(r['name']), style: Textes.bodyStrong.copyWith(color: c.ink)),
              Text([sens(texte(r['matricule'])), jour(lireDate(r['created_at']))].where((x) => x.isNotEmpty).join(' · '), style: Textes.caption.copyWith(color: c.ink3)),
              Row(spacing: 8, children: [
                Expanded(child: Bouton(tr('Accepter'), petit: true, action: _occupes.contains('d${r['id']}') ? null : () => _faire('d${r['id']}', '/auditoires/requests/${r['id']}/decide/', {'accept': true, 'motif': ''}, tr('{x} a rejoint l’auditoire.', {'x': isole(texte(r['name']))})))),
                Expanded(child: Bouton(tr('Refuser'), petit: true, genre: Genre.secondaire, action: _occupes.contains('d${r['id']}') ? null : () => _refuser(r))),
              ]),
            ]),
          const _Campagne(),
          TitrePartie(tr('Membres ({n})', {'n': g.membres.length})),
          if (g.membres.length > 8) Champ(tr('Rechercher un membre'), controle: _q, indice: tr('Nom ou matricule'), icone: 'search', action: TextInputAction.search, change: (_) => setState(() {})),
          for (final m in membres)
            Bloc(key: ValueKey('m${m['id']}'), ecart: 4, marge: const EdgeInsets.all(12), enfants: [
              Text(texte(m['name']), style: Textes.bodyStrong.copyWith(color: c.ink)),
              Text([sens(texte(m['matricule'])), if (roleDe(m) != Role.membre) roleDe(m).nom].where((x) => x.isNotEmpty).join(' · '), style: Textes.caption.copyWith(color: c.ink3)),
              if (g.role == Role.chef && roleDe(m) != Role.chef)
                Wrap(spacing: 16, children: [
                  Lien(roleDe(m) == Role.adjoint ? tr('Retirer le rôle d’adjoint') : tr('Nommer adjoint'), action: _occupes.contains('m${m['id']}') ? null : () => _faire('m${m['id']}', '/auditoires/members/${m['id']}/adjoint/', const {}, tr('Rôle mis à jour.'))),
                  Lien(tr('Retirer'), action: _occupes.contains('m${m['id']}')
                      ? null
                      : () async {
                          if (await confirmer(context, titre: tr('Retirer ce membre ?'), texte: tr('{x} n’aura plus accès à l’auditoire.', {'x': isole(texte(m['name']))}), oui: tr('Retirer'), danger: true)) await _faire('m${m['id']}', '/auditoires/members/${m['id']}/remove/', const {}, tr('Membre retiré.'));
                        }),
                ]),
            ]),
        ];
      });
}

class _Motif extends StatefulWidget {
  const _Motif(this.nom);
  final String nom;
  @override
  State<_Motif> createState() => _MotifState();
}

class _MotifState extends State<_Motif> {
  final _t = TextEditingController();
  String? _erreur;
  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
      child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
            TitrePartie(tr('Refuser la demande de {x} ?', {'x': isole(widget.nom)})),
            Champ(tr('Motif du refus'), controle: _t, lignes: 2, max: 300, focusInitial: true, action: TextInputAction.newline, capitales: TextCapitalization.sentences, aide: tr('L’étudiant lira ce motif.'), erreur: _erreur),
            Bouton(tr('Refuser la demande'), genre: Genre.danger, action: () => _t.text.trim().isEmpty ? setState(() => _erreur = tr('Indiquez un motif.')) : Navigator.pop(context, _t.text.trim())),
            Bouton(tr('Annuler'), genre: Genre.discret, action: () => Navigator.pop(context)),
          ])));
}

/// Campagne de 72 heures : QR code et lien à montrer dans l'auditoire.
class _Campagne extends ConsumerStatefulWidget {
  const _Campagne();
  @override
  ConsumerState<_Campagne> createState() => _CampagneState();
}

class _CampagneState extends ConsumerState<_Campagne> {
  late final Timer _horloge;
  @override
  void initState() {
    super.initState();
    _horloge = Timer.periodic(const Duration(seconds: 30), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _horloge.cancel();
    super.dispose();
  }

  Future<void> _lancer() async {
    try {
      await ref.read(apiProvider).post('/auditoires/campagne/');
      if (mounted) dire(context, tr('Campagne lancée pour 72 heures.'));
    } catch (e) {
      if (mounted) dire(context, messageErreur(e));
    }
    if (mounted) ref.invalidate(campagneCpProvider);
  }

  Future<void> _presenter(Json k) async {
    final boite = ProviderScope.containerOf(context, listen: false), api = ref.read(apiProvider);
    await Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(
        builder: (_) => EcranPresentation(
            titre: tr('Rejoignez l’auditoire de votre promotion'),
            lien: lienCampagne(texte(k['code'])),
            code: texte(k['code']),
            depart: nombre(k['signups']),
            lire: () async {
              final x = objet((await api.get('/auditoires/campagne/') as Json)['campaign']);
              return (inscrits: nombre(x['signups']), ouverte: x['state'] == 'open');
            })));
    boite.invalidate(campagneCpProvider);
  }

  Future<void> _partager(String lien) async {
    try {
      await SharePlus.instance.share(ShareParams(text: '${tr('Rejoignez l’auditoire de votre promotion sur STEP-Up :')}\n$lien'));
    } catch (_) {
      if (mounted) dire(context, tr('Le partage n’a pas abouti.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = ref.watch(campagneCpProvider);
    if (!e.hasValue) return e.hasError ? Alerte(messageErreur(e.error), ton: Ton.erreur) : const Squelette(hauteur: 120);
    final c = context.c, k = e.value, fin = lireDate(k?['ends_at']), reste = fin?.difference(DateTime.now()) ?? Duration.zero;
    final ouverte = k?['state'] == 'open' && !reste.isNegative, corps = context.corps.copyWith(color: c.ink2);
    if (!ouverte) {
      return Bloc(enfants: [
        TitrePartie(tr('QR code de l’auditoire'), petit: true),
        Text(tr('Montrez un QR code pendant 72 heures : vos camarades le scannent, s’inscrivent, et leurs demandes arrivent ici.'), style: corps),
        if (k != null) Text(tr('Dernière campagne : {n} étudiant(s), terminée le {x}.', {'n': nombre(k['signups']), 'x': isole(jour(fin))}), style: Textes.caption.copyWith(color: c.ink3)),
        Bouton(tr('Lancer une campagne de 72 heures'), genre: Genre.secondaire, action: _lancer),
      ]);
    }
    final code = texte(k!['code']), lien = lienCampagne(code);
    return Bloc(accent: true, enfants: [
      TitrePartie(tr('QR code de l’auditoire'), petit: true),
      Text(tr('Encore {h} h {m} · {n} étudiant(s) · {d} demande(s) à valider', {'h': reste.inHours, 'm': '${reste.inMinutes % 60}'.padLeft(2, '0'), 'n': nombre(k['signups']), 'd': nombre(k['pending'])}), style: corps),
      Center(child: CodeQr(lien, taille: 220)),
      Text(code, textAlign: TextAlign.center, textDirection: TextDirection.ltr, style: Textes.matricule.copyWith(color: c.ink)),
      Bouton(tr('Présenter le QR code'), icone: 'scan', petit: true, action: () => _presenter(k)),
      Bouton(tr('Affiche à imprimer (PDF)'), icone: 'dl', petit: true, genre: Genre.secondaire, action: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EcranPdf(titre: tr('Affiche'), fichier: 'Auditoire $code', faire: () async => (octets: await affichePdf(Campagne({...k, 'name': 'Rejoignez l’auditoire de votre promotion', 'description': '', 'audience': 'auditoire'})), avis: ''))))),
      Bouton(tr('Partager le lien'), icone: 'share', petit: true, genre: Genre.secondaire, action: () => _partager(lien)),
      Bouton(tr('Copier le lien'), petit: true, genre: Genre.discret, action: () async {
        await Clipboard.setData(ClipboardData(text: lien));
        if (context.mounted) dire(context, tr('Lien copié'));
      }),
    ]);
  }
}
