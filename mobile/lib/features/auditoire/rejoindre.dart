import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/theme.dart';
import '../campagnes/activation.dart';
import '../campagnes/scanner_cp.dart';
import 'auditoire.dart';

/// Sans auditoire : demander l'entrée à son CP, ou se porter candidat. Le CP est la référence : son QR code ou son numéro remplit la promotion.
/// [aRemplir] : promotion pas encore confirmée, seul le CP est proposé.
class Rejoindre extends ConsumerStatefulWidget {
  const Rejoindre(this.m, this.fait, {super.key, this.aRemplir});
  final VoidCallback? aRemplir;
  final MonAuditoire m;
  final VoidCallback fait;
  @override
  ConsumerState<Rejoindre> createState() => _RejoindreState();
}

class _RejoindreState extends ConsumerState<Rejoindre> {
  final _q = TextEditingController(), _motivation = TextEditingController();
  Json? _cp;
  String? _erreur, _erreurCandidat;
  bool _candidat = false;
  @override
  void dispose() {
    _q.dispose();
    _motivation.dispose();
    super.dispose();
  }

  Future<void> _chercher() async {
    final q = _q.text.trim();
    if (q.length < 6) return setState(() => _erreur = tr('Saisissez le matricule complet ou le numéro du CP.'));
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _erreur = null;
      _cp = null;
    });
    try {
      final d = await ref.read(apiProvider).post('/auditoires/lookup/', {'q': q}) as Json;
      if (mounted) setState(() => _cp = d);
    } catch (e) {
      if (mounted) setState(() => _erreur = messageErreur(e));
    }
  }

  Future<void> _demander() async {
    try {
      // Le matricule du CP affiché, et non le texte du champ : il a pu changer depuis la recherche.
      await ref.read(apiProvider).post('/auditoires/requests/', {'q': texte(_cp!['matricule']), 'confirm': true});
      if (!mounted) return;
      dire(context, tr('Demande envoyée à votre CP.'));
      widget.fait();
    } on ErreurApi catch (e) {
      if (!mounted) return;
      setState(() => _erreur = messageErreur(e));
      widget.fait(); // même refusée, la demande a pu corriger le profil
    }
  }

  Future<void> _postuler() async {
    setState(() => _erreurCandidat = null);
    try {
      await ref.read(apiProvider).post('/auditoires/candidature/', {'motivation': _motivation.text.trim()});
      if (!mounted) return;
      dire(context, tr('Candidature envoyée à la Coordination.'));
      widget.fait();
    } catch (e) {
      if (!mounted) return;
      setState(() => _erreurCandidat = messageErreur(e));
      widget.fait(); // réponse perdue : la candidature est peut-être enregistrée
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, m = widget.m, d = m.demande, k = m.candidature;
    final corps = context.corps.copyWith(color: c.ink2);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: [
      if (widget.aRemplir == null) Recu([(tr('Promotion {x}', {'x': m.annee}), m.maPromotion), (tr('Établissement'), m.universite), if (m.matricule.isNotEmpty) (tr('Mon matricule'), m.matricule)], mono: {tr('Mon matricule')}),
      if (m.refus != null && d == null) Alerte(tr('Votre demande pour « {a} » a été refusée. Motif : {m}', {'a': isole(texte(m.refus!['auditoire'])), 'm': isole(texte(m.refus!['motif']))}), ton: Ton.erreur),
      if (d != null)
        Bloc(accent: true, enfants: [
          Align(alignment: AlignmentDirectional.centerStart, child: Etiquette(tr('Demande en attente'), ton: Ton.attente)),
          Text(tr('Votre demande du {d} attend la validation de votre CP, {x}.', {'d': isole(jour(lireDate(d['created_at']))), 'x': isole(texte(d['chef']))}), style: corps),
        ])
      else
        Bloc(accent: true, enfants: [
          TitrePartie(tr('Rejoindre mon auditoire')),
          Text(tr('Votre promotion, votre filière et votre niveau d’étude suivront ceux de votre CP. Il validera ensuite votre entrée.'), style: corps),
          BoutonScannerCp(matricule: (x) {
            _q.text = x;
            _chercher();
          }),
          Champ(tr('Matricule ou téléphone du CP'), controle: _q, indice: 'ETU-27-12345', icone: 'search', capitales: TextCapitalization.characters, action: TextInputAction.search, valider: _chercher, erreur: _cp == null ? _erreur : null, change: (_) => _cp == null ? null : setState(() => _cp = null)),
          if (_cp == null) Bouton(tr('Rechercher mon CP'), genre: Genre.secondaire, action: _chercher) else ..._confirmation(_cp!),
          Bouton(tr('J’ai le code d’une affiche'), genre: Genre.discret, action: () {
            context.push(R.campagneVide);
          }),
        ]),
      if (widget.aRemplir != null)
        Bouton(tr('Mon CP n’est pas encore sur STEP-Up'), genre: Genre.discret, action: widget.aRemplir!)
      else ...[
      Bloc(enfants: [
        TitrePartie(tr('Devenir chef de promotion'), petit: true),
        if (k?['status'] == 'pending')
          Alerte(tr('Votre candidature est examinée par la Coordination.'), ton: Ton.attente)
        else ...[
          if (k?['status'] == 'rejected') Alerte([tr('Candidature refusée.'), if (texte(k!['note']).isNotEmpty) texte(k['note'])].join(' '), ton: Ton.erreur),
          Text(tr('Le CP valide les demandes de ses camarades et publie les communiqués. La Coordination désigne chaque CP, pour une année.'), style: corps),
          if (!_candidat)
            Bouton(tr('Me porter candidat'), genre: Genre.secondaire, action: () => setState(() => _candidat = true))
          else ...[
            Champ(tr('Motivation'), controle: _motivation, facultatif: true, lignes: 3, max: 500, action: TextInputAction.newline, capitales: TextCapitalization.sentences),
            if (_erreurCandidat != null) Alerte(_erreurCandidat!, ton: Ton.erreur),
            Bouton(tr('Envoyer ma candidature'), action: _postuler),
          ],
        ],
      ]),
      const DemandeActivation(),
      ],
    ]);
  }

  List<Widget> _confirmation(Json x) {
    final c = context.c, corrections = liste(x['corrections']);
    return [
      Recu([
        (tr('CP'), texte(x['chef'])),
        (tr('Promotion'), [('${texte(x['promotion'])} ${texte(x['filiere'])}').trim(), texte(x['vacation']), texte(x['groupe'])].where((s) => s.isNotEmpty).join(' · ')),
        (tr('Établissement'), texte(x['university'])),
        (tr('Membres'), '${nombre(x['members'])}'),
      ]),
      if (x['same_university'] == false)
        Alerte(tr('Ce CP est d’un autre établissement que le vôtre. Vérifiez le matricule ou le numéro.'), ton: Ton.erreur)
      else ...[
        if (corrections.isNotEmpty) Alerte([tr('Votre profil sera corrigé comme celui de votre CP :'), for (final k in corrections) '${texte(k['field'])} : ${texte(k['mine']).isEmpty ? '—' : texte(k['mine'])} → ${texte(k['his'])}'].join('\n'), ton: Ton.attente, icone: 'pen'),
        if (_erreur != null) Alerte(_erreur!, ton: Ton.erreur),
        Text(tr('Est-ce bien votre CP ?'), style: context.corps.copyWith(color: c.ink)),
        Bouton(tr('Oui, envoyer ma demande'), action: _demander),
      ],
      Bouton(tr('Non, chercher à nouveau'), genre: Genre.discret, action: () => setState(() => _cp = null)),
    ];
  }
}
