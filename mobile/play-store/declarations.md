# Déclarations Google Play : réponses proposées

À relire avant l’envoi : la personne qui publie s’engage sur ces réponses. Établi d’après le code de la version 0.14.0.

## 1. Sécurité des données

| Question | Réponse |
|---|---|
| L’application collecte-t-elle ou partage-t-elle des données ? | Oui, elle en collecte |
| Données chiffrées pendant le transfert ? | Oui |
| Création de compte | Oui : e-mail et mot de passe |
| Adresse pour supprimer le compte | https://stepup.oyobiso.org/suppression-compte.html |
| Données vendues ou partagées ? | Non (voir la note sous le tableau) |

Types à cocher. Aucun n’est traité de façon « éphémère ».

| Catégorie Google | Type | Obligatoire ? | But | Dans STEP-Up |
|---|---|---|---|---|
| Informations personnelles | Nom | Oui | Fonctionnement, gestion du compte | Compte, CV, dossier |
| | Adresse e-mail | Oui | Fonctionnement, gestion du compte, communications | Compte |
| | Identifiants utilisateur | Oui | Fonctionnement, gestion du compte | Matricule |
| | Adresse | Non | Fonctionnement | Dossier Cohorte, CV |
| | Numéro de téléphone | Non | Fonctionnement, gestion du compte | Compte, paiement mobile |
| | Autres informations | Non | Fonctionnement | Naissance, sexe, nationalité, études, passeport |
| Informations financières | Historique des achats | Non | Fonctionnement | Billets et paiements d’activités |
| Messages | Autres messages dans l’application | Non | Fonctionnement | Messagerie |
| Photos et vidéos | Photos | Non | Fonctionnement | Photo du CV, pièces photographiées |
| Fichiers et documents | Fichiers et documents | Non | Fonctionnement | Pièces du dossier Cohorte |
| Activité dans l’application | Autres contenus créés par l’utilisateur | Non | Fonctionnement | Commentaires, candidatures, CV |
| | Autres actions | Oui | Fonctionnement, sécurité | Inscriptions, participation au vote, journal de sécurité |
| Infos et performances de l’application | Diagnostics | Non | Analyse | Lecteur de QR codes de Google (ML Kit) |
| Appareil ou autres identifiants | Appareil ou autres identifiants | Non | Analyse | Identifiant d’installation de ML Kit |

À ne **pas** cocher : position, contacts, agenda (l’application ouvre l’agenda du téléphone sans le lire), santé, audio, navigation web, numéro de carte bancaire.

**Note sur le partage.** Une université, une entreprise ou le jury voit seulement ce que l’étudiant lui envoie lui-même. Google ne compte pas comme un « partage » un envoi que la personne déclenche et auquel elle s’attend, ni le travail d’un prestataire (hébergeur, ML Kit).

## 2. Autres déclarations

| Déclaration | Réponse proposée |
|---|---|
| Publicité | Non |
| Public visé | 18 ans et plus |
| Application d’actualités | Non : les actualités du programme ne sont pas l’objet principal |
| Application publique (gouvernement) | Non |
| Santé | Non |
| Fonctions financières | Aucune : on paie des activités réelles, sans crédit ni portefeuille |
| Achats intégrés Google | Non : les paiements concernent la carte de membre du programme et des activités qui ont lieu sur place (voir la note) |
| Autorisations sensibles | Aucune. Appareil photo : lecture des QR codes seulement |

**Note sur la carte de membre.** Elle se paie dans l’application par Mobile Money ou virement. Google impose son propre système de paiement pour un service purement numérique. Ici, la carte donne accès à un programme qui se déroule sur place : il faut être prêt à l’expliquer si l’équipe de contrôle pose la question.

## 3. Classification du contenu (questionnaire)

- Violence, sexe, drogue, jeux d’argent, langage grossier : **non**.
- Les personnes peuvent communiquer ou publier du contenu : **oui** (messages, commentaires).
- Position partagée avec d’autres personnes : **non**.
- Achats numériques : **non**.

## 4. Accès pour l’équipe de Google

Toute l’application demande un compte. Il faudra donner à Google un compte étudiant fictif, déjà validé, avec un CV et un billet d’exemple. L’adresse et le mot de passe se saisissent directement dans la Play Console, jamais dans ce dépôt.

Texte à joindre (en anglais) :

```
Sign in with the student account below using "Se connecter" on the first screen. The interface is in French; you can change the language from the account icon. No payment is needed to review the app. Account deletion: account icon, then "Supprimer mon compte".
```

## 5. Ce qui bloque encore la publication

1. **Signaler et bloquer** : fait (prochaine version de l’application). Messages, commentaires et communiqués se signalent ; une personne se bloque et se débloque ; la Coordination traite les signalements. Voir `docs/moderation.md`.
2. **Clé de signature officielle**, puis fichier de publication (AAB).
3. **Compte Google Play** de l’organisation, avec son numéro D-U-N-S.
4. **Compte étudiant fictif en ligne** pour l’équipe de Google.
5. **E-mails** : tant que l’envoi n’est pas activé, « Mot de passe oublié » n’aboutit pas.
