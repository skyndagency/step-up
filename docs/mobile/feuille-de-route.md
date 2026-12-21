# STEP-Up Mobile · feuille de route (Étudiant et Coordination)

Une seule application native Flutter (Android puis iOS). L'interface s'adapte au rôle : **Étudiant** (et CP)
ou **Coordination** (et ses membres d'équipe). Entreprises et universités restent sur le web.

Ordre : **Figma d'abord, Flutter ensuite, serveur à la fin**, puis mise en service.
Pendant les phases Flutter, l'application s'appuie sur l'API actuelle ; les écrans qui attendent un ajout
serveur (À traiter, scan hors ligne, campagnes de la Coordination…) fonctionnent avec des données fictives
jusqu'à la phase 9.

Durée totale indicative : environ 22 semaines.

| Phase | Nom | Durée |
| --- | --- | --- |
| 1 | Fondations Figma | 1 semaine |
| 2 | Maquettes Étudiant (2A à 2D) | 2 semaines |
| 3 | Maquettes Coordination (3A à 3D) | 1,5 semaine |
| 4 | Prototype et tests utilisateurs (4A à 4C) | 1,5 semaine |
| 5 | Socle Flutter | 2 semaines |
| 6 | Application Étudiant (6A à 6D) | 5 semaines |
| 7 | Application Coordination (7A à 7D) | 4 semaines |
| 8 | Hors ligne, légèreté et qualité | 1,5 semaine |
| 9 | Serveur mobile (9A à 9E) | 2 semaines |
| 10 | Mise en service (10A à 10D) | 1,5 semaine et suivi |

---

## Phase 1 · Fondations Figma

Système de design « STEP-Up Mobile ».

**Jetons, en variables Figma (modes clair et sombre)**
- couleurs : indigo `#533afd`, bleu nuit `#182659`, encre `#061b31`, lilas `#d6d9fc`, jaune `#F7C918`, et les couleurs d'état ;
- typographie : Inter Tight 300, 400 et 500 ;
- espacements tous les 4 px, coins de 4 et 8 px, pas d'ombre.

**Composants**
- bouton, champ, liste avec recherche, sélecteur d'adresse RDC ;
- puce, carte, onglets, barre de navigation du bas, fenêtre du bas, message bref ;
- état vide, squelette de chargement ;
- carte de membre, pastille de matricule (C1 / C1-A) ;
- file « à traiter », bandeau de décision.

**Règles**
- formats : petit Android (360 dp), téléphone, tablette ;
- sens droite-gauche (arabe) ;
- icônes ;
- animations (durées et courbes).

## Phase 2 · Maquettes Étudiant

- **2A · Compte et parcours :**
  - connexion, inscription (nom, postnom, prénom, université), Google ;
  - accueil « Mon parcours » : matricule, validation par le CP, carte de membre en miniature, paiement, carte débloquée et son QR code.
- **2B · Cohorte et CV :**
  - formulaire en 6 sections, avec la cohérence du parcours académique ;
  - pièces jointes (appareil photo, scanner, fichiers), dépôt, suivi, repostuler ;
  - CV : édition, photo passeport, aperçu, PDF, partage ;
  - proposition d'ajouter une formation au CV.
- **2C · Opportunités :**
  - offres, recherche, postuler, suivi des candidatures ;
  - stage académique : demande, code, lettre ;
  - rendez-vous.
- **2D · Vie de campus :**
  - actualités (j'aime, commentaires, sondages), e-Valve, activités et inscription ;
  - élections et vote, messages, notifications ;
  - campagnes : scanner, rejoindre, « c'est moi » ;
  - espace CP : auditoire, campagne de 72 heures en mode présentation, demandes.

## Phase 3 · Maquettes Coordination

- **3A · Pilotage, À traiter et inscriptions :**
  - chiffres du jour ;
  - file unique triée par urgence ;
  - validation des inscriptions (attribution du matricule), une par une ou par lot ;
  - demandes d'activation.
- **3B · Jury Cohorte :**
  - choix de la cohorte et calendrier de 12 mois ;
  - dossier : formulaire, pièces, CV, évaluation, historique ;
  - critères éliminatoires, grille sur 100, étapes, décisions ;
  - cohorte suivante ;
  - candidatures aux emplois.
- **3C · Activités, accueil et campagnes :**
  - création d'une activité ou d'une formation (affiche prise en photo) ;
  - inscrits et paiements, confirmation des virements, clôture d'une formation ;
  - scanner d'entrée plein écran : acceptée, déjà entrée, refusée ;
  - campagnes : création, mode présentation, compteur en direct, partage, affiche.
- **3D · Publication et gouvernance :**
  - publication d'une actualité, d'un sondage, d'un avis e-Valve ;
  - élections : suivi, candidatures, ouverture et clôture ;
  - auditoires et désignation des CP ;
  - messages.

## Phase 4 · Prototype et tests utilisateurs

- **4A · Prototype cliquable des parcours clés :**
  - pour l'étudiant : inscription, carte et paiement, dépôt Cohorte, pièce jointe, vote ;
  - pour la Coordination : validation des inscriptions, jury, scan d'entrée, campagne.
- **4B · Tests :**
  - 5 à 8 étudiants à Kinshasa ;
  - l'équipe Coordination.
- **4C · Ajustements et transmission :**
  - corrections ;
  - Dev Mode de Figma, export des variables, fiche des animations.

## Phase 5 · Socle Flutter

**Projet et architecture**
- découpage `app/`, `core/`, `design/`, `features/` ;
- outils : Riverpod, go_router, dio, freezed.

**Interface**
- système de design traduit en code, depuis les variables Figma ;
- navigation selon le rôle et tâches d'équipe ;
- langues : fichiers ARB générés depuis les traductions existantes.

**Connexion et sécurité**
- client API avec un seul renouvellement de jeton à la fois ;
- stockage sécurisé, biométrie, verrouillage automatique (Coordination) ;
- notifications Firebase (réception).

**Outillage**
- intégration continue (GitHub Actions ou Codemagic) ;
- suivi des pannes (Crashlytics).

## Phase 6 · Application Étudiant

- **6A · Compte, parcours, matricule, carte de membre et paiement**, avec le QR code en pleine luminosité.
- **6B · Cohorte et CV** : brouillon automatique, pièces jointes, dépôt, repostuler, CV et PDF, formations ajoutées au CV.
- **6C · Offres et candidatures, stage académique, rendez-vous**, avec l'ajout à l'agenda du téléphone.
- **6D · Actualités, e-Valve, activités, élections, messages, campagnes et espace CP.**

## Phase 7 · Application Coordination

- **7A · Pilotage, À traiter, inscriptions et activations.**
- **7B · Jury Cohorte et candidatures emploi.**
- **7C · Activités et formations, scanner d'entrée, campagnes** (mode présentation, suivi en direct).
- **7D · Publication des actualités et avis, élections, auditoires.**

## Phase 8 · Hors ligne, légèreté et qualité

**Hors ligne**
- cache local (drift) : accueil, carte, QR code, CV, offres vues, messages, rendez-vous ;
- file d'envoi au retour du réseau : brouillons, messages, grilles du jury, entrées scannées.

**Légèreté**
- mode « Économie de données » ;
- compression des photos avant l'envoi ;
- 60 images par seconde sur un Android à 1 Go de mémoire ;
- paquet de moins de 25 Mo.

**Qualité et sécurité**
- tests automatiques : unitaires, widgets, comparaison des écrans à des captures de référence, parcours de bout en bout ;
- capture d'écran bloquée sur le bulletin de vote et les pièces d'identité ;
- obfuscation du code.

## Phase 9 · Serveur mobile

Ajouts sans toucher au site web ni à sa gestion des sessions.

- **9A · Connexion mobile sécurisée** (`/api/mobile/auth/…`) :
  - jeton de renouvellement stocké dans le téléphone ;
  - une session par appareil, révocation à distance ;
  - suppression du compte depuis l'application (exigée par Apple).
- **9B · Contrat et synchronisation :**
  - contrat d'API OpenAPI, adresses `/api/v1/` ;
  - un seul point « quoi de neuf depuis… » ;
  - réponses 304 quand rien n'a changé, pagination ;
  - images en plusieurs tailles.
- **9C · Coordination :**
  - points « À traiter » et « Pilotage » ;
  - actions groupées (inscriptions, virements) ;
  - liste signée des billets et envoi des entrées par lot, pour le scan hors ligne.
- **9D · Campagnes :**
  - ouvertes à la Coordination, avec des tâches d'équipe ;
  - compteur en direct ;
  - affiche avec QR code, en image ou en PDF.
- **9E · Liens et notifications :**
  - notifications natives (Android et iOS) avec lien profond ;
  - liens universels (`/c/…`, `/cv/…`, activités, actualités) ;
  - version minimale exigée de l'application.

## Phase 10 · Mise en service

- **10A · Bêta Coordination** : l'équipe en conditions réelles (inscriptions, jury, scan d'une activité, campagne).
- **10B · Bêta étudiants** : un groupe pilote d'une ou deux universités.
- **10C · Publication** :
  - Google Play d'abord, puis l'App Store ;
  - fiches : textes, captures, sécurité des données, confidentialité.
- **10D · Suivi** : pannes, avis, retours de terrain, version 1.1.

---

Prérequis à prévoir avant la phase 10 :
- un compte Google Play (25 $, une fois) et un compte Apple Developer (99 $ par an), tous deux au nom de l'organisation ;
- un projet Firebase ;
- le compte marchand pour le paiement réel.
