# Actualités et e-Valve : rôles, formats et affichage

Prototype : `SU.News`, `SU.Valve`, `SU.Files` (IndexedDB) dans `js/store.js` ; interfaces `NewsUI.page` et `NewsUI.valve` dans `js/news.js` ; styles dans `css/news.css`.
Routes : `#/actualites`, `#/actualites?id=…`, `#/e-valve?t=student|public`.

## 1. Matrice des droits (RBAC)

| Rôle (cahier des charges) | Rôle du prototype | Actualités | Student Valve | Public Valve |
|---|---|---|---|---|
| `STEPUP_COORDINATION` | `coordination` | **publier**, modifier, mettre à la une, supprimer, voir les brouillons | ✗ (aucun accès) | **publier**, épingler, retirer + lire |
| `UNIVERSITY_ADMIN` | `universite` | lire | **publier** pour son établissement, épingler, retirer + lire ses avis | lire |
| `CANDIDATE` (étudiant) | `etudiant` | lire | lire **uniquement** si `student.university_id === notice.university_id` | lire |
| `COMPANY` | `entreprise` | lire | ✗ | lire |
| `SuperAdmin` | `superadmin` | lire | ✗ | lire |

Le Super administrateur n’a aucun droit de publication : la consigne réserve la publication exclusivement à la Coordination, et la Student Valve exclusivement aux étudiants de l’établissement.

## 2. Schéma SQL (PostgreSQL)

```sql
CREATE TYPE news_category AS ENUM ('ANNONCE_OFFICIELLE','OPPORTUNITES','PARTENARIATS','EVENEMENTS','SUCCESS_STORY');
CREATE TYPE news_status   AS ENUM ('draft','published');

CREATE TABLE news (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  author_id     UUID NOT NULL REFERENCES users(id),
  category      news_category NOT NULL,
  title         VARCHAR(120) NOT NULL,
  excerpt       VARCHAR(220) NOT NULL,
  body          TEXT NOT NULL,
  cover_file_id UUID NULL REFERENCES stored_files(id),
  is_featured   BOOLEAN NOT NULL DEFAULT FALSE,
  status        news_status NOT NULL DEFAULT 'draft',
  event_date    DATE NULL,             -- catégorie EVENEMENTS
  event_place   VARCHAR(200) NULL,
  views         INTEGER NOT NULL DEFAULT 0,
  published_at  TIMESTAMPTZ NULL,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX news_list_idx ON news (status, published_at DESC);
CREATE INDEX news_featured_idx ON news (published_at DESC) WHERE is_featured AND status = 'published';
CREATE TABLE news_reads (news_id UUID REFERENCES news(id) ON DELETE CASCADE, user_id UUID REFERENCES users(id), read_at TIMESTAMPTZ DEFAULT now(), PRIMARY KEY (news_id, user_id));

CREATE TYPE valve_category AS ENUM ('STUDENT_VALVE','PUBLIC_VALVE');
CREATE TABLE stored_files (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  storage_key  TEXT NOT NULL,                 -- objet privé (S3/MinIO), jamais servi en direct
  original_name VARCHAR(255) NOT NULL,
  mime_type    VARCHAR(40) NOT NULL CHECK (mime_type IN ('application/pdf','image/jpeg','image/png','image/webp')),
  size_bytes   INTEGER NOT NULL CHECK (size_bytes > 0),
  sha256       CHAR(64) NOT NULL,
  uploaded_by  UUID NOT NULL REFERENCES users(id),
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE TABLE valve_notices (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  category      valve_category NOT NULL,
  university_id UUID NULL REFERENCES universities(id),
  title         VARCHAR(120) NOT NULL,
  description   VARCHAR(400) NULL,
  file_id       UUID NOT NULL REFERENCES stored_files(id),
  pinned        BOOLEAN NOT NULL DEFAULT FALSE,
  author_id     UUID NOT NULL REFERENCES users(id),
  downloads     INTEGER NOT NULL DEFAULT 0,
  published_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  -- Student Valve ⇒ université obligatoire ; Public Valve ⇒ aucune université
  CONSTRAINT valve_scope CHECK ((category = 'STUDENT_VALVE' AND university_id IS NOT NULL) OR (category = 'PUBLIC_VALVE' AND university_id IS NULL))
);
-- e-Valve : uniquement PDF et JPEG (les couvertures d'actualité acceptent aussi PNG/WebP)
CREATE OR REPLACE FUNCTION valve_file_format() RETURNS trigger AS $$
BEGIN
  IF (SELECT mime_type FROM stored_files WHERE id = NEW.file_id) NOT IN ('application/pdf','image/jpeg') THEN
    RAISE EXCEPTION 'e-Valve : formats autorisés .jpeg, .jpg, .pdf';
  END IF; RETURN NEW;
END $$ LANGUAGE plpgsql;
CREATE TRIGGER valve_file_format BEFORE INSERT OR UPDATE ON valve_notices FOR EACH ROW EXECUTE FUNCTION valve_file_format();
CREATE INDEX valve_student_idx ON valve_notices (university_id, pinned DESC, published_at DESC) WHERE category = 'STUDENT_VALVE';
CREATE INDEX valve_public_idx  ON valve_notices (pinned DESC, published_at DESC) WHERE category = 'PUBLIC_VALVE';
CREATE TABLE valve_reads (notice_id UUID REFERENCES valve_notices(id) ON DELETE CASCADE, user_id UUID REFERENCES users(id), read_at TIMESTAMPTZ DEFAULT now(), PRIMARY KEY (notice_id, user_id));
```

### Politique de visibilité (Row-Level Security, défense en profondeur)

```sql
ALTER TABLE valve_notices ENABLE ROW LEVEL SECURITY;
CREATE POLICY valve_read ON valve_notices FOR SELECT USING (
  category = 'PUBLIC_VALVE'
  OR (category = 'STUDENT_VALVE'
      AND current_setting('app.role') IN ('CANDIDATE','UNIVERSITY_ADMIN')
      AND university_id = current_setting('app.university_id')::uuid)
);
CREATE POLICY valve_write_student ON valve_notices FOR ALL USING (
  category = 'STUDENT_VALVE' AND current_setting('app.role') = 'UNIVERSITY_ADMIN' AND university_id = current_setting('app.university_id')::uuid);
CREATE POLICY valve_write_public ON valve_notices FOR ALL USING (
  category = 'PUBLIC_VALVE' AND current_setting('app.role') = 'STEPUP_COORDINATION');
```

## 3. Endpoints

| Méthode | Route | Rôles | Remarques |
|---|---|---|---|
| `GET` | `/api/news?category=&q=&page=` | connectés | Publiées uniquement (+ brouillons pour la Coordination). |
| `GET` | `/api/news/featured` | connectés | `is_featured` et publiées, 6 au plus, pour le carrousel. |
| `GET` | `/api/news/{id}` | connectés | Incrémente `views`, enregistre la lecture. |
| `POST` | `/api/news` | `STEPUP_COORDINATION` | `multipart` : champs + `cover` facultatif (JPEG/PNG/WebP, 4 Mo). |
| `PATCH` | `/api/news/{id}` | `STEPUP_COORDINATION` | Champs partiels, `is_featured`, `status`. |
| `DELETE` | `/api/news/{id}` | `STEPUP_COORDINATION` | Supprime aussi la couverture. |
| `GET` | `/api/valve/student` | `CANDIDATE`, `UNIVERSITY_ADMIN` | Filtre serveur : `university_id = user.university_id`. Tout autre rôle reçoit `403`. |
| `GET` | `/api/valve/public` | connectés | |
| `POST` | `/api/valve/student` | `UNIVERSITY_ADMIN` | `university_id` imposé par le serveur depuis le compte, jamais lu dans la requête. |
| `POST` | `/api/valve/public` | `STEPUP_COORDINATION` | |
| `PATCH` | `/api/valve/{id}` | émetteur | `pinned`, titre, description. |
| `DELETE` | `/api/valve/{id}` | émetteur | |
| `GET` | `/api/valve/{id}/file?disposition=inline\|attachment` | selon la visibilité | Droits **revérifiés à chaque appel** ; réponse en flux avec `Content-Type` exact, `X-Content-Type-Options: nosniff`, `Content-Disposition`, `Cache-Control: private, no-store`. Accès refusé → `403` + entrée d’audit. Aucune URL publique ni URL directe du stockage. |

## 4. Contrôle des fichiers e-Valve (côté serveur, en plus du contrôle dans le navigateur)

1. Extension `.jpeg`, `.jpg` ou `.pdf`, sans tenir compte de la casse.
2. Signature binaire : `FF D8 FF` pour un JPEG, `%PDF-` pour un PDF. Le type MIME annoncé par le navigateur ne suffit pas.
3. Taille : de 1 octet à 10 Mo.
4. Le nom est nettoyé et le fichier stocké sous un identifiant aléatoire. Recommandé : antivirus (ClamAV) et suppression des métadonnées EXIF des JPEG.
5. Visionneuse : le PDF s’affiche dans un `<iframe>` (ou PDF.js) et le JPEG dans un `<img>` avec zoom. Les deux s’ouvrent depuis l’URL protégée `inline`, et le bouton « Télécharger » utilise `attachment`.

Le prototype applique les étapes 1 à 3 dans `SU.Valve.check()` et revérifie la visibilité dans `SU.Valve.file()`.

## 5. Interface

- **Actualités** :
  - Carrousel « À la une » : fondu et zoom lent, lecture automatique de 6 s avec barre de progression, pause au survol, au focus ou quand l’onglet est masqué.
  - Navigation du carrousel : flèches, pagination, flèches du clavier, glisser sur mobile, compteur 01 / 03.
  - En dessous : filtres par type avec compteurs, recherche, grille de cartes animée, puis vue article avec temps de lecture, bloc événement exportable en `.ics` et « À lire aussi ».
  - La Coordination dispose de l’éditeur (panneau latéral), des brouillons, de « Mettre à la une » et de la suppression.
- **e-Valve** :
  - Onglets Student Valve (avec le sigle de l’établissement) et Public Valve, chacun avec son nombre d’avis nouveaux.
  - Un bandeau rappelle qui peut voir les avis de l’onglet.
  - Filtres : tous les formats, PDF, JPEG.
  - Avis en cartes : épinglés en tête, miniature JPEG ou page PDF stylisée, badge « Nouveau ».
  - Visionneuse plein écran avec avis précédent et suivant, et bouton de téléchargement.
  - Dépôt par glisser-déposer ; le format est vérifié avant l’envoi.
- **Badges du menu** :
  - e-Valve : avis jamais ouverts.
  - Actualités : publications de moins de 14 jours non lues.

## Troisième valve : « Mon auditoire »

Valve d'une promotion (auditoire) pour **une année académique** : du 1er octobre au 30 septembre.
Ensuite l'auditoire, ses avis et leurs fichiers sont supprimés (purge au démarrage de l'application et
à chaque consultation : un avis expiré n'est plus jamais servi).

| Action | Qui | Effet |
|---|---|---|
| Créer l'auditoire de sa promotion | étudiant sans auditoire cette année | il en devient **chef de promotion** |
| Inviter par e-mail | chef | l'étudiant reçoit une notification et un lien `#/e-valve?t=auditoire&inv=…` ; il accepte ou décline |
| Partager un lien d'invitation | chef | `#/e-valve?t=auditoire&join=…` : un étudiant du même établissement rejoint directement ; « Renouveler le lien » invalide l'ancien |
| Demander l'accès | étudiant (auditoire choisi dans la liste, ou e-mail du chef) | le chef reçoit un lien `#/e-valve?t=auditoire&req=…` et **confirme et active** l'accès, ou refuse |
| Publier / épingler / retirer un avis | chef uniquement | avis PDF/JPEG visibles des seuls membres ; notification aux membres |
| Retirer un membre, nommer un autre chef | chef | — |
| Quitter l'auditoire | membre (le chef transmet d'abord son rôle) | — |

Contrôles : un seul auditoire par étudiant et par année ; uniquement des étudiants du même établissement ;
l'accès aux fichiers est revérifié à chaque lecture (`Valve.file`). Code : `store.js > Auditoire`,
écran `src/pages/Auditoire.jsx`, onglet dans `src/pages/News.jsx > Valve`.
