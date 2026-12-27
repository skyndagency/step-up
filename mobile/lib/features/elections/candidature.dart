import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/fichiers.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/reference.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/fichier_serveur.dart';
import '../../design/fichiers_ui.dart';
import '../../design/theme.dart';
import '../activites/activites.dart' show quand;
import 'ecran_election.dart';
import 'elections.dart';

/// Ma candidature : conditions, dépôt, correction après un refus, retrait.
class Candidature extends ConsumerStatefulWidget {
  const Candidature(this.e, this.relire, {super.key});
  final Election e;
  final VoidCallback relire;
  @override
  ConsumerState<Candidature> createState() => _CandidatureState();
}

class _CandidatureState extends ConsumerState<Candidature> {
  late final MaCandidature? _mienne = widget.e.candidature;
  late final _slogan = TextEditingController(text: _mienne?.slogan), _programme = TextEditingController(text: _mienne?.programme.join('\n'));
  late final _video = TextEditingController(text: (_mienne?.video ?? '').isEmpty ? '' : 'https://youtu.be/${_mienne!.video}');
  late int _poste = _mienne?.poste ?? widget.e.postes.firstOrNull?.id ?? 0;
  Fichier? _photo;
  String? _erreur;
  Timer? _garde;
  late final _coffre = ref.read(coffreProvider);
  late final String _cle = 'candidature_${ref.read(moiProvider)?.id}_${widget.e.id}';

  @override
  void initState() {
    super.initState();
    _coffre; // lus avant la fermeture de l'écran
    _cle;
    _reprendre();
    for (final t in [_slogan, _programme, _video]) {
      t.addListener(_noter);
    }
  }

  @override
  void dispose() {
    if (_garde?.isActive ?? false) {
      _garde!.cancel();
      _coffre.ecrireSecours(_cle, _brouillon);
    }
    _slogan.dispose();
    _programme.dispose();
    _video.dispose();
    super.dispose();
  }

  String get _brouillon => jsonEncode({'s': _slogan.text, 'p': _programme.text, 'v': _video.text, 'poste': _poste});

  void _noter() {
    _garde?.cancel();
    _garde = Timer(const Duration(seconds: 1), () => _coffre.ecrireSecours(_cle, _brouillon));
  }

  /// Texte commencé puis quitté : il est repris du coffre du téléphone.
  Future<void> _reprendre() async {
    final s = await _coffre.lireSecours(_cle);
    if (s == null || !mounted) return;
    try {
      final d = jsonDecode(s) as Map;
      setState(() {
        _slogan.text = '${d['s']}';
        _programme.text = '${d['p']}';
        _video.text = '${d['v']}';
        if (widget.e.phase == Phase.candidatures && widget.e.postes.any((p) => p.id == d['poste'])) _poste = d['poste'] as int;
      });
      _garde?.cancel();
    } catch (_) {
      _coffre.ecrireSecours(_cle, null);
    }
  }

  Future<void> _choisirPhoto() async {
    try {
      final f = await demanderFichier(context, titre: tr('Photo de candidat'), pdf: false, cote: coteEcran);
      if (f != null && mounted) setState(() => _photo = f);
    } on ErreurFichier catch (e) {
      if (mounted) dire(context, tr(e.message));
    }
  }

  Future<void> _envoyer() async {
    final m = _mienne, pasDePhoto = _photo == null && !(m?.photo ?? false);
    final faute = _programme.text.trim().length < 30
        ? tr('Présentez votre programme en 30 caractères au moins.')
        : pasDePhoto
            ? tr('Ajoutez votre photo de candidat.')
            : _video.text.trim().isNotEmpty && videoYoutube(_video.text) == null
                ? tr('Lien YouTube non reconnu.')
                : null;
    setState(() => _erreur = faute);
    if (faute != null) return;
    final k = ProviderScope.containerOf(context, listen: false);
    try {
      await ref.read(apiProvider).televerser('/elections/${widget.e.id}/candidature/', _photo, champ: 'photo', champs: {'post': '$_poste', 'slogan': _slogan.text.trim(), 'programme': _programme.text.trim(), 'youtube': _video.text.trim()});
      if (_photo != null) toutesImagesChangees(k);
      _garde?.cancel();
      await _coffre.ecrireSecours(_cle, null);
      if (!mounted) return;
      dire(context, tr('Candidature envoyée : la Coordination va l’examiner.'));
      widget.relire();
    } catch (e) {
      if (!mounted) return;
      setState(() => _erreur = messageErreur(e));
    }
  }

  Future<void> _retirer() async {
    final ouvert = widget.e.phase == Phase.candidatures;
    if (!await confirmer(context,
        titre: tr('Retirer ma candidature ?'),
        texte: ouvert ? tr('Votre page ne sera plus visible. Vous pourrez vous représenter jusqu’à la clôture du dépôt.') : tr('Votre page ne sera plus visible. Le dépôt est clos : ce retrait est définitif.'),
        oui: tr('Retirer ma candidature'),
        danger: true)) {
      return;
    }
    try {
      await ref.read(apiProvider).supprimer('/elections/${widget.e.id}/candidature/');
      if (mounted) dire(context, tr('Candidature retirée.'));
    } catch (e) {
      if (mounted) dire(context, messageErreur(e));
    }
    if (mounted) widget.relire();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, e = widget.e, m = _mienne, depot = e.phase == Phase.candidatures;
    final p = e.postes.where((x) => x.id == _poste).firstOrNull;
    Widget conditions(Poste x) => Bloc(ecart: 6, enfants: [TitrePartie(tr('Conditions · {x}', {'x': isole(x.titre)}), petit: true), for (final l in x.conditions) Text('• $l', style: context.corps.copyWith(color: c.ink2))]);
    if (m == null && !e.enrole) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: [Alerte(tr('Pour vous porter candidat, enrôlez-vous d’abord comme électeur.')), for (final x in e.postes) if (x.conditions.isNotEmpty) conditions(x)]);
    }
    final modifiable = m?.modifiable ?? depot;
    final retrait = m != null && m.retirable ? Bouton(tr('Retirer ma candidature'), genre: Genre.discret, action: _retirer) : null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: [
      if (m != null) ...[
        Align(alignment: AlignmentDirectional.centerStart, child: Etiquette(m.etat.$1, ton: m.etat.$2)),
        if (m.statut == 'rejected') Alerte([if (m.note.isNotEmpty) tr('Motif : {x}', {'x': isole(m.note)}), if (m.corrigerAvant.isNotEmpty) m.modifiable ? tr('À corriger avant le {x}.', {'x': isole(moment(m.corrigerAvant))}) : tr('Délai de correction dépassé.')].join('\n'), ton: Ton.erreur),
      ],
      if (!modifiable) ...[
        if (m != null && m.statut != 'rejected') Text(m.statut == 'approved' ? tr('Votre page de candidat est publiée. Pour la modifier, contactez la Coordination.') : m.statut == 'pending' ? tr('La Coordination examine votre candidature.') : tr('Le dépôt est clos.'), style: context.corps.copyWith(color: c.ink2)),
        ?retrait,
      ] else ...[
        if (depot) Text(tr('Dépôt ouvert jusqu’au {x}. Une seule candidature par élection.', {'x': isole(quand(e.finDepot))}), style: context.corps.copyWith(color: c.ink2)),
        if (depot && e.postes.length > 1)
          ChampListe(tr('Poste visé'), valeur: p?.titre ?? '', choix: [for (final x in e.postes) Choix('${x.id}', x.titre)], change: (x) => setState(() {
                _poste = int.parse(x.valeur);
                _noter();
              }))
        else if (p != null)
          Recu([(tr('Poste visé'), p.titre)]),
        if (p != null && p.conditions.isNotEmpty) conditions(p),
        Row(children: [
          ClipOval(child: SizedBox.square(dimension: 72, child: _photo != null ? Image.memory(_photo!.octets, fit: BoxFit.cover, cacheWidth: 300, semanticLabel: tr('Photo de candidat')) : m != null ? PhotoCandidat(e.id, m, taille: 72) : ColoredBox(color: c.wash, child: Center(child: Icone('user', couleur: c.action))))),
          const SizedBox(width: 16),
          Expanded(child: Bouton(_photo == null && !(m?.photo ?? false) ? tr('Ajouter ma photo') : tr('Changer la photo'), genre: Genre.secondaire, petit: true, icone: 'image', action: _choisirPhoto)),
        ]),
        Champ(tr('Slogan'), controle: _slogan, facultatif: true, max: 140, capitales: TextCapitalization.sentences),
        Champ(tr('Lien YouTube de votre discours'), controle: _video, facultatif: true, clavier: TextInputType.url, aide: tr('Publiez la vidéo sur YouTube, puis collez son lien ici.')),
        Champ(tr('Programme'), controle: _programme, lignes: 6, max: 4000, action: TextInputAction.newline, capitales: TextCapitalization.sentences, aide: tr('Vos engagements, en quelques paragraphes.')),
        if (_erreur != null) Alerte(_erreur!, ton: Ton.erreur),
        Bouton(m == null || m.statut == 'withdrawn' ? tr('Déposer ma candidature') : tr('Renvoyer ma candidature'), action: _envoyer),
        ?retrait,
      ],
    ]);
  }
}
