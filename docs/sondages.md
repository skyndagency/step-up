# Module Sondages (backend/sondages)

Repris du module Scrutins de ProSurci et adapté à STEP-Up. Étudiant : `#/sondages`. Coordination et super administrateur : `#/coord/sondages`.
Le petit sondage à une question des Actualités (`news`) reste à part.

## Fonctionnement
- **Contenu** : 1 à 30 questions, une ou plusieurs réponses, jusqu'à 20 choix, « Autre » à écrire (facultatif). Toutes les questions sont obligatoires.
- **Portée** : tous les étudiants, une université, ou un auditoire. Seuls les étudiants à l'inscription validée répondent.
- **Cycle** : brouillon → publié → clos (ou annulé). Un sondage publié ne se modifie plus. La date de fin clôt toute seule.
- **Points** (0 à 1 000) : à 0, publication directe. Sinon, validation en conseil (`docs/points.md`) ; la seconde signature publie. Modifier efface les signatures.
  Les points viennent du budget de l'université visée, ou de STEP-Up si la portée est « tous ». Règle du barème : `SONDAGE`.
  Un budget créé avant ce module n'a pas cette règle : tant qu'elle manque, les points attendent (`Attente`) puis arrivent seuls.
- **Résultats** : à la clôture, ou en direct pour ceux qui ont déjà répondu (option). Pourcentage = part des participants.

## Anonymat
- `Participation` garde qui a répondu et le jour, jamais les réponses. `Choix.voix` et `Question.voix_autre` sont de simples compteurs.
- `TexteAutre` porte un numéro au hasard, sans auteur ni date ; lu par la Coordination seulement.
- Limite : avec très peu de participants, ou un texte qui se reconnaît, on peut deviner. Éviter un sondage pour trois personnes.

## Droits
`coord.sond.view` lire · `coord.sond.manage` créer, publier, clore. Signer en conseil : `coord.points.manage`.

## Application
Le module mobile est dans `mobile/lib/features/sondages`. Les réponses ne sont jamais gardées sur le téléphone. Si la réponse du serveur se perd, l'application relit `repondu` au lieu de renvoyer.

Tests : `python manage.py test sondages` · `flutter test test/sondages_test.dart`.
