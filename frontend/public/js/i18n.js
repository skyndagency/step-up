/* ─────────────────────────────────────────────────────────────
   STEP-Up · langue de l'interface (Français / English / العربية / 中文)
   Le texte source de l'application est en français. Dans les autres langues, ce module
   traduit les textes d'interface connus (dictionnaire + règles), y compris
   ceux rendus après coup (MutationObserver). Les données saisies par les
   utilisateurs (noms, offres, messages) ne sont jamais traduites.
   API : SUi18n.lang, SUi18n.set("fr"|"en"|"ar"|"zh"), SUi18n.t("texte FR"), SUi18n.toggle(), SUi18n.langs
   Arabe : la page passe en dir="rtl" (mise en page miroir).
   ───────────────────────────────────────────────────────────── */
(function () {
  const KEY = "stepup.lang";
  const EN = {
    // navigation et coquille
    "Tableau de bord": "Dashboard", "Messagerie": "Messages", "Mon profil": "My profile", "Profil": "Profile",
    "Actualités": "News", "e-Valve": "e-Board", "Voir le site": "View site", "Accueil": "Home", "Messages": "Messages",
    "Se déconnecter": "Sign out", "Menu": "Menu", "Le site": "Website", "Plus": "More", "Retour au site public": "Back to public site",
    "Navigation de l’espace": "Workspace navigation", "Navigation mobile": "Mobile navigation",
    "Candidature Cohorte 1": "Cohort 1 application", "Mon CV": "My CV", "Mon stage académique": "My academic internship",
    "Offres et candidatures": "Jobs & applications", "Mes rendez-vous": "My appointments", "Mes offres": "My job offers",
    "Candidatures reçues": "Received applications", "Agenda": "Calendar", "Stagiaires et cotations": "Interns & grades",
    "Messagerie établissements": "Institutions messages", "Codes de stage": "Internship codes", "Cotations reçues": "Received grades",
    "Messagerie maîtres de stage": "Internship supervisors messages", "Sélection Cohorte 1": "Cohort 1 selection",
    "Candidatures emploi": "Job applications", "Agenda des rendez-vous": "Appointments calendar", "Administration": "Administration",
    "Vue d’ensemble": "Overview", "Utilisateurs": "Users", "Référentiels": "Reference data", "Journal d’audit": "Audit log",
    "Paramètres": "Settings", "Information": "Information", "Personnel": "Personal", "Mon espace": "My workspace",
    // rôles et statuts
    "Super administrateur": "Super administrator", "Coordination": "Coordination", "Étudiant": "Student", "Entreprise": "Company",
    "Université / Institut": "University / Institute", "Actif": "Active", "En attente": "Pending", "Suspendu": "Suspended",
    "Compte suspendu": "Account suspended", "Rôle modifié": "Role changed", "Compte validé": "Account approved",
    // actions communes
    "Enregistrer": "Save", "Annuler": "Cancel", "Fermer": "Close", "Valider": "Approve", "Refuser": "Reject", "Modifier": "Edit",
    "Supprimer": "Delete", "Envoyer": "Send", "Rechercher": "Search", "Effacer": "Clear", "Télécharger": "Download", "Aperçu": "Preview",
    "Exporter CSV": "Export CSV", "Exporter en PDF": "Export as PDF", "Publier": "Publish", "Clôturer": "Close offer", "Dupliquer": "Duplicate",
    "Postuler": "Apply", "Examiner": "Review", "Évaluer": "Assess", "Détail": "Details", "Précédent": "Previous", "Suivant": "Next",
    "Tout sélectionner": "Select all", "Réinitialiser": "Reset", "Actions": "Actions", "Nouveau": "New", "Nouveau message": "New message",
    "Nouvel utilisateur": "New user", "Publier un avis": "Post a notice", "Publier une actualité": "Publish news", "Lire l’article": "Read article",
    "Retirer l’avis": "Remove notice", "Épingler en tête": "Pin to top", "Désépingler": "Unpin", "Déplier": "Expand", "Journal": "Log",
    "Tout le journal": "Full log", "Ouvrir la messagerie": "Open messages", "Connecter ma boîte": "Connect my mailbox",
    "Connecter ma boîte mail": "Connect my mailbox", "Déconnecter": "Disconnect", "Revenir au relais": "Back to relay",
    "Changer le mot de passe": "Change password", "Ajouter une université": "Add a university", "Ajouter au lot": "Add to batch",
    "Voir tous les rendez-vous": "See all appointments", "Ajouter à mon agenda (.ics)": "Add to my calendar (.ics)",
    "Mois précédent": "Previous month", "Mois suivant": "Next month", "Voir le suivi": "View tracking", "Écrire à la Coordination": "Write to Coordination",
    "Mettre à jour mon CV": "Update my CV", "Versions": "Versions", "Partager": "Share",
    // messagerie
    "Boîte de réception": "Inbox", "Envoyés": "Sent", "Corbeille": "Trash", "Vos messages partent de": "Your messages are sent from",
    "Sélectionnez un message pour le lire.": "Select a message to read it.", "Rechercher un message": "Search messages",
    "Aucun message": "No messages", "Derniers messages": "Latest messages", "message non lu": "unread message",
    "messages non lus": "unread messages", "Messagerie e-mail": "E-mail", "via le relais STEP-Up": "via the STEP-Up relay",
    "Non connecté": "Not connected", "Non connectée": "Not connected", "Envoi via le relais STEP-Up": "Sent via the STEP-Up relay",
    "Relais STEP-Up": "STEP-Up relay", "Utilisé par défaut": "Used by default", "Hier": "Yesterday", "Jamais": "Never",
    // profil et formulaires
    "Mon compte": "My account", "Informations": "Information", "Prénom": "First name", "Nom": "Last name", "Nom complet": "Full name",
    "Adresse e-mail": "E-mail address", "E-mail": "E-mail", "Téléphone": "Phone", "Ville": "City", "Adresse": "Address",
    "Sécurité": "Security", "Mot de passe actuel": "Current password", "Nouveau mot de passe": "New password", "Confirmer": "Confirm",
    "Compte créé": "Account created", "Dernière connexion": "Last sign-in", "Pays de résidence": "Country of residence",
    "Rechercher un pays…": "Search a country…", "Rechercher ou saisir une ville…": "Search or type a city…",
    "Ville absente ? Tapez-la puis validez.": "City missing? Type it and confirm.", "Statut": "Status", "Rôle": "Role",
    "Identifiant": "ID", "Boîte mail": "Mailbox", "Inscription": "Sign-up", "Utilisateur": "User", "Établissement": "Institution",
    "Filière": "Field of study", "Niveau": "Level", "Localisation": "Location", "Proposé": "Proposed", "Date": "Date",
    "Auteur": "Author", "Action": "Action", "Cible": "Target", "Référence": "Reference", "Offre": "Offer", "Reçue": "Received",
    "Vérification": "Verification", "Suivi entreprise": "Company follow-up", "Candidat": "Candidate", "Dossier": "File",
    "Volets": "Tracks", "Étape": "Stage", "Score moyen": "Average score", "Déposé": "Submitted", "Lettre": "Letter",
    "Langues": "Languages", "Compétences": "Skills", "Références": "References", "Photo passeport": "Passport photo",
    "Parcours académique": "Academic background", "Expériences professionnelles et stages": "Work experience & internships",
    "Projets et publications": "Projects & publications", "Couleur personnalisée": "Custom colour", "Modèle": "Template", "Couleur": "Colour",
    // listes, filtres et statuts métier
    "Tous": "All", "Toutes": "All", "Tous les statuts": "All statuses", "Tous les rôles": "All roles", "Toutes les actions": "All actions",
    "Toutes les offres": "All offers", "Tous les formats": "All formats", "Filtrer par rôle": "Filter by role", "Filtrer par statut": "Filter by status",
    "Filtrer par offre": "Filter by offer", "À valider": "To approve", "À traiter": "To process", "À examiner": "To review",
    "Entretien": "Interview", "Admis": "Admitted", "Liste d’attente": "Waiting list", "Non retenus": "Not selected", "Délibération": "Deliberation",
    "Dossier déposé": "File submitted", "Complément demandé": "More information requested", "Transmises": "Forwarded",
    "Non transmises": "Not forwarded", "Publiée": "Published", "candidatures": "applications", "transmises": "forwarded", "retenues": "selected",
    "Candidatures": "Applications", "Universités": "Universities", "Filières": "Fields of study", "Villes ajoutées": "Added cities",
    "Stage académique": "Academic internship", "Stage professionnel": "Professional internship", "Premier emploi": "First job",
    "Opportunités": "Opportunities", "Annonce officielle": "Official announcement", "Partenariats": "Partnerships", "Événements": "Events",
    "À la une": "Featured", "En pause": "Paused", "Rechercher une actualité": "Search news", "Rechercher un avis": "Search notices",
    "Tableau d’affichage numérique": "Digital notice board", "Images JPEG": "JPEG images", "Avis publics de la Coordination STEP-Up": "Public notices from STEP-Up Coordination",
    "Avis réservés aux étudiants de votre établissement.": "Notices reserved for students of your institution.",
    // tableaux de bord existants
    "utilisateurs": "users", "comptes actifs": "active accounts", "en attente de validation": "awaiting approval",
    "comptes suspendus": "suspended accounts", "Répartition par rôle": "Breakdown by role", "Boîtes mail connectées": "Connected mailboxes",
    "Activité récente": "Recent activity", "Prochaines étapes": "Next steps", "Gestion des comptes, des accès et de la messagerie.": "Accounts, access and messaging management.",
    "Identifiant STEP-Up": "STEP-Up ID", "Compte étudiant": "Student account", "Compte coordination": "Coordination account",
    "Compléter mon CV en ligne": "Complete my online CV", "Ajouter mon numéro de téléphone": "Add my phone number",
    "Candidater à la Cohorte 1": "Apply to Cohort 1", "Postuler à une offre d’emploi": "Apply to a job offer",
    "Préparer les short-lists entreprises": "Prepare company short-lists", "Pointer la présence des ateliers": "Record workshop attendance",
    "Inscriptions ouvertes": "Registrations open", "Validation des comptes entreprise": "Company account approval",
    "API de messagerie": "Messaging API", "Données de démonstration": "Demo data", "Mode démonstration": "Demo mode",
    "Inscriptions": "Registrations", "Validation des entreprises": "Company approval",
    // connexion / inscription
    "Connexion": "Sign in", "Se connecter": "Sign in", "Créer un compte": "Create an account", "Mot de passe": "Password",
    "Mot de passe oublié ?": "Forgot password?", "Mot de passe oublié": "Forgot password", "Rester connecté sur cet appareil": "Stay signed in on this device",
    "Comptes de démonstration": "Demo accounts", "Confirmer le mot de passe": "Confirm password", "Créer mon compte": "Create my account",
    "Envoyer le lien": "Send the link", "Retour à la connexion": "Back to sign in", "Retour au site": "Back to site", "Parcourir le site": "Browse the site",
    "Changer de profil": "Change profile", "Vos informations": "Your information", "Raison sociale": "Company name", "Adresse du siège": "Head office address",
    "Étudiant ou jeune diplômé": "Student or recent graduate", "Entreprise partenaire": "Partner company", "(facultatif)": "(optional)",
    "Visiteur ? Aucun compte n’est nécessaire.": "Visitor? No account needed.", "Compte créé.": "Account created.",
    "Étudiants, entreprises, Coordination et administration.": "Students, companies, Coordination and administration.",
    "Choisissez votre profil. Les comptes Coordination sont créés par l’administration.": "Choose your profile. Coordination accounts are created by the administration.",
    "Candidater à la Cohorte, postuler aux offres, déposer des projets.": "Apply to the Cohort, apply to job offers, submit projects.",
    "Publier des offres, recevoir des short-lists. Validation par le Super administrateur.": "Post job offers, receive short-lists. Approval by the Super administrator.",
    "8 caractères minimum, avec au moins une lettre et un chiffre.": "At least 8 characters, with at least one letter and one digit.",
    "De l’amphi": "From lecture hall", "à l’emploi.": "to employment.",
    // nouveautés industrielles (shell, panneau droit, tableau de bord)
    "Mode lecture": "Reading mode", "Quitter le mode lecture": "Exit reading mode", "Langue": "Language", "Plein écran": "Full screen",
    "Panneau de contrôle": "Control panel", "Masquer le panneau": "Hide panel", "Afficher le panneau": "Show panel",
    "État du système": "System status", "En ligne": "Online", "Hors ligne": "Offline", "API connectée": "API connected",
    "Mode local (navigateur)": "Local mode (browser)", "Stockage utilisé": "Storage used", "Dernière mise à jour": "Last update",
    "Alertes": "Alerts", "Aucune alerte": "No alerts", "Actions rapides": "Quick actions", "Activité en direct": "Live activity",
    "Indicateurs clés": "Key indicators", "Période": "Period", "7 jours": "7 days", "30 jours": "30 days", "90 jours": "90 days",
    "Actualisation auto": "Auto-refresh", "Actualiser": "Refresh", "Imprimer le rapport": "Print report", "Exporter les KPI (CSV)": "Export KPIs (CSV)",
    "Inscriptions sur la période": "Sign-ups over the period", "Candidatures sur la période": "Applications over the period",
    "Entonnoir de recrutement": "Recruitment funnel", "Déposées": "Submitted", "Transmises aux entreprises": "Forwarded to companies",
    "Entretiens": "Interviews", "Retenues": "Selected", "Taux de transmission": "Forwarding rate", "Taux de succès": "Success rate",
    "Délai moyen de traitement": "Average processing time", "Comptes en attente": "Pending accounts", "Rectifications en attente": "Pending corrections",
    "Messages non lus": "Unread messages", "Offres ouvertes": "Open offers", "Codes de stage actifs": "Active internship codes",
    "Cotations à valider": "Grades to approve", "vs période précédente": "vs previous period", "Vue 3D · flux du programme": "3D view · programme flow",
    "Vue 3D indisponible (WebGL non pris en charge).": "3D view unavailable (WebGL not supported).", "Pause": "Pause", "Lecture": "Play",
    "Comptes": "Accounts", "jours": "days", "j": "d", "Source": "Source", "Mo": "MB",
    "Établissements à valider": "Institutions to approve", "Candidatures à examiner": "Applications to review",
    "Comptes verrouillés (échecs de connexion)": "Locked accounts (failed sign-ins)", "Nouvelles candidatures reçues": "New applications received",
    "Demandes d’autorisation de stage": "Internship authorisation requests", "Demandes d’autorisation": "Authorisation requests",
    "Candidatures à compléter": "Applications to complete", "Mot de passe temporaire à changer": "Temporary password to change",
    "API Django · données serveur": "Django API · server data",
    "Sécurité & sessions": "Security & sessions", "Surveillance des accès": "Access monitoring", "En ligne maintenant": "Online now",
    "Connexions échouées": "Failed sign-ins", "Inscriptions échouées": "Failed sign-ups", "Comptes à traiter": "Accounts to handle",
    "activité depuis moins de 2 min": "active in the last 2 min", "Sessions": "Sessions", "Tentatives échouées": "Failed attempts",
    "Appareil · système · navigateur": "Device · system · browser", "Début": "Start", "Dernière activité": "Last activity",
    "Durée": "Duration", "État": "State", "En ligne": "Online", "Terminée": "Ended", "Inactive": "Idle", "Révoquer": "Revoke",
    "Identifiant saisi": "Identifier entered", "Motif du refus": "Reason", "Appareil · navigateur": "Device · browser", "Compte": "Account",
    "Compte actif": "Active account", "Aucun compte": "No account",
    "Déverrouiller": "Unlock", "Réactiver": "Reactivate", "Activer": "Activate", "Suspendre": "Suspend", "Supprimer définitivement": "Delete permanently",
    "Verrouillé": "Locked", "suspendus, en attente ou verrouillés": "suspended, pending or locked", "Filtrer par e-mail ou nom": "Filter by e-mail or name",
    "Source : API Django (serveur)": "Source: Django API (server)", "Source : mode local (ce navigateur)": "Source: local mode (this browser)",
    "Aucune session sur la période.": "No sessions in this period.",
    "Aucune tentative échouée sur la période.": "No failed attempts in this period.", "Aucun compte à traiter.": "No accounts to handle.",
    "Mot de passe incorrect": "Wrong password", "Compte inconnu": "Unknown account", "Compte verrouillé": "Account locked",
    "Compte en attente de validation": "Account awaiting approval", "Déconnexion": "Sign-out",
    "Qui est en ligne, qui échoue à se connecter ou à s’inscrire, et les actions à mener sur chaque compte. Les mots de passe saisis ne sont jamais enregistrés.":
      "Who is online, who fails to sign in or sign up, and what to do with each account. Entered passwords are never stored.",
    "Ordinateur": "Desktop", "Tablette": "Tablet", "Autre": "Other",
    "Indicatif du pays": "Country calling code", "Numéro attendu": "Expected number", "ou": "or",
    "chiffres après l’indicatif": "digits after the code", "Numéro incomplet ou trop long.": "Number incomplete or too long.",
    "Les étudiants et entreprises peuvent créer un compte depuis la page de connexion.": "Students and companies can create an account from the sign-in page.",
    "Les nouveaux comptes entreprise restent « en attente » jusqu’à validation.": "New company accounts stay “pending” until approved.",
    "Remettre tous les comptes, messages et le journal à l’état initial. Vous serez déconnecté.": "Reset all accounts, messages and the log to their initial state. You will be signed out.", "Mes candidatures": "My applications", "Candidatures reçues": "Received applications",
    "Retenues": "Selected", "Utilisateurs": "Users", "Taux de transmission": "Forwarding rate", "Taux de succès": "Success rate",
    "Faible mot de passe.": "Weak password.", "Correct mot de passe.": "Fair password.", "Bon mot de passe.": "Good password.", "Excellent mot de passe.": "Excellent password.",
    "8 caractères minimum": "8 characters minimum", "une lettre": "a letter", "un chiffre": "a digit",
    "J’accepte les conditions d’utilisation de la plateforme STEP-Up et le traitement de mes données pour le programme.": "I accept the STEP-Up platform terms of use and the processing of my data for the programme.",
    // mot de passe en direct
    "Les mots de passe correspondent.": "Passwords match.", "Les mots de passe ne correspondent pas.": "Passwords do not match.",
    "8 caractères minimum": "At least 8 characters", "Au moins une lettre": "At least one letter", "Au moins un chiffre": "At least one digit",
  };
  // Textes ajoutés avec la connexion Google
  Object.assign(EN, {
    "Continuer avec Google": "Continue with Google", "Google : à configurer": "Google: to be configured", "Chargement…": "Loading…",
    "Définir un mot de passe": "Set a password",
    "Compte Google : définissez un mot de passe pour pouvoir aussi vous connecter par e-mail.": "Google account: set a password to also sign in by e-mail.",
  });

  Object.assign(EN, {
    // Écrans ajoutés depuis (navigation, CV, offres, stages, cohorte) — table commune FR/EN/AR/ZH
    "Activité": "Activity",
    "Commun": "Shared",
    "Offres": "Jobs",
    "Cohorte 1": "Cohort 1",
    "Rendez-vous": "Appointments",
    "Stagiaires": "Interns",
    "Établissements": "Institutions",
    "Cotations": "Grades",
    "Maîtres de stage": "Internship supervisors",
    "Stage": "Internship",
    "Actualités STEP-Up": "STEP-Up news",
    "Espace étudiant": "Student area",
    "ou avec votre e-mail": "or with your e-mail",
    "Rester connecté": "Stay signed in",
    "Pas encore de compte ?": "No account yet?",
    "ou remplissez le formulaire": "or fill in the form",
    "· facultatif": "· optional",
    "Pays": "Country",
    "Université / Institut supérieur": "University / Higher institute",
    "8 caractères": "8 characters",
    "J’accepte les conditions d’utilisation.": "I accept the terms of use.",
    "Déjà inscrit ?": "Already registered?",
    "Recevez un lien de réinitialisation.": "Receive a reset link.",
    "Afficher le mot de passe": "Show password",
    "Masquer le mot de passe": "Hide password",
    "Type de compte": "Account type",
    "Nom ou sigle (ex. UNIKIN, ISC…)": "Name or acronym (e.g. UNIKIN, ISC…)",
    "Tapez pour filtrer…": "Type to filter…",
    "Commencez à taper…": "Start typing…",
    "Connexion Google à activer : GOOGLE_CLIENT_ID dans backend/.env": "Google sign-in to enable: GOOGLE_CLIENT_ID in backend/.env",
    "aujourd’hui": "today",
    "hier": "yesterday",
    "à l’instant": "just now",
    "Actifs": "Active",
    "Appareil": "Device",
    "Aucun message.": "No messages.",
    "Aucune tentative refusée.": "No refused attempts.",
    "Connexions refusées": "Refused sign-ins",
    "Inscriptions refusées": "Refused sign-ups",
    "Tentatives refusées": "Refused attempts",
    "Les mots de passe saisis ne sont jamais enregistrés.": "Entered passwords are never stored.",
    "Contrôle": "Control",
    "Courant": "Fluent",
    "Demandes": "Requests",
    "Groupes": "Groups",
    "Groupe": "Group",
    "Historique": "History",
    "Rectifications": "Corrections",
    "Reçus": "Received",
    "Rien à signaler": "Nothing to report",
    "Serveur": "Server",
    "Système": "System",
    "Suspendus": "Suspended",
    "Sélectionnez un message.": "Select a message.",
    "Tout est à jour.": "Everything is up to date.",
    "Tout voir": "See all",
    "Voir": "View",
    "Écrire": "Write",
    "Brouillons": "Drafts",
    "Remet tout à l’état initial.": "Resets everything to its initial state.",
    "Envoi des e-mails": "E-mail sending",
    "Connecter Gmail": "Connect Gmail",
    "Envoyer depuis votre boîte Gmail": "Send from your Gmail mailbox",
    "Utilisé par défaut · réponses vers votre adresse": "Used by default · replies to your address",
    "Indicateurs": "Indicators",
    "Navigation": "Navigation",
    "Filtrer": "Filter",
    "Type": "Type",
    "Votre message": "Your message",
    "Votre message… (Entrée pour envoyer, Maj+Entrée pour un saut de ligne)": "Your message… (Enter to send, Shift+Enter for a new line)",
    "E-mail ou nom": "E-mail or name",
    "Nom, e-mail, identifiant": "Name, e-mail, ID",
    "Nom, référence, établissement": "Name, reference, institution",
    "Candidat, offre, référence": "Candidate, offer, reference",
    "Étudiant, entreprise, stage": "Student, company, internship",
    "Rechercher un dossier": "Search a file",
    "Candidatures / Inscriptions": "Applications / Sign-ups",
    "STEP-Up, retour au site": "STEP-Up, back to site",
    "STEP-Up, accueil": "STEP-Up, home",
    "Sélectionner": "Select",
    "Lot": "Batch",
    "Type de contrat": "Contract type",
    "Filtrer par type d’actualité": "Filter by news type",
    "Actualités à la une": "Featured news",
    "Actualité précédente": "Previous news",
    "Actualité suivante": "Next news",
    "Choisir une actualité": "Choose a news item",
    "min de lecture": "min read",
    "Annonces, opportunités et événements du programme.": "Programme announcements, opportunities and events.",
    "Avis officiels PDF ou JPEG, à consulter ou télécharger.": "Official notices in PDF or JPEG, to view or download.",
    "Nouvelle": "New",
    "pays référencés.": "countries listed.",
    "comptes": "accounts",
    "A · Identité et coordonnées": "A · Identity and contact details",
    "B · Parcours académique": "B · Academic background",
    "C · Volets visés": "C · Targeted tracks",
    "D · Compétences, langues et expériences": "D · Skills, languages and experience",
    "E · Pièces justificatives": "E · Supporting documents",
    "F · Motivation et engagement": "F · Motivation and commitment",
    "Afficher la photo sur le CV": "Show photo on CV",
    "Aperçu en direct ·": "Live preview ·",
    "Autres langues": "Other languages",
    "Avancé": "Advanced",
    "Intermédiaire": "Intermediate",
    "Débutant": "Beginner",
    "Langue maternelle": "Native language",
    "Classique académique": "Academic classic",
    "Minimaliste": "Minimalist",
    "Moderne corporate": "Modern corporate",
    "Coins arrondis": "Rounded corners",
    "Rectangulaire": "Rectangular",
    "Forme du cadre": "Frame shape",
    "Descendre la section": "Move section down",
    "Monter la section": "Move section up",
    "Masquer la section": "Hide section",
    "Afficher la section": "Show section",
    "Glisser pour réorganiser": "Drag to reorder",
    "Importer une photo passeport": "Upload a passport photo",
    "Importer une photo": "Upload a photo",
    "Modèle de CV": "CV template",
    "Mon CV en ligne": "My online CV",
    "Profil / résumé": "Profile / summary",
    "Titre professionnel": "Professional title",
    "Expériences": "Experience",
    "Liens": "Links",
    "Naissance": "Birth",
    "Nationalité(s)": "Nationality(ies)",
    "Sexe": "Sex",
    "Féminin": "Female",
    "Masculin": "Male",
    "Téléphone / WhatsApp": "Phone / WhatsApp",
    "Année académique": "Academic year",
    "Faculté / département": "Faculty / department",
    "Résultat / mention": "Result / honours",
    "Mention": "Honours",
    "Promotion": "Year group",
    "Portrait 3:4 (35 × 45 mm), fond clair, visage de face. JPG, PNG ou WebP · 5 Mo max · 300 × 400 px min. Déposez aussi l’image sur le cadre.": "3:4 portrait (35 × 45 mm), light background, face forward. JPG, PNG or WebP · 5 MB max · 300 × 400 px min. You can also drop the image on the frame.",
    "Disponibilité": "Availability",
    "Motivation": "Motivation",
    "Ma candidature": "My application",
    "Mon formulaire": "My form",
    "Candidature": "Application",
    "Choix principal (1)": "First choice (1)",
    "Choix secondaire (2)": "Second choice (2)",
    "Diplômé(e) (moins de 12 mois)": "Graduate (less than 12 months)",
    "Jeune diplômé (moins de 12 mois)": "Recent graduate (less than 12 months)",
    "Offres disponibles": "Available offers",
    "Offre active": "Active offer",
    "Nouvelle offre": "New offer",
    "Gérer mes offres": "Manage my offers",
    "Créez, publiez, puis clôturez vos offres d’emploi et de stage.": "Create, publish, then close your job and internship offers.",
    "Publiées": "Published",
    "Clôturées": "Closed",
    "Missions et profil recherché": "Duties and desired profile",
    "Niveau minimum :": "Minimum level:",
    "Chaque candidature est vérifiée par la Coordination avant d’être transmise, avec votre CV en ligne.": "Each application is checked by Coordination before being forwarded, with your online CV.",
    "En examen": "Under review",
    "En vérification par la Coordination": "Being checked by Coordination",
    "Entretien planifié": "Interview scheduled",
    "Retenu par l’entreprise": "Selected by the company",
    "Non retenue": "Not selected",
    "Rejetée": "Rejected",
    "Validée": "Approved",
    "Transmise · verrouillée": "Forwarded · locked",
    "transmise": "forwarded",
    "Présélection documentaire": "Document pre-selection",
    "Entretien & test": "Interview & test",
    "Entretien & test pratique": "Interview & practical test",
    "Passage en délibération": "Moved to deliberation",
    "Dépôt": "Submission",
    "Dossiers déposés": "Files submitted",
    "En entretien / délibération": "In interview / deliberation",
    "Admis en Cohorte 1": "Admitted to Cohort 1",
    "Pièces justificatives incomplètes": "Incomplete supporting documents",
    "Présélection validée · convoqué(e) à l’entretien": "Pre-selection approved · invited to interview",
    "Vérifiez chaque dossier avant transmission ; l’entreprise ne voit que les candidatures validées.": "Check each file before forwarding; the company only sees approved applications.",
    "Profils vérifiés par la Coordination STEP-Up. Glissez une carte pour changer son statut.": "Profiles checked by STEP-Up Coordination. Drag a card to change its status.",
    "Déposez une carte ici": "Drop a card here",
    "Comité de sélection ·": "Selection committee ·",
    "Dépôt, présélection, entretien, délibération. Seuil": "Submission, pre-selection, interview, deliberation. Threshold",
    "Étudiants et jeunes diplômés de toute la RDC : déposez votre dossier en ligne, CV et pièces jointes compris.": "Students and recent graduates from across the DRC: submit your file online, including CV and attachments.",
    "✓ Déclaration sur l’honneur acceptée": "✓ Sworn statement accepted",
    "Recrutement": "Recruitment",
    "Suivi": "Tracking",
    "Décliner": "Decline",
    "En attente de réponse": "Awaiting reply",
    "en attente de votre réponse": "awaiting your reply",
    "Note de convocation": "Invitation note",
    "Rendez-vous planifiés avec vos candidats, partagés avec chacun.": "Appointments scheduled with your candidates, shared with each of them.",
    "Entretiens et convocations fixés par les entreprises.": "Interviews and invitations set by companies.",
    "Tous les rendez-vous planifiés par les entreprises.": "All appointments scheduled by companies.",
    "Demande envoyée": "Request sent",
    "Autorisations de stage académique": "Academic internship authorisations",
    "Codes de stage académique": "Academic internship codes",
    "Codes actifs": "Active codes",
    "Code généré · lettre disponible": "Code generated · letter available",
    "Cotation": "Grade",
    "Cotations de stage reçues": "Internship grades received",
    "Cotations reçues par lots. Une cotation transmise est verrouillée : toute correction passe par une rectification.": "Grades received in batches. A forwarded grade is locked: any correction goes through a correction request.",
    "Coter": "Grade",
    "À coter": "To grade",
    "Demander une rectification": "Request a correction",
    "Demandes d’autorisation à valider": "Authorisation requests to approve",
    "Derniers lots reçus": "Latest batches received",
    "Lots reçus": "Batches received",
    "Entreprise · stage": "Company · internship",
    "Entreprises choisies": "Chosen companies",
    "Entreprises demandées": "Requested companies",
    "En attente de validation du Département des stages": "Awaiting approval from the Internship Department",
    "En attente du Département des stages de": "Awaiting the Internship Department of",
    "Validation du Département des stages": "Internship Department approval",
    "Générer un code de stage": "Generate an internship code",
    "Valider & générer le code": "Approve & generate the code",
    "Valider le stage": "Approve the internship",
    "Stage validé": "Internship approved",
    "Maître de stage": "Internship supervisor",
    "Note": "Grade",
    "Note /20": "Grade /20",
    "Notez sur 20 (savoir-être /8, compétences /8, initiative /4), puis envoyez par lot. Une cotation transmise est verrouillée.": "Grade out of 20 (soft skills /8, skills /8, initiative /4), then send by batch. A forwarded grade is locked.",
    "Mentions : ≥ 18 la plus grande distinction · ≥ 16 grande distinction · ≥ 14 distinction · ≥ 10 satisfaction · < 10 ajourné.": "Honours: ≥ 18 highest distinction · ≥ 16 high distinction · ≥ 14 distinction · ≥ 10 pass · < 10 fail.",
    "Ouvert aux demandes de stage": "Open to internship requests",
    "Par étudiant": "Per student",
    "Période souhaitée": "Preferred period",
    "Pour postuler à un stage académique, demandez votre code d’autorisation à votre établissement. Il vaut lettre officielle de stage.": "To apply for an academic internship, ask your institution for your authorisation code. It serves as an official internship letter.",
    "Choisissez 2 entreprises et envoyez votre demande. Une fois validée, vous recevez votre code et votre lettre officielle.": "Choose 2 companies and send your request. Once approved, you receive your code and your official letter.",
    "Les étudiants choisissent 2 entreprises ; vous validez, le code et la lettre partent en une fois.": "Students choose 2 companies; you approve, and the code and letter go out together.",
    "Votre entreprise fait partie des 2 choix de ces étudiants. Valider le stage verrouille définitivement le code.": "Your company is one of these students’ 2 choices. Approving the internship permanently locks the code.",
    "Stages de vos étudiants": "Your students’ internships",
    "Étudiants et codes": "Students and codes",
    "Étudiants rattachés": "Affiliated students",
    "Suivi de ma demande": "My request status",
    "Stagiaire": "Intern",
    "Coordination de l’établissement": "Institution coordination",
    "Département des stages": "Internship Department",
    "Université / Institut · Coordination des stages": "University / Institute · Internship coordination",
    "Réservé aux étudiants de": "Reserved for students of",
    "· codes, stages, cotations et maîtres de stage.": "· codes, internships, grades and supervisors.",
    "Étudiant → Coordination": "Student → Coordination",
    "À faire": "To do",
    "Jusqu’au": "Until",
    "Envoyée le": "Sent on",
    "du": "from",
    "au": "to",
    "page": "page",
    "dossier": "file",
    "candidature": "application",
    "cotation": "grade",
    "· choix n°": "· choice no.",
    "· demande du": "· request of",
    "· déposé le": "· submitted on",
    "· établ. à valider": "· institutions to approve",
    "· Public": "· Public",
    "· Super admin": "· Super admin",
    "Réf.": "Ref.",
    ", visibles par tous les utilisateurs connectés.": ", visible to all signed-in users.",
    ". Cette page se met à jour dès sa réponse.": ". This page updates as soon as they reply.",
    "Contact": "Contact",
    "CDI": "Permanent contract",
    "CDD": "Fixed-term contract",
    "Bac+2 · DUT, DEUG, G2": "2-year degree · DUT, DEUG, G2",
    "Graduat / Licence / Bachelor (Bac+3)": "Bachelor’s degree (3 years)",
    "Master / DEA / DESS (Bac+5)": "Master’s degree (5 years)",
    "Banque et finance": "Banking and finance",
    "Comptabilité et audit": "Accounting and audit",
    "Marketing": "Marketing",
    "Informatique de gestion": "Business IT",
    "Communication et journalisme": "Communication and journalism",
    "Droit privé et judiciaire": "Private and judicial law",
    "Droit économique et social": "Economic and social law",
    "Sciences économiques": "Economics",
    "Télécoms": "Telecoms",
    "Gestion financière": "Financial management",
    "Analyse financière": "Financial analysis",
    "Bureautique": "Office software",
    "Grande distinction": "High distinction",
    "Distinction": "Distinction",
    "Satisfaction": "Pass",
    "B1 · Intermédiaire": "B1 · Intermediate",
    "C2 · Bilingue": "C2 · Bilingual",
    "Français": "French",
    "Anglais": "English",
    "Lingala": "Lingala",
    "Collaboratif / digital / IA": "Collaborative / digital / AI",
    "Pilier 2B — Stage professionnel (RDC)": "Pillar 2B — Professional internship (DRC)",
    "Pilier 4 — Training & Mentorat": "Pillar 4 — Training & Mentoring",
    "Public Valve": "Public board",
    "Student Valve": "Student board",
    "Success Story": "Success story",
    "Windows": "Windows",
    "Conditions d’éligibilité, calendrier de sélection et pièces à fournir.": "Eligibility criteria, selection timetable and documents to provide.",
    "Programme STEP-Up · Cohorte 1": "STEP-Up Programme · Cohort 1",
    "Équipe Coordination": "Coordination team",
    "Coordination STEP-Up": "STEP-Up Coordination",
    "Admin STEP-Up": "STEP-Up admin",
    "Service RH": "HR department",
    "Lieu communiqué prochainement": "Venue to be announced",
    "Aucun rendez-vous ce jour": "No appointments this day",
    "Le": "On",
    "Fait à": "Done at",
    "Informations générales": "General information",
    "Ajouter mon téléphone": "Add my phone",
    "Selon profil": "Depending on profile",
    "Signé « Lu et approuvé » :": "Signed “Read and approved”:",
    "Short-list": "Short-list",
    "Votre candidature": "Your application",
    "Portfolio": "Portfolio",
    "Mot de passe défini": "Password set",
    "Mot de passe modifié": "Password changed",
    "Profil enregistré": "Profile saved",
    "Enregistrement…": "Saving…",
    "Organisation": "Organisation",
    "Connecté": "Connected",
    "Disponible": "Available",
    "Complétez votre inscription": "Complete your registration",
    "Ces informations sont obligatoires, comme pour une inscription classique. Aucun mot de passe : vous vous connectez avec Google.": "This information is required, just like a standard registration. No password: you sign in with Google.",
    "Connecté avec Google ·": "Signed in with Google ·",
    "Terminer mon inscription": "Finish my registration",
    "Complétez les champs signalés.": "Complete the highlighted fields.",
    "Acceptez les conditions d’utilisation.": "Accept the terms of use.",
    "Indiquez votre prénom et votre nom.": "Enter your first and last name.",
    "Indiquez la raison sociale et l’adresse du siège.": "Enter the company name and head office address.",
    "Votre compte entreprise est en attente de validation par le Super administrateur STEP-Up.": "Your company account is awaiting approval by the STEP-Up Super administrator.",
    "Inscription complétée (Google)": "Registration completed (Google)",
  });

  // Langues proposées. Les dictionnaires arabe et chinois sont chargés avant ce fichier (i18n-ar.js, i18n-zh.js).
  const EXTRA = window.SUi18nDicts || {};
  const DICTS = { en: EN, ar: EXTRA.ar || {}, zh: EXTRA.zh || {} };
  const LANGS = [
    { code: "fr", short: "FR", label: "Français" },
    { code: "en", short: "EN", label: "English" },
    { code: "ar", short: "ع", label: "العربية", dir: "rtl" },
    { code: "zh", short: "中", label: "中文" },
  ];
  const CODES = LANGS.map((l) => l.code);
  const meta = (c) => LANGS.find((l) => l.code === c) || LANGS[0];

  // Règles pour les textes variables (nombres, noms) : un modèle par langue ; t() traduit un fragment.
  const RULES = [
    [/^(.+) ·$/, { en: (m, t) => t(m[1]) + " ·", ar: (m, t) => t(m[1]) + " ·", zh: (m, t) => t(m[1]) + " ·" }],
    [/^(.+) : (\d+)$/, { en: (m, t) => `${t(m[1])}: ${m[2]}`, ar: (m, t) => `${t(m[1])}: ${m[2]}`, zh: (m, t) => `${t(m[1])}：${m[2]}` }],
    [/^([\d.,]+) Mo$/, { en: (m) => `${m[1]} MB`, ar: (m) => `${m[1]} م.ب`, zh: (m) => `${m[1]} MB` }],
    [/^([\d.,]+) j$/, { en: (m) => `${m[1]} d`, ar: (m) => `${m[1]} يوم`, zh: (m) => `${m[1]} 天` }],
    [/^Il manque : (.+)\.$/, {
      en: (m, t) => `Missing: ${m[1].split(", ").map(t).join(", ")}.`,
      ar: (m, t) => `ينقص: ${m[1].split(", ").map(t).join("، ")}.`,
      zh: (m, t) => `缺少：${m[1].split(", ").map(t).join("、")}。`,
    }],
    [/^Bonjour (.+)\.$/, { en: (m) => `Hello ${m[1]}.`, ar: (m) => `مرحبًا ${m[1]}.`, zh: (m) => `您好，${m[1]}。` }],
    [/^Examiner les candidatures \((\d+) à traiter\)$/, {
      en: (m) => `Review applications (${m[1]} to process)`, ar: (m) => `مراجعة الطلبات (${m[1]} بانتظار المعالجة)`, zh: (m) => `审阅申请（${m[1]} 份待处理）`,
    }],
    [/^Traiter les candidatures reçues(?: \((\d+) nouvelles\))?$/, {
      en: (m) => `Process received applications${m[1] ? ` (${m[1]} new)` : ""}`,
      ar: (m) => `معالجة الطلبات المستلمة${m[1] ? ` (${m[1]} جديدة)` : ""}`,
      zh: (m) => `处理收到的申请${m[1] ? `（${m[1]} 份新申请）` : ""}`,
    }],
    [/^Aperçu de « (.+) »$/, { en: (m) => `Preview of “${m[1]}”`, ar: (m) => `معاينة «${m[1]}»`, zh: (m) => `预览「${m[1]}」` }],
    [/^Gérer « (.+) »$/, { en: (m) => `Manage “${m[1]}”`, ar: (m) => `إدارة «${m[1]}»`, zh: (m) => `管理「${m[1]}」` }],
    [/^Sélectionner (.+)$/, { en: (m) => `Select ${m[1]}`, ar: (m) => `تحديد ${m[1]}`, zh: (m) => `选择 ${m[1]}` }],
    [/^À valider \((\d+)\)$/, { en: (m) => `To approve (${m[1]})`, ar: (m) => `بانتظار الموافقة (${m[1]})`, zh: (m) => `待批准（${m[1]}）` }],
    [/^Validée \((\d+)\)$/, { en: (m) => `Approved (${m[1]})`, ar: (m) => `مقبولة (${m[1]})`, zh: (m) => `已批准（${m[1]}）` }],
    [/^Rejetée \((\d+)\)$/, { en: (m) => `Rejected (${m[1]})`, ar: (m) => `مرفوضة (${m[1]})`, zh: (m) => `已拒绝（${m[1]}）` }],
    [/^Envoi via (.+)$/, { en: (m) => `Sent via ${m[1]}`, ar: (m) => `الإرسال عبر ${m[1]}`, zh: (m) => `通过 ${m[1]} 发送` }],
    [/^(\d+) entrées exportées$/, { en: (m) => `${m[1]} rows exported`, ar: (m) => `تم تصدير ${m[1]} سطرًا`, zh: (m) => `已导出 ${m[1]} 行` }],
    [/^Niveau (\d) sur (\d)$/, { en: (m) => `Level ${m[1]} of ${m[2]}`, ar: (m) => `المستوى ${m[1]} من ${m[2]}`, zh: (m) => `等级 ${m[1]} / ${m[2]}` }],
    [/^(\d+) sur (\d+)$/, { en: (m) => `${m[1]} of ${m[2]}`, ar: (m) => `${m[1]} من ${m[2]}`, zh: (m) => `${m[1]} / ${m[2]}` }],
    [/^Couleur (#[0-9a-f]{3,6})$/i, { en: (m) => `Colour ${m[1]}`, ar: (m) => `اللون ${m[1]}`, zh: (m) => `颜色 ${m[1]}` }],
    [/^(?:Brouillon e|E)nregistré à (.+)$/, { en: (m) => `Saved at ${m[1]}`, ar: (m) => `حُفظ في ${m[1]}`, zh: (m) => `已于 ${m[1]} 保存` }],
    [/^Examiner (\d+) candidature\(s\)$/, { en: (m) => `Review ${m[1]} application(s)`, ar: (m) => `مراجعة ${m[1]} طلب(ات)`, zh: (m) => `审阅 ${m[1]} 份申请` }],
    [/^Traiter (\d+) candidature\(s\)$/, { en: (m) => `Process ${m[1]} application(s)`, ar: (m) => `معالجة ${m[1]} طلب(ات)`, zh: (m) => `处理 ${m[1]} 份申请` }],
    [/^(\d+) nouveaux?$/, { en: (m) => `${m[1]} new`, ar: (m) => `${m[1]} جديد`, zh: (m) => `${m[1]} 个新` }],
    [/^il y a (\d+) j$/, { en: (m) => `${m[1]} d ago`, ar: (m) => `منذ ${m[1]} يوم`, zh: (m) => `${m[1]} 天前` }],
    [/^Score (\d+)\/100$/, { en: (m) => `Score ${m[1]}/100`, ar: (m) => `النتيجة ${m[1]}/100`, zh: (m) => `得分 ${m[1]}/100` }],
    [/^Bonjour ([^,.!?]+)$/, { en: (m) => `Hello ${m[1]}`, ar: (m) => `مرحبًا ${m[1]}`, zh: (m) => `您好，${m[1]}` }],
    [/^Félicitations ! Vous êtes admis\(e\) en Cohorte 1\. Votre identifiant : (.+)\.$/, {
      en: (m) => `Congratulations! You are admitted to Cohort 1. Your ID: ${m[1]}.`,
      ar: (m) => `تهانينا! لقد قُبلت في الدفعة 1. معرّفك: ${m[1]}.`,
      zh: (m) => `恭喜！您已被第 1 期录取。您的编号：${m[1]}。`,
    }],
    [/^(\d+) rendez-vous déjà prévus?$/, { en: (m) => `${m[1]} appointment(s) already booked`, ar: (m) => `${m[1]} موعد(مواعيد) محجوزة مسبقًا`, zh: (m) => `已有 ${m[1]} 个预约` }],
    [/^(\d+) min$/, { en: (m) => `${m[1]} min`, ar: (m) => `${m[1]} د`, zh: (m) => `${m[1]} 分钟` }],
    [/^([\d.,]+) Ko$/, { en: (m) => `${m[1]} KB`, ar: (m) => `${m[1]} ك.ب`, zh: (m) => `${m[1]} KB` }],
    [/^· (\d+) téléchargements?$/, { en: (m) => `· ${m[1]} downloads`, ar: (m) => `· ${m[1]} تنزيل`, zh: (m) => `· ${m[1]} 次下载` }],
    [/^(\d+) stagiaires? : (.+)$/, { en: (m) => `${m[1]} intern(s): ${m[2]}`, ar: (m) => `${m[1]} متدرب: ${m[2]}`, zh: (m) => `${m[1]} 名实习生：${m[2]}` }],
    [/^Tous les stagiaires de (.+) : (.+)$/, { en: (m) => `All interns of ${m[1]}: ${m[2]}`, ar: (m) => `كل متدربي ${m[1]}: ${m[2]}`, zh: (m) => `${m[1]} 的所有实习生：${m[2]}` }],
    [/^Tous vos étudiants en stage chez (.+) : (.+)$/, { en: (m) => `All your students interning at ${m[1]}: ${m[2]}`, ar: (m) => `كل طلابك المتدربين لدى ${m[1]}: ${m[2]}`, zh: (m) => `您在 ${m[1]} 实习的所有学生：${m[2]}` }],
    [/^· (.+)$/, { en: (m, t) => "· " + t(m[1]), ar: (m, t) => "· " + t(m[1]), zh: (m, t) => "· " + t(m[1]) }],
    [/^(.+) · STEP-Up$/, { en: (m, t) => `${t(m[1])} · STEP-Up`, ar: (m, t) => `${t(m[1])} · STEP-Up`, zh: (m, t) => `${t(m[1])} · STEP-Up` }],
    // En dernier : « Ordinateur · Windows · Chrome » → chaque morceau connu est traduit, les autres (noms, données) restent tels quels.
    [/^\S.* · .*\S$/, { en: (m, t) => m[0].split(" · ").map(t).join(" · "), ar: (m, t) => m[0].split(" · ").map(t).join(" · "), zh: (m, t) => m[0].split(" · ").map(t).join(" · ") }],
  ];

  let lang = "fr";
  try { const saved = localStorage.getItem(KEY); if (CODES.includes(saved)) lang = saved; } catch (_) {}

  function tr(fr) {
    if (lang === "fr" || !fr) return fr;
    const dict = DICTS[lang];
    const key = fr.replace(/\s+/g, " ").trim();
    if (dict[key]) return fr.replace(key, dict[key]);
    for (const [re, by] of RULES) { const m = re.exec(key); if (m && by[lang]) return fr.replace(key, by[lang](m, tr)); }
    return fr;
  }
  const out = (s) => (lang === "fr" ? s : tr(s));

  const ORIG = new WeakMap(); // nœud texte → texte français d'origine
  const OUT = new WeakMap();  // nœud texte → dernier texte écrit par ce module
  const ATTRS = ["placeholder", "aria-label", "title"];
  const SKIP = ["SCRIPT", "STYLE", "TEXTAREA", "CODE", "PRE"];

  function applyNode(n) {
    if (n.nodeType === 3) {
      const p = n.parentElement;
      if (!p || SKIP.includes(p.tagName) || p.closest("[data-i18n-skip]")) return;
      // L'application a réécrit ce texte depuis notre dernière passe : c'est la nouvelle source.
      if (!ORIG.has(n) || n.nodeValue !== OUT.get(n)) ORIG.set(n, n.nodeValue);
      const o = out(ORIG.get(n));
      OUT.set(n, o);
      if (n.nodeValue !== o) n.nodeValue = o;
      return;
    }
    if (n.nodeType !== 1 || n.closest("[data-i18n-skip]")) return;
    for (const a of ATTRS) {
      if (!n.hasAttribute(a)) continue;
      const k = "data-i18n-" + a, cur = n.getAttribute(a);
      const src = n.getAttribute(k);
      // Attribut réécrit par l'application depuis notre dernière passe : c'est la nouvelle source.
      if (src === null || (cur !== src && cur !== n.getAttribute("data-i18n-out-" + a))) n.setAttribute(k, cur);
      const o = out(n.getAttribute(k));
      n.setAttribute("data-i18n-out-" + a, o);
      if (cur !== o) n.setAttribute(a, o);
    }
  }
  function walk(root) {
    applyNode(root);
    const w = document.createTreeWalker(root, NodeFilter.SHOW_TEXT | NodeFilter.SHOW_ELEMENT);
    let n; while ((n = w.nextNode())) applyNode(n);
  }
  let titleSrc = null, titleOut = null;
  function applyTitle() {
    if (document.title !== titleOut) titleSrc = document.title; // nouveau titre posé par l'application
    titleOut = out(titleSrc);
    if (document.title !== titleOut) document.title = titleOut;
  }
  function applyAll() {
    const html = document.documentElement;
    html.lang = lang === "zh" ? "zh-Hans" : lang;
    html.dir = meta(lang).dir || "ltr";
    if (document.body) walk(document.body);
    applyTitle();
  }

  let pending = false;
  const mo = new MutationObserver(() => {
    if (pending) return;
    pending = true;
    // Une passe groupée en microtâche (avant l'affichage, donc sans clignotement). Pas de
    // requestAnimationFrame : il est suspendu dans un onglet en arrière-plan et bloquerait la traduction.
    queueMicrotask(() => { mo.disconnect(); try { applyAll(); } finally { observe(); pending = false; } });
  });
  function observe() {
    mo.observe(document.body, { childList: true, subtree: true, characterData: true, attributes: true, attributeFilter: ATTRS });
    const t = document.querySelector("title"); if (t) mo.observe(t, { childList: true, characterData: true, subtree: true });
  }
  function start() { applyAll(); observe(); }

  window.SUi18n = {
    get lang() { return lang; },
    get dir() { return meta(lang).dir || "ltr"; },
    langs: LANGS,
    t: tr,
    set(l) {
      lang = CODES.includes(l) ? l : "fr";
      try { localStorage.setItem(KEY, lang); } catch (_) {}
      mo.disconnect(); try { applyAll(); } finally { observe(); }
      document.dispatchEvent(new CustomEvent("su:lang", { detail: lang }));
    },
    toggle() { this.set(CODES[(CODES.indexOf(lang) + 1) % CODES.length]); },
  };
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", start); else start();
})();
