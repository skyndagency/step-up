# Cascade adresse · RDC (v2.0, 17/12/2026)

Partout où STEP-Up demande une adresse en République démocratique du Congo, la saisie se fait en cascade :

- **Urbain** : province → ville → commune → quartier → avenue, numéro
- **Rural** : province → territoire → secteur, chefferie ou cité → localité / village → avenue, numéro

Contenu vérifié à la génération : 26 provinces, 96 villes, 335 communes, 145 territoires, 496 secteurs,
263 chefferies, 241 cités et communes rurales ; 58 entrées « à vérifier » (une seule des deux sources) affichées avec ce badge.
Sources : Localisation.xls (maître d'ouvrage) ; Wikipédia, CENI 2018 (CC BY-SA 4.0). Non vérifié par l'autorité compétente.

## Fichiers
- `frontend/scripts/cascade-adresse/source.txt` : données (format compact, une ligne par ville ou territoire).
- `frontend/scripts/cascade-adresse/build.py` : vérifie les totaux puis génère
  `frontend/public/js/ref-adresse-cd.js` (chargé par l'application) et `docs/referentiels/cascade-adresse-cd.json`
  (structure complète, codes recalculés dans l'ordre de la source : BUE-V01-C01, BUE-T01-C01, BUE-T01-S05, BUE-T01-CT01…).
- `frontend/src/lib/adresse.js` : lecture du référentiel ; `src/components/combo.jsx` : `CountryCitySelect`
  (province ajoutée pour la RDC), `SubdivisionSelect`, `AddressCascade`.

## Où
- Pays et ville (inscription, fin d'inscription Google, campagnes, Cohorte, offres d'emploi, référentiel des universités) :
  province puis ville ou territoire.
- Adresse du siège des entreprises (inscription, fin d'inscription, campagne entreprise, création de compte par l'administrateur).
- Adresse d'un établissement ajouté (« Autre »), référentiel des universités, adresse physique du dossier Cohorte : commune / secteur en liste.

Hors RDC, ou localité absente de la cascade : saisie libre (« Utiliser « … » »). Les valeurs sont enregistrées en clair
(« Kinshasa », « Territoire de Walungu », « Gombe », « Chefferie de Ngweshe ») ; l'adresse complète devient une ligne lisible.
