# STEP-Up Mobile

Application Flutter des étudiants et de la Coordination (Android d'abord, puis iOS).
Feuille de route : `../docs/mobile/feuille-de-route.md` · maquettes : `../docs/mobile/maquettes`.

## État

- **Phase 5 (socle)** : design, navigation, langues, client API et session chiffrée.
- **Phase 6A (compte et parcours)** : bienvenue, connexion, inscription en 4 étapes, parcours, carte de membre, paiement en mode test.
- **Phase 6B (Cohorte et CV)** : dossier, pièces, dépôt et suivi ; CV, PDF et partage.
- **Phase 6C (stage et emploi)** : offres et candidatures, demande de stage académique, code, lettre en PDF, cotation validée, rendez-vous ajoutés à l’agenda du téléphone (sans autorisation : `MainActivity.kt`).
- **Phase 6D (vie étudiante)** : notifications, actualités et sondages, e-Valve, activités et billets, élections (enrôlement, candidature, vote, urne contrôlée sur le téléphone), messages, campagnes, auditoire et espace CP. Les choix, le jeton et le reçu d'un vote ne sont jamais gardés sur le téléphone.
- **Phase 7A (Coordination)** : file « À traiter » triée par urgence, inscriptions (accepter, refuser, par lot), demandes d’activation, pilotage, messages. Les tâches d’équipe suivent la règle du serveur (`Utilisateur.peut`, comme `team.can`) ; les pages pas encore dans l’application s’ouvrent sur le site.
- **Phase 7B (Coordination)** : dossiers et jury de la Cohorte (critères de base, grille de notes, délibération, admission, liste d’attente), candidatures aux offres (examen, transmission, complément, refus motivé). Le calendrier et les seuils des cohortes se règlent sur le site.
- **Phase 7C (Coordination)** : activités et formations (création, affiche, inscrits, virements, rappels, clôture), scanner d’entrée (`lib/features/scanner`, aussi pour les étudiants désignés à l’accueil), campagnes de l’administrateur avec présentation du QR code et compteur en direct. L’autorisation « appareil photo » n’est demandée qu’à l’ouverture du scanner ; chaque code se saisit aussi à la main.
- **Phase 7D (Coordination)** : actualités et sondages (brouillon, publication, à la une), avis e-Valve, élections (création, candidatures, codes à imprimer, émargement, observateurs, clôture), auditoires (chefs de promotion, clôture de l’année).
- **Phase 8A (hors ligne)** : dernières données gardées sur le téléphone (carte, billets, messages, actualités, offres, CV…), ouverture sans réseau, bandeau « Hors ligne », messages envoyés au retour de la connexion, grille du jury conservée. Tout est effacé à la déconnexion.
- **Phase 8B (légèreté)** : listes et images déjà reçues jamais renvoyées (réponse 304, serveur : `config/allege.py`), mode « Économie de données », photos réduites avant l'envoi, longues listes construites au fil du défilement, fichier d'installation compressé.
- **Phase 8C (sécurité et apparence)** : captures d'écran bloquées sur le bulletin de vote et les pièces d'identité (`design/protection.dart`, Android), code de l'application brouillé (`--obfuscate`), écrans comparés à des captures de référence (`test/captures/`, Windows). Changement voulu : `flutter test test/apparence_test.dart --update-goldens`, puis regarder les images.
- **Phase 9A (session)** : une coupure pendant le renouvellement de la session n'oblige plus à se reconnecter (serveur et application).
- **Phase 9C (entrées sans réseau)** : la liste des billets est gardée sur le téléphone sans aucun code en clair (`features/scanner/sans_reseau.dart`), les entrées partent au retour du réseau et le serveur les revérifie une à une (`paiements/services.py`, `entrees_differees`).
- **Sondages** : `features/sondages` (étudiant : liste, réponse, résultats) et `features/coordination/sondages_gestion.dart` (création, publication ou conseil, clôture). Les réponses restent à l'écran : jamais gardées sur le téléphone ni dans un journal.
- Pas encore : Google (identifiant OAuth Android à créer), notifications, Crashlytics, biométrie, scan des billets hors ligne ; Coordination : points des étudiants (sur le site).

## Organisation

- `lib/app` : navigation et aiguillage selon la session · `lib/core` : API, session, langues, listes de référence, modèles.
- `lib/design` : jetons (générés) et composants · `lib/features` : un dossier par parcours.
- `outils/ressources.mjs` : reprend du site les listes, les traductions, les icônes et les jetons. À relancer après tout nouveau texte `tr('…')` ;
  les textes sans traduction sont listés dans `outils/traductions-manquantes.json` et se traduisent dans `assets/i18n/mobile.json`.

## Session

Jeton d'accès en mémoire seulement ; jeton de renouvellement dans le Keystore ou le Trousseau, envoyé uniquement à `/auth/`.
Une saisie (dossier Cohorte, CV) que le serveur n'a pas reçue est gardée chiffrée au même endroit, par compte, et effacée après envoi ou à la déconnexion.
Un seul renouvellement à la fois, une panne de réseau ne déconnecte pas.
Réponse d'un renouvellement perdue en route : avec l'en-tête `X-Stepup-Appli`, le serveur redonne le même nouveau jeton tant qu'il n'a jamais servi (`accounts/views.py`). Dès son premier emploi, l'ancien est refusé.

## Commandes

```
flutter pub get
dart run build_runner build            # après un changement de lib/core/modeles.dart
flutter analyze && flutter test
flutter run --dart-define=API=http://10.0.2.2:8000/api
flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64 --obfuscate --split-debug-info=build/symboles --android-project-arg=paquetLeger=true
```

La version publiée devra être signée avec la clé de l'organisation (phase 10) ; la clé ne va jamais dans le dépôt.
