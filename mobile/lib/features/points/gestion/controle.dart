import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api.dart';
import '../../../core/envoi.dart';
import '../../../core/format.dart';
import '../../../core/langue.dart';
import '../../../core/lecture.dart';
import '../../../core/session.dart';
import '../../../design/composants.dart';
import '../../../design/jetons.dart';
import '../../../design/theme.dart';
import '../../scanner/appareil.dart';
import '../points.dart';
import 'gestion.dart';

const cheminControle = '${racineControle}evenements/';

/// Contrôle d'entrée : choisir l'événement, puis scanner la carte ou taper le matricule.
class ControleGestion extends StatelessWidget {
  const ControleGestion({super.key});
  @override
  Widget build(BuildContext context) => PageGestion(
      titre: tr('Contrôle d’entrée'),
      chemin: cheminControle,
      enfants: (g, d) {
        final l = liste(d);
        return [
          if (l.isEmpty)
            EtatVide(icone: 'scan', titre: tr('Aucun événement ouvert'), texte: tr('Créez-le dans « Événements » ou « Événements payants », puis validez-le en conseil.'))
          else
            corpsTexte(context, tr('Choisissez l’événement, puis scannez la carte du membre ou tapez son matricule.')),
          for (final e in l)
            Rangee(
                icone: 'scan',
                titre: isole(texte(e['titre'])),
                detail: joint([e['type'] == 'PAYANT' ? tr('Payant') : nomCategorie(texte(e['categorie'])), jour(lireDate(e['date_evt'])), tr('{n} entrée(s)', {'n': places(e, nombre(e['presents']))})]),
                action: () => ouvrirPage(context, _Entree(e))),
        ];
      });
}

class _Entree extends ConsumerStatefulWidget {
  const _Entree(this.e);
  final Json e;
  @override
  ConsumerState<_Entree> createState() => _EntreeState();
}

class _EntreeState extends ConsumerState<_Entree> {
  late int _presents = nombre(widget.e['presents']);
  bool _camera = true, _lecture = false;
  Json? _p;
  (String, Ton)? _message;

  Future<Json> _demander(String code, String moyen) async => objet(await ref.read(apiProvider).post('${racineControle}chercher/', {'code': code, 'evenement': widget.e['id'], 'moyen': moyen}));

  Future<void> _chercher(String code, String moyen) async {
    if (_lecture) return;
    setState(() { _lecture = true; _p = null; _message = null; });
    try {
      final p = await _demander(code, moyen);
      if (mounted) setState(() { _p = p; _camera = false; });
    } on ErreurApi catch (e) {
      HapticFeedback.heavyImpact().ignore();
      if (mounted) setState(() { _message = (messageErreur(e), Ton.erreur); _camera = false; });
    } finally {
      if (mounted) setState(() => _lecture = false);
    }
  }

  Future<void> _entrer(Json p, [String tarif = 'POINTS']) async {
    Json? r;
    final k = ProviderScope.containerOf(context, listen: false), api = ref.read(apiProvider);
    try {
      await envoyer(() async => r = objet(await api.post('${racineControle}pointer/', {'evenement': widget.e['id'], 'membre': p['id'], 'moyen': p['moyen'], 'tarif': tarif})), fait: () async => (await _demander(texte(p['matricule']), 'MATRICULE'))['deja'] == true);
      HapticFeedback.mediumImpact().ignore();
      if (!mounted) return;
      final n = nombre(r?['points']), s = nombre(r?['solde']);
      setState(() {
        _presents++;
        _p = null;
        _message = (
          r == null
              ? tr('Entrée enregistrée.')
              : r!['payant'] == true
                  ? [tr('Entrée acceptée.'), if (nombre(r!['montant']) > 0) tr('À recevoir : {m}.', {'m': francs(r!['montant'])}), if (n != 0) tr('{n} point(s) retiré(s). Nouveau solde : {s}.', {'n': n.abs(), 's': s})].join('\n')
                  : r!['en_attente'] == true
                      ? tr('Présence enregistrée. {n} point(s) en attente : ils arriveront quand le budget sera approvisionné.', {'n': n})
                      : tr('Présence enregistrée : +{n} point(s). Nouveau solde : {s}.', {'n': n, 's': s}),
          Ton.ok
        );
      });
    } on ErreurApi catch (e) {
      HapticFeedback.heavyImpact().ignore();
      if (mounted) setState(() => _message = (messageEnvoi(e), Ton.erreur));
    }
    k.invalidate(gestionProvider);
  }

  void _suivant() => setState(() { _p = null; _message = null; _camera = true; });

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final e = widget.e, p = _p;
    return Ecran(
        barre: Barre(tr('Contrôle d’entrée'), retour: () => fermer(context)),
        ecart: 16,
        pied: [if (!_camera) Bouton(tr('Personne suivante'), icone: 'scan', genre: p != null && p['deja'] != true && p['statut'] == 'VALIDE' ? Genre.secondaire : Genre.principal, action: _suivant)],
        enfants: [
          TitreEcran(isole(texte(e['titre'])), texte: tr('{n} entrée(s)', {'n': places(e, _presents)})),
          if (_message case (final t, final ton)) Semantics(liveRegion: true, child: Alerte(t, ton: ton)),
          if (_camera) ...[
            ClipRRect(borderRadius: rayonGrand, child: SizedBox(height: 280, child: ref.watch(appareilProvider)((code) => _chercher(code, 'CARTE')))),
            petitTexte(context, tr('Placez le QR code de la carte dans le cadre.')),
            ChercheMatricule(chercher: (m) => _chercher(m, 'MATRICULE'), oui: tr('Chercher')),
          ],
          if (p != null)
            Bloc(enfants: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [
                PhotoMembre(p),
                Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
                  TitrePartie(isole(texte(p['nom'])), petit: true),
                  petitTexte(context, joint([sens(texte(p['matricule'])), p['moyen'] == 'CARTE' ? tr('carte scannée') : tr('matricule tapé')])),
                  Text('${tr('Solde')} : ${nombre(p['solde'])}', style: Textes.bodyStrong.copyWith(color: context.c.ink)),
                  petitTexte(context, tr('Niveau : {n}', {'n': tr(texte(p['niveau']))})),
                ])),
              ]),
              if (p['statut'] != 'VALIDE')
                Alerte(tr('Compte non validé ou suspendu : présence non comptée.'), ton: Ton.erreur)
              else if (p['deja'] == true)
                Alerte(tr('Déjà entré(e) pour cet événement.'), ton: Ton.erreur)
              else ...[
                petitTexte(context, tr('Vérifiez que la photo correspond à la personne.')),
                if (p['payant'] == null)
                  Bouton(tr('Enregistrer la présence (+{n})', {'n': nombre(e['points'])}), icone: 'check', action: () => _entrer(p))
                else
                  for (final t in liste(objet(p['payant'])['tarifs']))
                    if (t['possible'] != true)
                      Alerte(tr('Tarif avec points impossible : il manque {n} point(s).', {'n': nombre(t['manque'])}))
                    else if (t['code'] == 'POINTS')
                      Bouton('${tr('Entrer avec')} ${[pts(nombre(t['points'])), if (nombre(t['argent']) > 0) francs(t['argent'])].join(' + ')}', action: () => _entrer(p))
                    else
                      Bouton('${tr('Entrer sans points')} : ${francs(t['argent'])}', genre: Genre.secondaire, action: () => _entrer(p, 'ARGENT')),
              ],
            ]),
        ]);
  }
}
