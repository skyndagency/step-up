# E-mails de STEP-Up

Chaque personne peut relier une adresse (Gmail ou autre) dans **Profil > Recevoir par e-mail**. Un code à 6 chiffres
(15 minutes, 5 essais, 5 codes par jour) prouve que l'adresse est à elle. Un compte ouvert avec Google relie sa propre adresse sans code.
STEP-Up envoie seulement : il ne lit aucune boîte.

| Quand | Quoi |
|---|---|
| Tout de suite | Ce qui concerne la personne : messages, compte, rendez-vous, paiements, candidatures, élections |
| Le soir, un seul résumé (dès 18 h) | Offres, actualités, envois à plus de 20 personnes, s'ils ne sont pas encore lus |

- Codes, jetons et mots de passe : jamais dans l'e-mail, le titre seul part.
- Quota : `EMAIL_MAX_JOUR` (270 par défaut, l'offre gratuite de Brevo en donne 300). 50 sont gardés pour les e-mails personnels. Au-delà, la notification reste dans STEP-Up et passe au résumé.
- Chaque e-mail a un lien d'arrêt qui marche sans se connecter.
- Code : `backend/notifications/mails.py`, `backend/notifications/adresse.py`. Le résumé part du service `rappels`.

## Activer

1. Créer un compte Brevo gratuit, puis y ajouter le domaine `oyobiso.org`.
2. Copier chez l'hébergeur du domaine les lignes DNS que Brevo affiche (signature DKIM et code de vérification). Le domaine refuse
   aujourd'hui tout e-mail non signé (`v=DMARC1; p=reject`) : ce réglage protège le nom, il faut le garder.
3. Dans Brevo, ajouter l'expéditeur `notifications@oyobiso.org` et créer une clé SMTP.
4. Lancer `deploy\activer-emails.ps1` : la clé se saisit masquée. Rien n'est enregistré si l'e-mail d'essai est refusé.
