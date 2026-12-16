export const NAV = {
  etudiant: [["/tableau", "Accueil", "home"], ["/emplois", "Offres", "bag"], ["/cohorte", "Cohorte 1", "id"], ["/cv", "Mon CV", "cv"], ["/stage-academique", "Stage académique", "key"], ["/agenda", "Rendez-vous", "pulse"], ["/actualites", "Actualités", "news"], ["/e-valve", "e-Valve", "board"], ["/messages", "Messages", "mail"], ["/profil", "Profil", "user"]],
  entreprise: [["/tableau", "Accueil", "home"], ["/offres", "Mes offres", "bag"], ["/candidatures", "Candidatures", "inbox"], ["/agenda", "Agenda", "pulse"], ["/stagiaires", "Stagiaires", "check"], ["/stages/messages", "Établissements", "users"], ["/actualites", "Actualités", "news"], ["/e-valve", "e-Valve", "board"], ["/messages", "Messages", "mail"], ["/equipe", "Équipe", "users"], ["/profil", "Profil", "user"]],
  universite: [["/universite", "Accueil", "home"], ["/universite/codes", "Codes de stage", "key"], ["/universite/cotations", "Cotations", "check"], ["/stages/messages", "Maîtres de stage", "users"], ["/actualites", "Actualités", "news"], ["/e-valve", "e-Valve", "board"], ["/messages", "Messages", "mail"], ["/equipe", "Équipe", "users"], ["/profil", "Profil", "user"]],
  coordination: [["/tableau", "Accueil", "home"], ["/coord/candidatures", "Candidatures", "inbox"], ["/coord/cohorte", "Cohorte 1", "id"], ["/coord/auditoires", "Auditoires", "users"], ["/coord/activations", "Activations", "send"], ["/agenda", "Rendez-vous", "pulse"], ["/actualites", "Actualités", "news"], ["/e-valve", "e-Valve", "board"], ["/messages", "Messages", "mail"], ["/equipe", "Équipe", "users"], ["/profil", "Profil", "user"]],
  superadmin: [["/admin", "Vue d’ensemble", "grid"], ["/admin/utilisateurs", "Utilisateurs", "users"], ["/admin/securite", "Sécurité", "shield"], ["/admin/campagnes", "Campagnes", "send"], ["/coord/candidatures", "Candidatures", "inbox"], ["/coord/cohorte", "Cohorte 1", "id"], ["/coord/auditoires", "Auditoires", "users"], ["/coord/activations", "Activations", "send"], ["/admin/referentiels", "Référentiels", "globe"], ["/admin/journal", "Journal", "pulse"], ["/admin/parametres", "Paramètres", "sliders"], ["/equipe", "Équipe", "users"], ["#", "Commun"], ["/actualites", "Actualités", "news"], ["/messages", "Messages", "mail"], ["/profil", "Profil", "user"]],
};
/** Fin d'inscription obligatoire d'un compte créé avec Google. */
export const COMPLETE = "/completer-inscription";
export const HOME = (me) => me.profileIncomplete ? COMPLETE : (me.role === "superadmin" ? "/admin" : me.role === "universite" ? "/universite" : "/tableau");
/** Menu du compte connecté : un membre d’équipe ne voit que les pages de ses tâches (et les pages communes). */
export function navFor(me) {
  const T = window.SU.Team, L = (NAV[me.role] || []).filter((it) => it[0] === "#" || !T || T.canPage(it[0], me));
  return L.filter((it, i) => it[0] !== "#" || (L[i + 1] && L[i + 1][0] !== "#"));
}
export function titleFor(path, me) {
  const all = Object.values(NAV).flat();
  const hit = (me && (NAV[me.role] || []).find((x) => x[0] === path)) || all.find((x) => x[0] === path);
  return hit ? hit[1] : "STEP-Up";
}
