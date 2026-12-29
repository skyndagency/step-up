# Application Android : connexion Google et notifications

Le code est dans l'application et sur le serveur. Les deux services restent **éteints** tant que les réglages ci-dessous
ne sont pas faits. Ils s'allument ensuite sans nouvelle version de l'application : elle lit `GET /api/auth/config/`.

Application : `org.oyobiso.stepup`. Empreintes de la clé de signature actuelle (publiques) :

- SHA-1 : `36:9D:9C:A9:7D:F3:56:75:C0:A1:B6:8E:8A:26:95:06:CE:CA:5E:FE`
- SHA-256 : `CD:35:2C:69:56:A0:68:47:C4:F1:9E:77:BC:5C:C2:CD:2A:70:10:13:0B:F2:34:00:C6:B5:5D:A9:96:1C:6C:69`

Si la clé change, ou avec Google Play (qui signe avec sa propre clé), il faut ajouter la nouvelle empreinte SHA-1.

## Connexion Google

Au 29 décembre 2026, elle n'est réglée ni pour le site ni pour l'application : `GOOGLE_CLIENT_ID` est vide sur le serveur.
Il faut **deux** identifiants, dans le **même projet** Google Cloud (« Identifiants » → « Créer » → « ID client OAuth ») :

1. « Application Web », origine JavaScript autorisée `https://stepup.oyobiso.org`. Copier l'identifiant obtenu dans `GOOGLE_CLIENT_ID`.
2. « Android », package `org.oyobiso.stepup` et empreinte SHA-1 ci-dessus. Celui-ci n'est à copier nulle part.
3. Dans `deploy/.env` du serveur : `GOOGLE_CLIENT_ID=` (celui du 1) et `GOOGLE_ANDROID=true`, puis recréer le conteneur `api`.

`GOOGLE_CLIENT_ID` allume aussi le bouton Google du site. Le serveur vérifie avec lui les jetons du site et ceux de l'application.

## Notifications, application fermée

1. Console Firebase, projet du site : « Ajouter une application » → Android → package `org.oyobiso.stepup`.
2. Télécharger `google-services.json` dans le dossier Téléchargements. Il n'est pas à mettre dans l'application.
3. Lancer depuis le dossier du projet : `powershell -ExecutionPolicy Bypass -File deploy\activer-notifications.ps1`

Le script (`-Fichier <chemin>` pour un autre emplacement) refuse le fichier d'un autre package ou d'un autre projet Firebase.
Il écrit `FIREBASE_ANDROID_APP_ID` (mobilesdk_app_id) et `FIREBASE_ANDROID_API_KEY` (current_key) dans `deploy/.env`,
redémarre `api`, `rappels` et `web`, puis vérifie que le site annonce bien l'application.

La personne active elle-même les notifications dans l'écran « Notifications ». À la déconnexion, le jeton du téléphone est
effacé : le compte suivant ne reçoit pas les messages du précédent. Un téléphone sans services Google garde la cloche de l'application.
