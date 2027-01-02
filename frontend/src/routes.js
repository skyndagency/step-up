import { moduleFerme } from "./lib/apparence.js";
export const NAV = {
  etudiant: [["/tableau", "Accueil", "home"], ["/emplois", "Offres", "bag"], ["/cohorte", "Cohorte", "id"], ["/cv", "Mon CV", "cv"], ["/stage-academique", "Stage académique", "key"], ["/rendez-vous", "Rendez-vous", "ticket"], ["/agenda", "Entretiens", "pulse"], ["/actualites", "Actualités", "news"], ["/e-valve", "e-Valve", "board"], ["/paiements", "Activités et paiements", "card"], ["/elections", "Élections", "vote"], ["/sondages", "Sondages", "chart"], ["/points", "Mes points", "star"], ["/messages", "Messages", "mail"], ["/profil", "Profil", "user"]],
  entreprise: [["/tableau", "Accueil", "home"], ["/offres", "Mes offres", "bag"], ["/candidatures", "Candidatures", "inbox"], ["/agenda", "Agenda", "pulse"], ["/stagiaires", "Stagiaires", "check"], ["/stages/messages", "Établissements", "users"], ["/actualites", "Actualités", "news"], ["/e-valve", "e-Valve", "board"], ["/messages", "Messages", "mail"], ["/equipe", "Équipe", "users"], ["/profil", "Profil", "user"]],
  universite: [["/universite", "Accueil", "home"], ["/universite/administration", "Administration", "grid"], ["/universite/fiche", "Mon université", "globe"], ["/universite/codes", "Codes de stage", "key"], ["/universite/cotations", "Cotations", "check"], ["/rendez-vous", "Rendez-vous", "ticket"], ["/stages/messages", "Maîtres de stage", "users"], ["/actualites", "Actualités", "news"], ["/e-valve", "e-Valve", "board"], ["/messages", "Messages", "mail"], ["/equipe", "Équipe", "users"], ["/profil", "Profil", "user"]],
  coordination: [["/tableau", "Accueil", "home"], ["/coord/candidatures", "Candidatures", "inbox"], ["/coord/cohorte", "Cohortes", "id"], ["/coord/auditoires", "Auditoires", "users"], ["/coord/inscriptions", "Inscriptions", "check"], ["/coord/activations", "Activations", "send"], ["/coord/activites", "Activités", "card"], ["/coord/elections", "Élections", "vote"], ["/coord/sondages", "Sondages", "chart"], ["/coord/points", "Points", "star"], ["/coord/signalements", "Signalements", "shield"], ["/scan", "Scanner les entrées", "scan"], ["/rendez-vous", "Rendez-vous", "ticket"], ["/agenda", "Entretiens", "pulse"], ["/actualites", "Actualités", "news"], ["/e-valve", "e-Valve", "board"], ["/messages", "Messages", "mail"], ["/equipe", "Équipe", "users"], ["/profil", "Profil", "user"]],
  superadmin: [["/admin", "Vue d’ensemble", "grid"], ["/admin/utilisateurs", "Utilisateurs", "users"], ["/admin/securite", "Sécurité", "shield"], ["/admin/campagnes", "Campagnes", "send"], ["/coord/candidatures", "Candidatures", "inbox"], ["/rendez-vous", "Rendez-vous", "ticket"], ["/coord/cohorte", "Cohortes", "id"], ["/coord/auditoires", "Auditoires", "users"], ["/coord/inscriptions", "Inscriptions", "check"], ["/coord/activations", "Activations", "send"], ["/coord/activites", "Activités", "card"], ["/coord/elections", "Élections", "vote"], ["/coord/sondages", "Sondages", "chart"], ["/coord/points", "Points", "star"], ["/coord/signalements", "Signalements", "shield"], ["/scan", "Scanner les entrées", "scan"], ["/admin/universites", "Universités", "board"], ["/admin/referentiels", "Référentiels", "globe"], ["/admin/journal", "Journal", "pulse"], ["/admin/parametres", "Paramètres", "sliders"], ["/equipe", "Équipe", "users"], ["#", "Commun"], ["/actualites", "Actualités", "news"], ["/messages", "Messages", "mail"], ["/profil", "Profil", "user"]],
};
/** Menus fermés tant que l'inscription de l'étudiant n'est pas validée (Coordination, ou campagne de son CP). Le serveur refuse aussi : accounts/permissions.py. */
const FERMES = ["/emplois", "/cohorte", "/stage-academique", "/agenda", "/rendez-vous", "/paiements", "/elections", "/sondages", "/points", "/messages"];
export const ferme = (path, me) => me.role === "etudiant" && !!me.inscription && me.inscription !== "validee" && FERMES.includes(path);
/** Coordonnateur pas encore validé : ses tâches sont fermées, il commence par sa fiche (backend/universites/parcours.py). */
const attente = (me) => !me.member && (me.disabled_tasks || []).includes("uni.etu.view");
/** Fin d'inscription obligatoire d'un compte créé avec Google. */
export const COMPLETE = "/completer-inscription";
/** Page demandée avant la connexion (lien de paiement d'une activité) : rouverte juste après. */
export const NEXT_KEY = "stepup.next";
const nextPage = () => { try { const n = sessionStorage.getItem(NEXT_KEY) || ""; return /^\/payer\/PAY-[A-Z0-9]{5}$/.test(n) ? n : ""; } catch { return ""; } };
export const HOME = (me) => me.profileIncomplete ? COMPLETE : (nextPage() || (me.role === "superadmin" ? "/admin" : me.role === "universite" ? (attente(me) ? "/universite/fiche" : "/universite") : "/tableau"));
/** Menu du compte connecté : un membre d’équipe ne voit que les pages de ses tâches (et les pages communes). */
export function navFor(me) {
  const T = window.SU.Team, L = (NAV[me.role] || []).filter((it) => !(["/universite", "/universite/administration"].includes(it[0]) && attente(me)) && !moduleFerme(it[0])).filter((it) => it[0] === "#" || !T || T.canPage(it[0], me));
  return L.filter((it, i) => it[0] !== "#" || (L[i + 1] && L[i + 1][0] !== "#"));
}
export function titleFor(path, me) {
  const all = Object.values(NAV).flat();
  const hit = (me && (NAV[me.role] || []).find((x) => x[0] === path)) || all.find((x) => x[0] === path);
  return hit ? hit[1] : path.startsWith("/payer/") ? "Activité" : "STEP-Up";
}
