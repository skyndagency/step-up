# Paiements et activités payantes (phase 2)

Code : `backend/paiements/`, écran `frontend/src/pages/Paiements.jsx`.

## Parcours

1. **La Coordination crée une activité payante** (« Activités payantes ») : titre, date, lieu, montant en CDF ou USD, places, tâches rétablies au paiement. STEP-Up donne un **code de paiement** `PAY-XXXXX`, un **lien court** `https://stepup.oyobiso.org/p/PAY-XXXXX` et un **QR code** (affiche à imprimer).
2. **L'étudiant ouvre le paiement** par le lien, le QR code ou en saisissant le code dans « Paiements ». S'il n'est pas connecté, il se connecte et revient tout seul sur l'écran de paiement.
3. **Il choisit le moyen** : Mobile Money (M-Pesa, Orange Money, Airtel Money, Afrimoney) ou virement bancaire.
4. **Le paiement reste « en attente »** tant que le serveur n'a pas reçu la confirmation :
   - Mobile Money : du prestataire de paiement (en production réelle) ;
   - virement : de la Coordination (« Virement reçu ») après vérification du relevé.
   Le navigateur ne confirme jamais un paiement. L'écran interroge le serveur toutes les 3 secondes.
5. **Paiement confirmé** : l'étudiant reçoit une notification, un reçu et son **code Keyer** d'entrée (`K-XXXX-XXXX`). Sa **carte membre** (identifiant STEP-Up de la Cohorte ou, à défaut, matricule `ETU-…`) vaut aussi code Keyer pour toutes les activités payées.
6. **À l'entrée**, l'accueil ouvre « Scanner les entrées », choisit l'activité et scanne (caméra) ou saisit le code :
   - vert : payé, entrée acceptée ;
   - orange : déjà entré (avec l'heure) ;
   - rouge : inconnu, non payé, participation annulée ou autre activité.
   Un code n'entre qu'une seule fois par activité.

## Règles

- **Qui crée une activité** : la Coordination et le super administrateur (tâches `coord.pay.view`, `coord.pay.manage`).
- **Qui scanne** : la Coordination et le super administrateur (tâche `coord.pay.scan`), plus tout compte STEP-Up ajouté à l'accueil de l'activité (CP, bénévoles…).
- **Places** : un paiement en attente retient une place 30 minutes.
- **Montant et monnaie** : figés dès qu'un paiement existe.
- **Remboursement** : pas d'automatisme. La Coordination « annule la participation » (le code Keyer n'est plus valable, l'étudiant est prévenu) et règle le remboursement ou le report au cas par cas.
- **Défaut de paiement** : l'administrateur retire des tâches à un étudiant (Utilisateurs → Gérer). Si l'activité liste ces tâches dans « Tâches rétablies au paiement », le paiement confirmé les rétablit tout seul.

## API (`/api/paiements/`)

| Méthode | Chemin | Qui | Rôle |
|---|---|---|---|
| GET | `mine/` | compte actif | carte membre, participations, reçus |
| GET | `a/<code>/` | compte actif | récapitulatif de l'activité et ma participation |
| POST | `a/<code>/pay/` | compte actif | ouvre un paiement `{method, operator, phone}` |
| GET | `p/<ref>/` | propriétaire | état du paiement, code Keyer une fois confirmé |
| POST | `p/<ref>/test/` | propriétaire, **mode test seulement** | simule la réponse de l'opérateur `{outcome: success\|fail}` |
| GET / POST | `scan/` | accueil | activités à scanner / contrôle `{activity, code}` |
| GET / POST | `admin/` | Coordination | liste / création d'activité |
| GET / PATCH | `admin/<id>/` | Coordination | détail et paiements / modification, clôture |
| POST | `admin/<id>/scanners/` | Coordination | ajoute ou retire `{email, remove}` un compte à l'accueil |
| POST | `admin/payments/<id>/confirm/` | Coordination | virement reçu |
| POST | `admin/payments/<id>/refund/` | Coordination | annule la participation |

## Passer à l'argent réel

Aujourd'hui `PAYMENTS_PROVIDER=test` : aucun argent ne circule, l'écran propose « Paiement réussi / refusé ».

Pour l'argent réel :
1. STEP-Up ouvre un **compte marchand** chez un agrégateur de paiement actif en RDC (Mobile Money de plusieurs opérateurs, éventuellement cartes).
2. Le prestataire est ajouté dans `paiements/providers.py` : `start()` envoie la demande à l'opérateur ; sa notification serveur à serveur (webhook, signature vérifiée) appelle `services.confirm()`.
3. Les clés vont **seulement** dans `deploy/.env` sur le serveur (`PAYMENTS_PROVIDER`, `PAYMENTS_*`), jamais dans le code ni sur GitHub.
4. Coordonnées du virement affichées aux étudiants : `PAYMENTS_BANK_HOLDER`, `PAYMENTS_BANK_NAME`, `PAYMENTS_BANK_ACCOUNT` dans `deploy/.env`.

## Caméra

Le scan utilise la caméra arrière du téléphone (`BarcodeDetector` quand le navigateur l'a, sinon la bibliothèque jsQR chargée depuis cdnjs). Le serveur autorise la caméra pour le site lui-même (`Permissions-Policy: camera=(self)`). Sans caméra, le code se saisit à la main.
