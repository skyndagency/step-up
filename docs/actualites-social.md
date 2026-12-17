# Actualités partagées : j'aime, commentaires, sondages et partages

Les actualités sont enregistrées sur le serveur (`backend/news`) et lues par `frontend/public/js/remote.js`
(comme les offres et la messagerie) : en ligne, ou en local avec `localStorage["stepup.remote"] = "1"`.

- **Publication** : Coordination (tâches `coord.news.write`, `publish`, `feature`, `delete`). Brouillons visibles
  par la Coordination seule. Annonce à tous les comptes à la première publication.
- **J'aime** : un par compte, retirable. **Commentaires** : publiés tout de suite ; l'auteur retire le sien, la
  Coordination retire n'importe lequel (journal d'audit). L'auteur de l'actualité est notifié.
- **Sondage** (type « Sondage ») : 2 à 6 réponses, choix unique ou multiple, clôture facultative. Une seule réponse
  par compte. Résultats visibles après avoir répondu, à la clôture, et toujours pour la Coordination. Les réponses
  ne changent plus dès qu'une personne a voté.
- **Partage** (actualités et activités) : WhatsApp, Facebook, X, Instagram, copier le lien, et sur téléphone le
  menu de partage du téléphone (Instagram n'a pas de lien de partage web). Chaque clic est compté par réseau
  (`/api/partages/`) ; la Coordination voit le détail. Les réseaux ne confirment pas la publication réelle.
- **Lien partagé** : `/s/n/<id>` (actualité publiée) ou `/s/a/<CODE>` (activité) → page d'aperçu publique avec
  titre, résumé, image (Open Graph pour les cartes WhatsApp / Facebook / X) et bouton vers STEP-Up (connexion requise).
  Un brouillon ou une activité annulée n'a jamais d'aperçu public.

Données d'essai locales : `python manage.py demo_actualites` (DEBUG seulement ; `--effacer`).
