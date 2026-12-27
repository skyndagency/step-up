import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/reference.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import 'cohorte.dart';

/// Formulaire en lecture seule (récapitulatif avant dépôt, puis suivi).
class ResumeFormulaire extends StatelessWidget {
  const ResumeFormulaire(this.f, this.r, {super.key, this.universite = ''});
  final Json f;
  final Reference r;

  /// Nom gardé par le serveur au dépôt, si l'établissement n'est pas dans la liste.
  final String universite;

  @override
  Widget build(BuildContext context) {
    Json s(String k) => ((f[k] ?? const {}) as Map).cast<String, dynamic>();
    final a = s('A'), b = s('B'), c = s('C'), d = s('D'), e = s('E'), g = s('F'), adr = ((a['adresse'] ?? const {}) as Map).cast<String, dynamic>();
    String t(Object? v) => '${v ?? ''}'.trim();
    String joint(List<Object?> l, [String sep = ', ']) => l.map(t).where((x) => x.isNotEmpty).join(sep);
    String liste(Object? l, [String Function(String)? nom]) => ((l ?? const []) as List).map((x) => nom == null ? '$x' : nom('$x')).join(', ');
    String date(Object? iso) => jour(DateTime.tryParse(t(iso)));
    final outils = niveauxOutils(), lang = niveauxLangue(aucune: true), uni = nomUniversite(b['university_id'], r), titres = sections();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
      _Partie('A · ${titres['A']}', [
        (tr('Nom complet'), joint([a['nom'], a['postnom'], a['prenom']], ' ')),
        (tr('Sexe'), {'M': tr('Masculin'), 'F': tr('Féminin')}[a['sexe']] ?? ''),
        (tr('Naissance'), joint([date(a['naissance_date']), a['naissance_ville'], r.nomPays(t(a['naissance_pays']))])),
        (tr('Nationalité(s)'), liste(a['nationalites'], r.nomPays)),
        (tr('Adresse'), joint([adr['numero'], adr['avenue'], adr['quartier'], adr['commune'], a['ville'], r.nomPays(t(a['pays']))])),
        (tr('Téléphone'), telephone(t(a['tel']))),
        (tr('E-mail'), t(a['email'])),
        if (t(a['liens']).isNotEmpty) (tr('Liens'), t(a['liens'])),
      ]),
      _Partie('B · ${titres['B']}', [
        (tr('Statut'), statuts()[b['statut']] ?? ''),
        (tr('Établissement'), uni.isEmpty ? universite : uni),
        if (t(b['faculte']).isNotEmpty) (tr('Faculté / département'), t(b['faculte'])),
        (tr('Filière'), t(b['filiere'])),
        (tr('Niveau d’étude'), r.nomNiveau(t(b['niveau']))),
        if (b['statut'] != 'jeune_diplome') ...[(tr('Promotion'), r.nomPromotion(t(b['promotion']))), (tr('Année académique'), t(b['annee_acad']))],
        (tr('Résultat / mention'), t(b['resultat'])),
        (tr('Disponibilité'), joint([if (t(b['dispo_heures']).isNotEmpty) tr('{n} h / semaine', {'n': t(b['dispo_heures'])}), liste(b['dispo_jours'], (x) => jours()[x] ?? x)], ' · ')),
      ]),
      _Partie('C · ${titres['C']}', [
        (tr('Choix principal (1)'), volets()[c['volet1']]?.$1 ?? ''),
        if (t(c['volet2']).isNotEmpty) (tr('Choix secondaire (2)'), volets()[c['volet2']]?.$1 ?? ''),
      ]),
      _Partie('D · ${titres['D']}', [
        (tr('Bureautique'), outils[d['bureautique']] ?? ''),
        (tr('Collaboratif / digital / IA'), outils[d['digital']] ?? ''),
        (tr('Français'), lang[d['francais']] ?? ''),
        (tr('Anglais'), lang[d['anglais']] ?? ''),
        if (liste(d['autres_langues']).isNotEmpty) (tr('Autres langues'), liste(d['autres_langues'])),
        if (t(d['experiences']).isNotEmpty) (tr('Expériences'), t(d['experiences'])),
      ]),
      if (aLEtranger(f))
        _Partie('E · ${titres['E']}', [
          (tr('Destinations'), liste(e['zones'], r.nomPays)),
          (tr('Passeport'), e['passeport'] == 'oui' ? joint([t(e['passeport_num']), date(e['passeport_exp'])], ' · ') : e['passeport'] == 'non' ? tr('Non (en cours / à faire)') : ''),
          (tr('Cofinancement'), cofinancements()[e['cofinancement']] ?? ''),
          (tr('Justification'), t(e['justification'])),
        ]),
      _Partie('F · ${titres['F']}', [
        (tr('Motivation'), t(g['motivation'])),
        (tr('Déclaration sur l’honneur'), g['honneur'] == true ? tr('Acceptée') : ''),
        (tr('Fait à'), t(g['fait_a'])),
        (tr('Signature'), t(g['signature'])),
      ]),
    ]);
  }
}

class _Partie extends StatelessWidget {
  const _Partie(this.titre, this.lignes);
  final String titre;
  final List<(String, String)> lignes;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Bloc(enfants: [
      Semantics(header: true, child: Text(titre, style: Textes.subtitle.copyWith(color: c.ink))),
      for (final (k, v) in lignes)
        MergeSemantics(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(k, style: Textes.caption.copyWith(color: c.ink3)), Text(v.isEmpty ? '—' : v, style: context.corps.copyWith(color: v.isEmpty ? c.ink3 : c.ink))])),
    ]);
  }
}
