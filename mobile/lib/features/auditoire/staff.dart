import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/envoi.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/reference.dart' show Choix;
import '../../core/reseau.dart';
import '../../core/session.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../moderation/moderation.dart';
import 'auditoire.dart';

/// Fonctions du staff, dans l'ordre du serveur : nom et rôle de chacune.
Map<String, (String, String)> fonctionsStaff() => {
      'communication': (tr('Communication'), tr('Relaie les annonces et tient la promotion informée.')),
      'cours': (tr('Cours et horaires'), tr('Suit les horaires, les supports et les échanges avec les enseignants.')),
      'tp': (tr('Suivi des TP'), tr('Rappelle les travaux pratiques, les groupes et les dates de remise.')),
      'environnement': (tr('Assainissement et environnement'), tr('Organise la propreté de l’auditoire et de ses abords.')),
      'secretariat': (tr('Secrétariat'), tr('Tient les listes, les présences et les comptes rendus.')),
      'finances': (tr('Trésorerie'), tr('Suit les cotisations décidées par la promotion et en rend compte.')),
      'social': (tr('Affaires sociales'), tr('Accompagne les camarades malades, en deuil ou en difficulté.')),
      'sport': (tr('Sport et culture'), tr('Prépare les rencontres sportives et culturelles.')),
      'stages': (tr('Stages et emploi'), tr('Partage les offres et aide aux dossiers de stage.')),
    };

class Staff {
  Staff(Json j)
      : chef = texte(j['chef']),
        role = roleDe(j),
        dedans = j['in_staff'] == true,
        nonLus = nombre(j['unread']),
        limite = entier(j['max']) ?? 10,
        membres = [for (final x in liste(j['members'])) MembreStaff(x)];
  final String chef;
  final Role role;
  final bool dedans;
  final int nonLus, limite;
  final List<MembreStaff> membres;
  bool get complet => membres.length >= limite;
  bool get aUnAdjoint => membres.any((m) => m.adjoint);
}

class MembreStaff {
  MembreStaff(Json j)
      : id = nombre(j['id']),
        nom = texte(j['name']),
        adjoint = j['adjoint'] == true,
        cle = texte(j['staff_role']);
  final int id;
  final String nom, cle;
  final bool adjoint;
  String get fonction => adjoint ? Role.adjoint.nom : fonctionsStaff()[cle]?.$1 ?? cle;
}

final staffProvider = FutureProvider.autoDispose<Staff>((ref) async {
  ref.watch(moiProvider.select((u) => u?.id));
  return Staff(await lireGarde(ref, '/auditoires/staff/') as Json);
}, retry: (_, _) => null);

/// Le CP, son adjoint et ses responsables. Le CP compose ; le staff ouvre son groupe.
class EcranStaff extends ConsumerStatefulWidget {
  const EcranStaff({super.key});
  @override
  ConsumerState<EcranStaff> createState() => _EcranStaffState();
}

class _EcranStaffState extends ConsumerState<EcranStaff> {
  bool _occupe = false;

  Future<void> _relire() async {
    ref.invalidate(gestionProvider);
    ref.invalidate(auditoireProvider);
    ref.invalidate(staffProvider);
    await ref.read(staffProvider.future);
  }

  Future<void> _ouvrir(Widget w) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => w));
    if (mounted) await _relire().catchError((_) {});
  }

  Future<void> _retirer(MembreStaff m) async {
    if (_occupe || !await confirmer(context, titre: m.adjoint ? tr('Retirer ce rôle d’adjoint ?') : tr('Retirer cette personne du staff ?'), texte: tr('{x} reste membre de l’auditoire, mais n’aura plus accès au groupe du staff.', {'x': isole(m.nom)}), oui: tr('Retirer'), danger: true)) return;
    if (!mounted) return;
    setState(() => _occupe = true);
    try {
      // Relu d'abord : « adjoint » est une bascule, la rejouer nommerait de nouveau la personne.
      final x = Staff(await ref.read(apiProvider).get('/auditoires/staff/') as Json).membres.where((x) => x.id == m.id).firstOrNull;
      if (x != null) await ref.read(apiProvider).post('/auditoires/members/${m.id}/${x.adjoint ? 'adjoint' : 'staff'}/', x.adjoint ? const {} : const {'role': ''});
      if (mounted) dire(context, tr('Retiré du staff.'));
    } catch (e) {
      if (mounted) dire(context, messageErreur(e));
    }
    if (mounted) await _relire().catchError((_) {});
    if (mounted) setState(() => _occupe = false);
  }

  @override
  Widget build(BuildContext context) => EcranCharge<Staff>(
      etat: ref.watch(staffProvider),
      titre: tr('Staff du CP'),
      retour: () => Navigator.pop(context),
      recharger: _relire,
      enfants: (s) {
        final c = context.c, chef = s.role == Role.chef, corps = context.corps.copyWith(color: c.ink2);
        return [
          Text(chef ? tr('Vous désignez votre adjoint et vos responsables, et vous pouvez les retirer à tout moment.') : tr('Le CP désigne son adjoint et ses responsables.'), style: corps),
          if (s.dedans) Bouton(s.nonLus == 0 ? tr('Groupe du staff') : tr('Groupe du staff ({n} non lu(s))', {'n': s.nonLus}), icone: 'mail', action: () => _ouvrir(const EcranGroupe())),
          if (chef && !s.aUnAdjoint) Alerte(tr('Vous n’avez pas encore d’adjoint. Il vous remplace et valide les demandes avec vous.'), ton: Ton.attente, icone: 'user'),
          TitrePartie(tr('Staff : {n} sur {m}', {'n': s.membres.length, 'm': s.limite})),
          _Personne(s.chef, Role.chef.nom),
          for (final m in s.membres)
            _Personne(m.nom, m.fonction, key: ValueKey(m.id), actions: !chef
                ? const []
                : [
                    if (!m.adjoint) Lien(tr('Changer de fonction'), action: _occupe ? null : () => _ouvrir(EcranDesigner(s, membre: m))),
                    Lien(tr('Retirer'), action: _occupe ? null : () => _retirer(m)),
                  ]),
          if (s.membres.isEmpty && !chef) Text(tr('Le CP n’a pas encore désigné son staff.'), style: corps),
          if (chef && s.complet) Alerte(tr('Votre staff est complet : retirez d’abord quelqu’un pour désigner une autre personne.')) else if (chef) Bouton(tr('Désigner un membre'), icone: 'plus', genre: Genre.secondaire, action: _occupe ? null : () => _ouvrir(EcranDesigner(s))),
        ];
      });
}

class _Personne extends StatelessWidget {
  const _Personne(this.nom, this.fonction, {super.key, this.actions = const []});
  final String nom, fonction;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) => Bloc(ecart: 4, marge: const EdgeInsets.all(12), enfants: [
        Text(nom, style: Textes.bodyStrong.copyWith(color: context.c.ink)),
        Text(fonction, style: Textes.caption.copyWith(color: context.c.ink3)),
        if (actions.isNotEmpty) Wrap(spacing: 16, children: actions),
      ]);
}

/// Choisir un membre et sa fonction. [membre] : on change seulement sa fonction.
class EcranDesigner extends ConsumerStatefulWidget {
  const EcranDesigner(this.staff, {super.key, this.membre});
  final Staff staff;
  final MembreStaff? membre;
  @override
  ConsumerState<EcranDesigner> createState() => _EcranDesignerState();
}

class _EcranDesignerState extends ConsumerState<EcranDesigner> {
  late String _id = widget.membre == null ? '' : '${widget.membre!.id}', _nom = widget.membre?.nom ?? '';
  late String _role = widget.membre?.cle ?? (widget.staff.aUnAdjoint ? '' : 'adjoint');
  String? _erreur;

  Future<void> _envoyer() async {
    setState(() => _erreur = _id.isEmpty
        ? tr('Choisissez un membre.')
        : _role.isEmpty
            ? tr('Choisissez une fonction.')
            : null);
    if (_erreur != null) return;
    final api = ref.read(apiProvider), id = int.parse(_id);
    try {
      await envoyer(() => api.post('/auditoires/members/$id/${_role == 'adjoint' ? 'adjoint' : 'staff'}/', _role == 'adjoint' ? const {} : {'role': _role}),
          fait: () async => Staff(await api.get('/auditoires/staff/') as Json).membres.any((m) => m.id == id && (_role == 'adjoint' ? m.adjoint : m.cle == _role)));
      if (!mounted) return;
      dire(context, tr('Staff mis à jour.'));
      Navigator.pop(context);
    } on ErreurApi catch (e) {
      if (mounted) setState(() => _erreur = messageEnvoi(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return EcranCharge<Gestion>(
        etat: ref.watch(gestionProvider),
        titre: tr('Désigner un membre'),
        retour: () => Navigator.pop(context),
        recharger: () => ref.refresh(gestionProvider.future),
        enfants: (g) {
          final libres = [for (final m in g.membres) if (roleDe(m) == Role.membre) Choix('${m['id']}', texte(m['name']), detail: texte(m['matricule']))];
          return [
            Text(tr('La personne est prévenue aussitôt et le groupe du staff s’ouvre pour elle.'), style: context.corps.copyWith(color: c.ink2)),
            if (widget.membre != null)
              Recu([(tr('Membre'), _nom)])
            else if (libres.isEmpty)
              Alerte(tr('Aucun autre membre : acceptez d’abord des étudiants dans votre auditoire.'))
            else
              ChampListe(tr('Membre de l’auditoire'), valeur: _nom, choix: libres, recherche: tr('Nom ou matricule'), change: (x) => setState(() {
                    _id = x.valeur;
                    _nom = x.nom;
                  })),
            TitrePartie(tr('Fonction')),
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
              if (!widget.staff.aUnAdjoint) Rangee(icone: 'user', titre: Role.adjoint.nom, detail: tr('Vous remplace, valide les demandes et publie des communiqués.'), choisie: _role == 'adjoint', action: () => setState(() => _role = 'adjoint')),
              for (final f in fonctionsStaff().entries) Rangee(icone: _icones[f.key] ?? 'user', titre: f.value.$1, detail: f.value.$2, choisie: _role == f.key, action: () => setState(() => _role = f.key)),
            ]),
          ];
        },
        pied: (_) => [if (_erreur != null) Alerte(_erreur!, ton: Ton.erreur), Bouton(tr('Désigner'), action: _envoyer)]);
  }
}

const _icones = {'communication': 'bell', 'cours': 'book', 'tp': 'check', 'environnement': 'globe', 'secretariat': 'pen', 'finances': 'card', 'social': 'users', 'sport': 'star', 'stages': 'bag'};

class MessageStaff {
  MessageStaff(this.j);
  final Json j;
  int get id => nombre(j['id']);
  String get contenu => texte(j['text']);
  String get auteur => texte(j['author']);
  String get date => texte(j['created_at']);
  bool get orientation => j['orientation'] == true;
  bool get mien => j['mine'] == true;
  bool get effacable => j['can_delete'] == true;

  /// Noms de ceux qui ont lu ou non ; null pour un simple responsable.
  List<String>? get lus => _noms('read');
  List<String>? get nonLus => _noms('unread');
  List<String>? _noms(String k) => j[k] is List ? [for (final x in j[k] as List) texte(x)] : null;
}

/// Groupe privé du staff, du plus ancien au plus récent.
class EcranGroupe extends ConsumerStatefulWidget {
  const EcranGroupe({super.key});
  @override
  ConsumerState<EcranGroupe> createState() => _EcranGroupeState();
}

class _EcranGroupeState extends ConsumerState<EcranGroupe> {
  static const _chemin = '/auditoires/staff/messages/';
  final _t = TextEditingController(), _defile = ScrollController();
  final _l = <int, MessageStaff>{};
  late final Timer _horloge;
  late final AppLifecycleListener _vie;
  MessageStaff? _derniere;
  bool _pret = false, _plus = false, _orientation = false, _occupe = false, _visible = true;
  Role _role = Role.membre;
  String? _erreur;
  String _cle = '';

  @override
  void initState() {
    super.initState();
    _vie = AppLifecycleListener(onStateChange: (e) {
      _visible = e == AppLifecycleState.resumed;
      if (_visible) _lire();
    });
    _horloge = Timer.periodic(const Duration(seconds: 15), (_) {
      if (_visible) _lire();
    });
    _lire();
  }

  @override
  void dispose() {
    _horloge.cancel();
    _vie.dispose();
    _t.dispose();
    _defile.dispose();
    super.dispose();
  }

  Future<void> _lire() async {
    try {
      final r = await ref.read(apiProvider).get(_chemin) as Json;
      if (!mounted) return;
      final l = [for (final x in liste(r['results'])) MessageStaff(x)];
      setState(() {
        // La page relue remplace les messages récents : ceux qui ont été supprimés disparaissent.
        final debut = r['more'] == true && l.isNotEmpty ? l.last.id : 0;
        _l.removeWhere((id, _) => id >= debut);
        _l.addAll({for (final m in l) m.id: m});
        if (!_pret) _plus = r['more'] == true;
        _derniere = r['orientation'] is Map ? MessageStaff(objet(r['orientation'])) : null;
        _role = roleDe(r);
        _pret = true;
        _erreur = null;
      });
    } on ErreurApi catch (e) {
      if (!mounted) return;
      if (e.code == 403) {
        dire(context, tr('Vous ne faites plus partie du staff.'));
        Navigator.pop(context);
        return;
      }
      setState(() => _erreur = messageErreur(e));
    }
  }

  Future<void> _anciens() async {
    try {
      final r = await ref.read(apiProvider).get(_chemin, q: {'avant': '${_l.keys.reduce(min)}'}) as Json;
      if (!mounted) return;
      setState(() {
        _l.addAll({for (final x in liste(r['results'])) nombre(x['id']): MessageStaff(x)});
        _plus = r['more'] == true;
      });
    } catch (e) {
      if (mounted) dire(context, messageErreur(e));
    }
  }

  Future<void> _envoyer() async {
    final t = _t.text.trim();
    if (t.isEmpty || _occupe) return;
    // La même clé accompagne le même message : un envoi répété après une coupure ne crée pas de doublon.
    if (_cle.isEmpty) _cle = '${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(1 << 30)}';
    setState(() => _occupe = true);
    try {
      await ref.read(apiProvider).post(_chemin, {'text': t, 'orientation': _orientation, 'cle': _cle});
      if (!mounted) return;
      _t.clear();
      _cle = '';
      _orientation = false;
      await _lire();
      if (mounted && _defile.hasClients) _defile.jumpTo(0);
    } catch (e) {
      if (mounted) dire(context, messageErreur(e));
    }
    if (mounted) setState(() => _occupe = false);
  }

  Future<void> _effacer(MessageStaff m) async {
    if (!await confirmer(context, titre: tr('Supprimer ce message ?'), texte: tr('Il disparaîtra pour tout le staff.'), oui: tr('Supprimer'), danger: true)) return;
    try {
      await ref.read(apiProvider).supprimer('$_chemin${m.id}/');
      if (mounted) setState(() => _l.remove(m.id));
    } catch (e) {
      if (mounted) dire(context, messageErreur(e));
    }
    if (mounted) await _lire();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, l = _l.values.toList()..sort((a, b) => b.id.compareTo(a.id)), gris = Textes.caption.copyWith(color: c.ink3);
    return Scaffold(
        backgroundColor: c.bg,
        appBar: Barre(tr('Groupe du staff'), retour: () => Navigator.pop(context)),
        body: SafeArea(
            child: Column(children: [
          if (_derniere case final o?)
            Container(
                width: double.infinity,
                color: c.wash,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(tr('Dernière orientation'), style: gris), Text(o.contenu, maxLines: 3, overflow: TextOverflow.ellipsis, style: context.corps.copyWith(color: c.ink))])),
          Expanded(
              child: !_pret
                  ? Padding(padding: const EdgeInsets.all(16), child: _erreur == null ? const Align(alignment: Alignment.topCenter, child: Squelette(hauteur: 160)) : Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [Alerte(_erreur!, ton: Ton.erreur), Bouton(tr('Réessayer'), genre: Genre.secondaire, action: _lire)]))
                  : ListView(controller: _defile, reverse: true, padding: const EdgeInsets.all(16), children: [
                      if (_erreur != null) Alerte(_erreur!, ton: Ton.erreur),
                      if (l.isEmpty) EtatVide(icone: 'users', titre: tr('Aucun message.'), texte: tr('Écrivez la première orientation.')),
                      for (final m in l) Padding(key: ValueKey(m.id), padding: const EdgeInsets.only(top: 12), child: _Bulle(m, effacer: () => _effacer(m), signaler: () async {
                        if (await signaler(context, Contenu.staff, m.id, auteur: m.auteur) && mounted) {
                          _l.clear(); // ses anciens messages disparaissent aussi
                          _pret = false;
                          await _lire();
                        }
                      })),
                      if (_plus) Bouton(tr('Messages plus anciens'), genre: Genre.discret, petit: true, action: _anciens),
                      Padding(padding: const EdgeInsets.only(top: 8), child: Text(tr('Visible seulement par le CP, son adjoint et ses responsables.'), textAlign: TextAlign.center, style: gris)),
                    ])),
          Container(
              decoration: BoxDecoration(color: c.surface, border: Border(top: BorderSide(color: c.line))),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 4, children: [
                if (_role != Role.membre) Coche(tr('Orientation du CP : tout le staff est prévenu'), valeur: _orientation, change: (v) => setState(() => _orientation = v)),
                Champ(tr('Écrire au staff'), controle: _t, lignes: 2, max: 1000, action: TextInputAction.newline, capitales: TextCapitalization.sentences, change: (_) => _cle = ''),
                Bouton(tr('Envoyer'), icone: 'send', petit: true, action: _pret && !_occupe ? _envoyer : null),
              ])),
        ])));
  }
}

class _Bulle extends StatelessWidget {
  const _Bulle(this.m, {required this.effacer, required this.signaler});
  final MessageStaff m;
  final VoidCallback effacer, signaler;
  @override
  Widget build(BuildContext context) {
    final c = context.c, gris = Textes.caption.copyWith(color: c.ink3), lus = m.lus, non = m.nonLus ?? const [];
    return Align(
        alignment: m.mien ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
        child: FractionallySizedBox(
            widthFactor: .9,
            child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: m.mien ? c.wash : c.surface, borderRadius: rayon, border: Border.all(color: m.orientation ? c.brandIndigo : c.line)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
                  if (m.orientation) Etiquette(tr('Orientation')),
                  Text(m.mien ? tr('Vous') : m.auteur, style: Textes.label.copyWith(color: c.ink)),
                  Text(m.contenu, style: context.corps.copyWith(color: c.ink)),
                  Text(moment(m.date), style: gris),
                  if (lus != null && non.isEmpty && lus.isNotEmpty) Text(tr('Lu par tout le staff'), style: gris),
                  if (lus != null && lus.isNotEmpty && non.isNotEmpty) Text(tr('Lu : {x}', {'x': lus.map(isole).join(', ')}), style: gris),
                  if (non.isNotEmpty) Text(tr('Pas encore lu : {x}', {'x': non.map(isole).join(', ')}), style: gris),
                  Wrap(spacing: 16, children: [if (!m.mien) Lien(tr('Signaler'), action: signaler), if (m.effacable) Lien(tr('Supprimer'), action: effacer)]),
                ]))));
  }
}
