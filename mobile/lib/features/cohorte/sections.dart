import 'package:material_ui/material_ui.dart';

import '../../core/langue.dart';
import '../../core/reference.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import 'candidature.dart';
import 'cohorte.dart';

/// Contenu d'une section du formulaire (A à F).
class SectionFormulaire extends StatelessWidget {
  const SectionFormulaire(this.section, this.k, {super.key});
  final String section;
  final Candidature k;

  Reference get r => k.ref;
  String v(String chemin) => k.texte(chemin);

  Widget texte(String chemin, String libelle, {bool facultatif = false, int lignes = 1, String indice = '', String? aide, TextInputType? clavier, TextCapitalization capitales = TextCapitalization.sentences, int? max, int? mini}) {
    final n = longueur(v(chemin));
    return Champ(libelle,
        key: ValueKey(chemin),
        controle: k.controle(chemin),
        facultatif: facultatif,
        lignes: lignes,
        indice: indice,
        clavier: clavier,
        capitales: capitales,
        max: max,
        aide: mini == null ? aide : n < mini ? tr('{n} / {m} caractères minimum', {'n': n, 'm': mini}) : tr('{n} caractères', {'n': n}),
        change: (x) => k.ecrire(chemin, x));
  }

  Widget choix(String chemin, String libelle, Map<String, String> options, {int colonnes = 2}) =>
      ChoixSegments(libelle: libelle, options: options, valeur: v(chemin), colonnes: colonnes, change: (x) => k.ecrire(chemin, x));

  Widget pays(String libelle, String chemin, {VoidCallback? apres}) => ChampListe(libelle, valeur: r.nomPays(v(chemin)), choix: r.pays, change: (x) {
        if (x.valeur == v(chemin)) return;
        k.ecrire(chemin, x.valeur);
        apres?.call();
      });

  Widget ville(String libelle, String cheminPays, String chemin, {VoidCallback? apres}) => ChampListe(libelle,
      valeur: v(chemin),
      choix: [for (final x in r.villes[v(cheminPays)] ?? const <String>[]) Choix(x, x)],
      libre: true,
      indice: tr('Rechercher ou saisir une ville…'),
      change: (x) {
        if (x.valeur == v(chemin)) return;
        k.ecrire(chemin, x.valeur);
        apres?.call();
      });

  @override
  Widget build(BuildContext context) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: switch (section) { 'A' => _a(context), 'B' => _b(context), 'C' => _c(context), 'D' => _d(context), 'E' => _e(context), _ => _f(context) });

  Widget _sous(BuildContext context, String t) => Padding(padding: const EdgeInsets.only(top: 8), child: Semantics(header: true, child: Text(t, style: Textes.subtitle.copyWith(color: context.c.ink))));

  List<Widget> _a(BuildContext context) {
    void sansCommune() {
      k.ecrire('A.adresse.commune', '');
      k.ecrire('A.adresse.quartier', '');
    }

    final communes = r.communes(v('A.ville')), quartiers = r.quartiers(v('A.ville'), v('A.adresse.commune')), maintenant = DateTime.now();
    return [
      texte('A.nom', tr('Nom (en capitales)'), capitales: TextCapitalization.characters, max: 80),
      texte('A.postnom', tr('Postnom'), facultatif: true, capitales: TextCapitalization.words, max: 80),
      texte('A.prenom', tr('Prénom'), capitales: TextCapitalization.words, max: 80),
      choix('A.sexe', tr('Sexe'), {'M': tr('Masculin'), 'F': tr('Féminin')}),
      ChampDate(tr('Date de naissance'), valeur: v('A.naissance_date'), min: DateTime(maintenant.year - 80), max: DateTime(maintenant.year - 15, maintenant.month, maintenant.day), initiale: DateTime(maintenant.year - 21), parAnnee: true, change: (x) => k.ecrire('A.naissance_date', x)),
      pays(tr('Pays de naissance'), 'A.naissance_pays', apres: () => k.ecrire('A.naissance_ville', '')),
      ville(tr('Lieu (ville) de naissance'), 'A.naissance_pays', 'A.naissance_ville'),
      ChampPlusieurs(tr('Nationalité(s)'), valeurs: k.liste('A.nationalites'), nom: r.nomPays, choix: r.pays, ajouter: tr('Ajouter une nationalité'), change: (x) => k.ecrire('A.nationalites', x)),
      _sous(context, tr('Adresse physique complète')),
      pays(tr('Pays de résidence'), 'A.pays', apres: () {
        k.ecrire('A.ville', '');
        sansCommune();
      }),
      ville(tr('Ville'), 'A.pays', 'A.ville', apres: sansCommune),
      ChampListe(tr('Commune'),
          valeur: v('A.adresse.commune'),
          choix: communes,
          libre: true,
          indice: tr('Choisir ou écrire'),
          change: (x) {
            if (x.valeur == v('A.adresse.commune')) return;
            k.ecrire('A.adresse.commune', x.valeur);
            k.ecrire('A.adresse.quartier', '');
          }),
      ChampListe(tr('Quartier / localité'), facultatif: true, valeur: v('A.adresse.quartier'), choix: quartiers, libre: true, indice: tr('Choisir ou écrire'), change: (x) => k.ecrire('A.adresse.quartier', x.valeur)),
      texte('A.adresse.avenue', tr('Avenue'), capitales: TextCapitalization.words, max: 120),
      texte('A.adresse.numero', tr('N°'), facultatif: true, max: 20),
      _sous(context, tr('Contact')),
      if (k.telCongolais)
        Champ(tr('Téléphone principal (appel & WhatsApp)'), key: const ValueKey('tel-cd'), controle: k.telephoneCd, telephone: true, change: (_) => k.saisirTel())
      else
        Champ(tr('Téléphone principal (appel & WhatsApp)'), key: const ValueKey('tel-inter'), controle: k.telephoneInter, clavier: TextInputType.phone, aide: tr('Avec l’indicatif du pays, par exemple +33.'), change: (_) => k.saisirTel()),
      Align(alignment: AlignmentDirectional.centerStart, child: Lien(k.telCongolais ? tr('Mon numéro est étranger') : tr('Mon numéro est congolais (+243)'), action: () => k.changerFormatTel(!k.telCongolais))),
      texte('A.email', tr('Adresse e-mail active'), clavier: TextInputType.emailAddress, capitales: TextCapitalization.none, max: 120),
      texte('A.liens', tr('Liens professionnels / portfolio'), facultatif: true, indice: 'LinkedIn, GitHub…', clavier: TextInputType.url, capitales: TextCapitalization.none, max: 300),
    ];
  }

  List<Widget> _b(BuildContext context) {
    final st = v('B.statut'), diplome = st == 'jeune_diplome';
    void ajuster() {
      final vides = ajusterParcours(k.b, r);
      k.controle('B.annee_acad').text = v('B.annee_acad');
      k.change();
      if (vides.isNotEmpty) dire(context, vides.contains('promotion') ? tr('Promotion à choisir de nouveau : elle ne concorde plus.') : tr('Niveau d’étude à choisir de nouveau : il ne concorde plus.'));
    }

    return [
      choix2('B.statut', tr('Statut actuel'), statuts(), ajuster),
      if (st.isNotEmpty)
        Alerte(switch (st) {
          'en_cours' => tr('En cours de cursus : choisissez votre promotion actuelle ; le niveau d’étude ne peut pas dépasser votre promotion.'),
          'finaliste' => tr('Finaliste : seules les promotions de fin de cycle sont proposées (L2 / G2 sortant, L3 / G3, Master 2, doctorat).'),
          _ => tr('Jeune diplômé(e) : indiquez seulement le niveau d’étude obtenu. Ni promotion ni année académique en cours.'),
        }),
      ChampListe(tr('Université / Institut supérieur'), valeur: nomUniversite(k.b['university_id'], r), choix: r.universites, libre: true, recherche: tr('Rechercher par nom ou par sigle'), indice: tr('Rechercher'), change: (x) => k.ecrire('B.university_id', r.idUniversite(x.nom) ?? universiteLibre(x.nom))),
      texte('B.faculte', tr('Faculté / département'), facultatif: true, max: 160),
      ChampListe(tr('Filière'), valeur: v('B.filiere'), choix: r.filieres, libre: true, indice: tr('Choisir ou écrire'), change: (x) => k.ecrire('B.filiere', x.valeur)),
      if (st.isNotEmpty) ...[
        if (!diplome)
          ChampListe(st == 'finaliste' ? tr('Promotion de fin de cycle') : tr('Promotion / année d’études'), valeur: r.nomPromotion(v('B.promotion')), choix: promotionsPossibles(k.b, r, selonNiveau: false), change: (x) {
            k.b['promotion'] = x.valeur;
            ajuster();
          }),
        ChampListe(diplome ? tr('Niveau d’étude (diplôme obtenu)') : tr('Niveau d’étude'), valeur: r.nomNiveau(v('B.niveau')), choix: niveauxPossibles(k.b, r), change: (x) => k.ecrire('B.niveau', x.valeur)),
        if (!diplome) Champ(tr('Année académique en cours'), key: const ValueKey('annee'), controle: k.controle('B.annee_acad'), actif: false),
      ],
      texte('B.resultat', tr('Résultat / mention de la dernière année validée'), indice: tr('Ex. 72 % · Distinction'), max: 120),
      Champ(tr('Disponibilité hebdomadaire (heures)'), key: const ValueKey('heures'), controle: k.controle('B.dispo_heures'), clavier: TextInputType.number, max: 2, aide: tr('Entre 1 et 60 heures par semaine.'), change: (x) => k.ecrire('B.dispo_heures', x.replaceAll(RegExp(r'\D'), ''))),
      Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
        Text(tr('Jours disponibles'), style: Textes.label.copyWith(color: context.c.ink2)),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final j in jours().entries)
            PuceChoix(j.value, choisie: k.liste('B.dispo_jours').contains(j.key), action: () {
              final l = k.liste('B.dispo_jours');
              k.ecrire('B.dispo_jours', [for (final x in jours().keys) if (x == j.key ? !l.contains(x) : l.contains(x)) x]);
            }),
        ]),
      ]),
    ];
  }

  Widget choix2(String chemin, String libelle, Map<String, String> options, VoidCallback apres) => ChoixSegments(
      libelle: libelle,
      options: options,
      valeur: v(chemin),
      colonnes: 1,
      change: (x) {
        k.ecrire(chemin, x);
        apres();
      });

  List<Widget> _c(BuildContext context) {
    final c = context.c;
    void choisir(String n, String volet) {
      final cle = 'C.volet$n', autre = 'C.volet${n == '1' ? '2' : '1'}';
      k.ecrire(cle, v(cle) == volet ? '' : volet);
      if (v(cle) == v(autre)) k.ecrire(autre, '');
    }

    return [
      Text(tr('Choix principal (1) et, si besoin, choix secondaire (2).'), style: context.corps.copyWith(color: c.ink2)),
      for (final e in volets().entries)
        Bloc(accent: v('C.volet1') == e.key || v('C.volet2') == e.key, enfants: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [Text(e.value.$1, style: Textes.bodyStrong.copyWith(color: c.ink)), Text(e.value.$2, style: Textes.caption.copyWith(color: c.ink3))]),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final n in ['1', '2']) PuceChoix(tr('Choix {n}', {'n': n}), semantique: '${tr('Choix {n}', {'n': n})} : ${e.value.$1}', choisie: v('C.volet$n') == e.key, action: () => choisir(n, e.key)),
          ]),
        ]),
      if (aLEtranger(k.f)) Alerte(tr('Stage à l’étranger : la section E devient obligatoire (passeport, financement, justification).')),
    ];
  }

  List<Widget> _d(BuildContext context) => [
        choix('D.bureautique', tr('Bureautique (Word, Excel, PowerPoint)'), niveauxOutils()),
        choix('D.digital', tr('Outils collaboratifs / digital / IA / réseaux sociaux'), niveauxOutils()),
        choix('D.francais', tr('Français'), niveauxLangue()),
        choix('D.anglais', tr('Anglais'), niveauxLangue(aucune: true)),
        ChampPlusieurs(tr('Langues nationales / autres'), facultatif: true, valeurs: k.liste('D.autres_langues'), nom: (x) => x, choix: [for (final l in languesProposees) Choix(l, l)], libre: true, ajouter: tr('Ajouter une langue'), change: (x) => k.ecrire('D.autres_langues', x)),
        texte('D.experiences', tr('Expériences antérieures (stages, bénévolat, jobs, vie associative, projets)'), facultatif: true, lignes: 5, max: 6000),
      ];

  List<Widget> _e(BuildContext context) {
    final maintenant = DateTime.now();
    return [
      Text(tr('Critères renforcés : passeport, conformité de voyage, faisabilité financière.'), style: context.corps.copyWith(color: context.c.ink2)),
      ChampPlusieurs(tr('Pays ou zones géographiques souhaités'), valeurs: k.liste('E.zones'), nom: r.nomPays, choix: [for (final z in zones) Choix(z, z, detail: tr('Zone')), for (final p in r.pays) if (p.valeur != 'CD') p], ajouter: tr('Ajouter une zone ou un pays'), change: (x) => k.ecrire('E.zones', x)),
      choix('E.passeport', tr('Passeport national valide ?'), {'oui': tr('Oui'), 'non': tr('Non (en cours / à faire)')}),
      if (v('E.passeport') == 'oui') ...[
        texte('E.passeport_num', tr('N° de passeport'), capitales: TextCapitalization.characters, max: 30),
        ChampDate(tr('Date d’expiration'), valeur: v('E.passeport_exp'), min: DateTime(maintenant.year, maintenant.month, maintenant.day), max: DateTime(maintenant.year + 15), initiale: DateTime(maintenant.year + 2), change: (x) => k.ecrire('E.passeport_exp', x)),
      ],
      choix('E.cofinancement', tr('Pouvez-vous couvrir ou mobiliser un cofinancement (voyage, visa, assurance, séjour) ?'), cofinancements(), colonnes: 1),
      texte('E.justification', tr('Justification de votre candidature à la mobilité internationale (4 à 6 lignes)'), lignes: 5, mini: 200, max: 6000),
    ];
  }

  List<Widget> _f(BuildContext context) => [
        texte('F.motivation', tr('Ce que vous attendez du STEP-Up Program et ce que vous apporterez à votre structure d’accueil ou à votre cohorte'), lignes: 7, mini: 300, max: 8000),
        Bloc(accent: k.lire('F.honneur') == true, enfants: [
          Semantics(header: true, child: Text(tr('Déclaration sur l’honneur'), style: Textes.subtitle.copyWith(color: context.c.ink))),
          Text(tr('Je certifie l’exactitude des renseignements fournis et m’engage à respecter le règlement intérieur du STEP-Up Program, la charte de confidentialité des entreprises partenaires et l’éthique professionnelle.'), style: context.corps.copyWith(color: context.c.ink2)),
          Coche(tr('J’accepte cette déclaration.'), valeur: k.lire('F.honneur') == true, change: (x) => k.ecrire('F.honneur', x)),
        ]),
        texte('F.fait_a', tr('Fait à'), capitales: TextCapitalization.words, max: 80),
        texte('F.signature', tr('Signature : tapez votre nom complet'), capitales: TextCapitalization.words, max: 200, indice: '${v('A.prenom')} ${v('A.nom')}', aide: tr('Mention « Lu et approuvé ». Doit correspondre au nom de la section A.')),
      ];
}

/// Petite touche à cocher (jours, choix 1 ou 2).
class PuceChoix extends StatelessWidget {
  const PuceChoix(this.libelle, {super.key, required this.choisie, required this.action, this.semantique});
  final String libelle;
  final String? semantique;
  final bool choisie;
  final VoidCallback action;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
        button: true,
        checked: choisie,
        label: semantique ?? libelle,
        excludeSemantics: true,
        onTap: action,
        child: Material(
            color: choisie ? c.wash : c.surface,
            shape: RoundedRectangleBorder(borderRadius: rayon, side: BorderSide(color: choisie ? c.brandIndigo : c.lineControl)),
            child: InkWell(
                borderRadius: rayon,
                onTap: action,
                child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
                    child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        child: Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [if (choisie) Icone('check', taille: 18, couleur: c.action), Flexible(child: Text(libelle, style: Textes.label.copyWith(color: choisie ? c.action : c.ink2)))]))))));
  }
}

/// Plusieurs valeurs d'une liste : celles choisies, à retirer d'une touche, et un bouton d'ajout.
class ChampPlusieurs extends StatelessWidget {
  const ChampPlusieurs(this.libelle, {super.key, required this.valeurs, required this.nom, required this.choix, required this.ajouter, required this.change, this.libre = false, this.facultatif = false});
  final String libelle, ajouter;
  final List<String> valeurs;
  final String Function(String) nom;
  final List<Choix> choix;
  final ValueChanged<List<String>> change;
  final bool libre, facultatif;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
      Text(facultatif ? '$libelle ${tr('(facultatif)')}' : libelle, style: Textes.label.copyWith(color: c.ink2)),
      for (final x in valeurs)
        Container(
            padding: const EdgeInsetsDirectional.only(start: 12),
            decoration: BoxDecoration(color: c.wash, borderRadius: rayon, border: Border.all(color: c.line)),
            child: Row(children: [
              Expanded(child: Text(nom(x), style: context.corps.copyWith(color: c.ink))),
              BoutonIcone('x', libelle: tr('Retirer {x}', {'x': nom(x)}), action: () => change([for (final y in valeurs) if (y != x) y])),
            ])),
      Bouton(ajouter, genre: Genre.secondaire, icone: 'plus', action: () async {
        FocusManager.instance.primaryFocus?.unfocus();
        final r = await Navigator.of(context, rootNavigator: true).push<Choix>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => EcranListe(titre: libelle, choix: [for (final x in choix) if (!valeurs.contains(x.valeur)) x], actuel: '', libre: libre)));
        if (r != null && !valeurs.contains(r.valeur)) change([...valeurs, r.valeur]);
      }),
    ]);
  }
}
