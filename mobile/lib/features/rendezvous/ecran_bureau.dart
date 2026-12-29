import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/envoi.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../core/telephone.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/formulaire.dart';
import '../../design/jetons.dart';
import '../../design/portrait.dart';
import '../../design/theme.dart';
import '../scanner/appareil.dart';
import '../scanner/scanner.dart' show Filtre;
import 'creneau.dart';
import 'ecran_audiences.dart';
import 'ecran_personne.dart';
import 'rendezvous.dart';

/// Bureau de l'établissement ou de la Coordination : demandes à accorder, accueil à la porte, direction et horaires.
class EcranBureau extends ConsumerStatefulWidget {
  const EcranBureau({super.key, required this.repli});

  /// Adresse où revenir quand l'écran est ouvert par une notification.
  final String repli;
  @override
  ConsumerState<EcranBureau> createState() => _EcranBureauState();
}

class _EcranBureauState extends ConsumerState<EcranBureau> {
  final _q = TextEditingController();
  String _onglet = '', _vue = 'attente';
  bool _occupe = false;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _relire() => ref.refresh(bureauProvider.future).then<void>((_) {}, onError: (_) {});

  Future<void> _accorder(List<Audience> l) async {
    if (_occupe) return;
    if (l.length > 1 && !await confirmer(context, titre: tr('Accorder ces {n} rendez-vous ?', {'n': l.length}), texte: tr('Chaque étudiant reçoit son jeton, à l’heure qu’il a demandée.'), oui: tr('Tout accorder'))) return;
    if (!mounted) return;
    setState(() => _occupe = true);
    var n = 0, numero = 0;
    String? faute;
    for (final a in l) {
      try {
        numero = await decider(ref.read(apiProvider), a, {'accepter': true});
        n++;
      } catch (e) {
        faute = '${isole(a.etudiant)} : ${messageErreur(e)}';
        if (e is ErreurApi && e.reseau) break;
      }
    }
    await _relire();
    if (!mounted) return;
    setState(() => _occupe = false);
    dire(context, faute ?? (n == 1 ? tr('Accordé : numéro {n}.', {'n': numeroJeton(numero)}) : tr('{n} rendez-vous accordés.', {'n': n})));
  }

  Future<void> _ouvrir(Widget w) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => w));
    if (mounted) await _relire();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final e = ref.watch(bureauProvider), b = e.value, onglet = _onglet.isNotEmpty ? _onglet : b != null && b.personnes.isEmpty ? 'c' : 'a', attente = b?.demandes.where((a) => a.etat == 'attente').length ?? 0;
    return EcranCharge<Bureau>(
        etat: e,
        titre: tr('Rendez-vous des étudiants'),
        onglets: BandeOnglets(options: {'a': attente > 0 ? tr('Demandes ({n})', {'n': attente}) : tr('Demandes'), 'b': tr('Accueil'), 'c': tr('Direction et horaires')}, valeur: onglet, change: (v) => setState(() => _onglet = v)),
        retour: () => context.canPop() ? context.pop() : context.go(widget.repli),
        recharger: () => ref.refresh(bureauProvider.future),
        ecart: 12,
        longue: onglet == 'a',
        enfants: (b) => switch (onglet) { 'b' => [Accueil(_relire)], 'c' => _personnes(b), _ => _demandes(b) });
  }

  List<Widget> _demandes(Bureau b) {
    final t = DateTime.now(), auj = '${t.year}-${'${t.month}'.padLeft(2, '0')}-${'${t.day}'.padLeft(2, '0')}';
    final vues = <String, (String, bool Function(Audience))>{
      'attente': (tr('À traiter'), (a) => a.etat == 'attente'),
      'jour': (tr('Aujourd’hui'), (a) => a.jour == auj && const {'valide', 'venu', 'manque'}.contains(a.etat)),
      'venir': (tr('À venir'), (a) => a.etat == 'valide' && a.jour.compareTo(auj) > 0),
      'tout': (tr('Tout'), (_) => true),
    };
    final l = [for (final a in b.demandes) if (vues[_vue]!.$2(a) && trouve(_q.text, [a.etudiant, a.nom, a.motif], [a.matricule])) a];
    if (_vue != 'tout') l.sort((x, y) => x.cle.compareTo(y.cle));
    return [
      Filtres(options: {for (final v in vues.entries) v.key: '${v.value.$1} (${b.demandes.where(v.value.$2).length})'}, valeur: _vue, change: (v) => setState(() => _vue = v)),
      if (b.demandes.length > 5) Champ(tr('Rechercher'), controle: _q, indice: tr('Nom, matricule ou motif'), icone: 'search', action: TextInputAction.search, change: (_) => setState(() {})),
      if (_occupe) const LinearProgressIndicator(minHeight: 2),
      if (_vue == 'attente' && l.length > 1) Bouton(tr('Tout accorder ({n})', {'n': l.length}), icone: 'check', genre: Genre.secondaire, action: _occupe ? null : () => _accorder(l)),
      if (l.isEmpty) EtatVide(icone: 'inbox', titre: _vue == 'attente' ? tr('Aucune demande à traiter') : tr('Aucun rendez-vous ici'), texte: tr('Les demandes des étudiants arrivent dans « À traiter ».')),
      for (final a in l)
        CarteAudience(a, key: ValueKey(a.id), etudiant: true, personne: b.personnes.length > 1,
            appeler: a.telephone.isEmpty
                ? null
                : () async {
                    if (!await ouvrirDehors(appel(a.telephone)) && mounted) dire(context, tr('Aucune application ne peut ouvrir ce lien.'));
                  },
            actions: [
              if (a.etat == 'attente') ...[
                Bouton(tr('Accorder'), icone: 'check', petit: true, action: _occupe ? null : () => _accorder([a])),
                Wrap(spacing: 16, children: [Lien(tr('Proposer une autre heure'), action: () => _ouvrir(EcranDecision(a, refuser: false))), Lien(tr('Refuser'), action: () => _ouvrir(EcranDecision(a, refuser: true)))]),
              ] else if (a.etat == 'valide')
                Wrap(spacing: 16, children: [Lien(tr('Déplacer'), action: () => _ouvrir(EcranDecision(a, refuser: false))), Lien(tr('Annuler'), action: () => _ouvrir(EcranDecision(a, refuser: true)))]),
            ]),
    ];
  }

  List<Widget> _personnes(Bureau b) {
    final c = context.c;
    return [
      Alerte(tr('Les personnes visibles apparaissent avec leur photo en tête de l’e-Valve. Celles qui reçoivent ouvrent leurs places aux étudiants.'), icone: 'image'),
      for (final j in b.personnes)
        if (Personne(j) case final p)
          Bloc(key: ValueKey(p.id), marge: const EdgeInsets.all(12), enfants: [
            Row(spacing: 12, children: [
              Portrait(p.photo, nom: p.nom, taille: 72, accent: p.premier),
              Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
                Text(isole(p.nom), style: Textes.bodyStrong.copyWith(color: c.ink)),
                Text(p.fonction, style: Textes.label.copyWith(color: c.action)),
                if (b.coordination) Text(p.bureau, style: Textes.caption.copyWith(color: c.ink2)),
                Wrap(spacing: 8, runSpacing: 4, children: [if (j['affiche'] == true) Etiquette(tr('Affiché')), Etiquette(p.recoit ? tr('Reçoit') : tr('Ne reçoit pas'), ton: p.recoit ? Ton.ok : Ton.info)]),
              ])),
            ]),
            if (p.recoit) Text(['${sens('${j['debut']} – ${j['fin']}')} · ${j['duree']} min', objet(j['premier']).isEmpty ? tr('Complet') : tr('Première place : {x}', {'x': jourDit(texte(objet(j['premier'])['jour']))})].join(' · '), style: Textes.caption.copyWith(color: c.ink2)),
            Bouton(tr('Modifier'), petit: true, icone: 'pen', genre: Genre.secondaire, action: () => _ouvrir(EcranPersonne(j, coordination: b.coordination))),
          ]),
      Bouton(tr('Ajouter une personne'), icone: 'plus', genre: b.personnes.isEmpty ? Genre.principal : Genre.secondaire, action: () => _ouvrir(EcranPersonne(null, coordination: b.coordination))),
    ];
  }
}

/// Accorde, déplace ou refuse. Rend le numéro du jeton. Réponse perdue : l'état relu dit si la décision est passée.
Future<int> decider(Api api, Audience a, Json corps) async {
  var numero = 0;
  await envoyer(() async => numero = nombre((await api.post('/rendez-vous/${a.id}/decision/', corps) as Json)['numero']), fait: () async {
    final x = [for (final j in liste((await api.get('/rendez-vous/gestion/') as Json)['demandes'])) Audience(j)].where((x) => x.id == a.id).firstOrNull;
    if (x == null) return false;
    numero = x.numero;
    return corps['accepter'] == true ? x.etat == 'valide' && (corps['jour'] == null || x.cle == '${corps['jour']} ${corps['heure']}') : !x.ouvert;
  });
  return numero;
}

/// Autre heure, ou refus avec sa raison.
class EcranDecision extends ConsumerStatefulWidget {
  const EcranDecision(this.a, {super.key, required this.refuser});
  final Audience a;
  final bool refuser;
  @override
  ConsumerState<EcranDecision> createState() => _EcranDecisionState();
}

class _EcranDecisionState extends ConsumerState<EcranDecision> {
  final _raison = TextEditingController();
  Instant? _quand;
  bool _envoi = false;
  String? _erreur;
  @override
  void dispose() {
    _raison.dispose();
    super.dispose();
  }

  Future<void> _envoyer() async {
    final q = _quand;
    if (widget.refuser && _raison.text.trim().length < 3) return setState(() => _erreur = tr('Écrivez la raison : elle est envoyée à l’étudiant.'));
    if (!widget.refuser && q == null) return setState(() => _erreur = tr('Choisissez un jour et une heure.'));
    setState(() {
      _envoi = true;
      _erreur = null;
    });
    final int numero;
    try {
      numero = await decider(ref.read(apiProvider), widget.a, widget.refuser ? {'accepter': false, 'raison': _raison.text.trim()} : {'accepter': true, 'jour': q!.jour, 'heure': q.heure});
    } catch (e) {
      if (mounted) {
        setState(() {
          _envoi = false;
          _erreur = messageErreur(e);
        });
      }
      return;
    }
    if (!mounted) return;
    dire(context, widget.refuser ? tr('L’étudiant est prévenu.') : tr('Accordé : numéro {n}.', {'n': numeroJeton(numero)}));
    fermer(context);
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.a, c = context.c;
    return EcranFormulaire(
        titre: !widget.refuser ? tr('Choisir une autre heure') : a.etat == 'valide' ? tr('Annuler ce rendez-vous') : tr('Refuser ce rendez-vous'),
        modifie: () => _raison.text.trim().isNotEmpty,
        envoi: _envoi,
        erreur: _erreur,
        boutons: [Bouton(widget.refuser ? tr('Prévenir l’étudiant') : tr('Accorder à cette heure'), genre: widget.refuser ? Genre.danger : Genre.principal, action: _envoyer)],
        enfants: [
          Bloc(ecart: 4, enfants: [
            Text(isole(a.etudiant), style: Textes.subtitle.copyWith(color: c.ink)),
            Text('${jourDit(a.jour)} · ${sens(a.heure)}', style: Textes.label.copyWith(color: c.ink2)),
            Text(a.motif, style: Textes.label.copyWith(color: c.ink2)),
          ]),
          if (widget.refuser)
            Champ(tr('Raison envoyée à l’étudiant'), controle: _raison, lignes: 4, max: 300, indice: tr('Ex. Le président est en mission ce jour-là.'), action: TextInputAction.newline, capitales: TextCapitalization.sentences)
          else
            ChoixCreneau(a.responsable, sauf: a.id, valeur: _quand, change: (v) => setState(() => _quand = v)),
        ]);
  }
}

/// À la porte : jeton scanné, numéro du jour ou matricule, puis « Laisser entrer ».
class Accueil extends ConsumerStatefulWidget {
  const Accueil(this.entree, {super.key});
  final Future<void> Function() entree;
  @override
  ConsumerState<Accueil> createState() => _AccueilState();
}

class _AccueilState extends ConsumerState<Accueil> {
  final _code = TextEditingController(), _filtre = Filtre();
  Json? _r;
  String? _erreur;
  bool _camera = false, _occupe = false, _fait = false;
  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _chercher(String code) async {
    if (code.trim().isEmpty || _occupe) return;
    setState(() {
      _occupe = true;
      _erreur = null;
      _r = null;
      _fait = false;
    });
    try {
      final r = await ref.read(apiProvider).post('/rendez-vous/controle/', {'code': code.trim()}) as Json;
      (texte(r['refus']).isEmpty ? HapticFeedback.mediumImpact() : HapticFeedback.heavyImpact()).ignore();
      if (mounted) {
        setState(() => _r = r);
        _code.clear();
      }
    } catch (e) {
      HapticFeedback.heavyImpact().ignore();
      if (mounted) setState(() => _erreur = messageErreur(e));
    }
    if (mounted) setState(() => _occupe = false);
  }

  Future<void> _entrer(int id) async {
    try {
      await ref.read(apiProvider).post('/rendez-vous/controle/', {'entrer': id});
      if (mounted) setState(() => _fait = true);
    } catch (e) {
      if (mounted) setState(() => _erreur = messageErreur(e));
    }
    await widget.entree();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, r = _r, refus = texte(r?['refus']), note = texte(r?['remarque']);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: [
      Text(tr('Scannez le jeton de l’étudiant, ou tapez son numéro du jour ou son matricule.'), style: context.corps.copyWith(color: c.ink2)),
      if (_erreur != null) Semantics(liveRegion: true, child: Alerte(_erreur!, ton: Ton.erreur)),
      if (r != null)
        if (Audience(r) case final a)
          Bloc(accent: true, enfants: [
            Semantics(liveRegion: true, child: Alerte(_fait ? tr('Entrée enregistrée.') : refus.isNotEmpty ? '${tr('Ne pas laisser entrer')}\n${tr(refus)}' : note.isNotEmpty ? '${tr('Rendez-vous valable')}\n${tr(note)}' : tr('Rendez-vous valable'), ton: _fait || refus.isEmpty && note.isEmpty ? Ton.ok : refus.isEmpty ? Ton.attente : Ton.erreur)),
            Row(spacing: 16, children: [
              Text(numeroJeton(a.numero), textDirection: TextDirection.ltr, style: Textes.display.copyWith(fontSize: 48, height: 1.1, color: c.action)),
              Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
                Text(isole(a.etudiant), style: Textes.subtitle.copyWith(color: c.ink)),
                Text(sens(a.matricule), style: Textes.matricule.copyWith(fontSize: 13, color: c.ink2)),
                Text('${sens(a.heure)} · ${isole(a.nom)}', style: Textes.label.copyWith(color: c.ink2)),
              ])),
            ]),
            Text(a.motif, style: Textes.label.copyWith(color: c.ink)),
            if (refus.isEmpty && !_fait) Bouton(tr('Laisser entrer'), icone: 'check', action: () => _entrer(a.id)),
          ]),
      if (_camera) ClipRRect(borderRadius: rayonGrand, child: SizedBox(height: 280, child: ref.watch(appareilProvider)((x) {
        if (_filtre.prendre(x, DateTime.now())) _chercher(x);
      }))),
      Bouton(_camera ? tr('Arrêter l’appareil photo') : tr('Scanner un jeton'), icone: 'scan', genre: _camera ? Genre.discret : Genre.principal, action: () => setState(() => _camera = !_camera)),
      Champ(tr('Numéro ou matricule'), controle: _code, indice: '001', capitales: TextCapitalization.characters, action: TextInputAction.search, valider: () => _chercher(_code.text)),
      Bouton(tr('Vérifier'), genre: Genre.secondaire, action: () => _chercher(_code.text)),
    ]);
  }
}
