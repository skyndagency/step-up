import React from "react";
import { HashRouter, Navigate, Route, Routes, useLocation } from "react-router-dom";
import Shell from "./components/Shell.jsx";
import { CompleteProfile, Forgot, Login, Register, ResetPassword } from "./pages/Auth.jsx";
import Dashboard from "./pages/Dashboard.jsx";
import Messages from "./pages/Messages.jsx";
import Profile from "./pages/Profile.jsx";
import Security from "./pages/Security.jsx";
import { Audit, Settings } from "./pages/Admin.jsx";
import UsersAdmin from "./pages/UsersAdmin.jsx";
import ActivationsAdmin from "./pages/Activations.jsx";
import Signalements from "./pages/Moderation.jsx";
import InscriptionsAdmin from "./pages/Inscriptions.jsx";
import { ElectionsAdmin, ElectionsStudent } from "./pages/Elections.jsx";
import { SondagesAdmin, SondagesStudent } from "./pages/Sondages.jsx";
import { PointsCoord, PointsStudent } from "./pages/Points.jsx";
import Referentiels from "./pages/Referentiels.jsx";
import AuditoiresAdmin from "./pages/AuditoiresAdmin.jsx";
import CVEditor from "./pages/CV.jsx";
import { NewsPage, Valve } from "./pages/News.jsx";
import { CohorteCoord, CohorteStudent } from "./pages/Cohorte.jsx";
import { Agenda, JobsCoord, JobsEntreprise, JobsStudent, Offers } from "./pages/Jobs.jsx";
import { EntInterns, StudentStage, Threads, UniCodes, UniCotations, UniHome } from "./pages/Stages.jsx";
import Equipe, { Invitation } from "./pages/Equipe.jsx";
import { CampaignJoin, CampaignsAdmin } from "./pages/Campagnes.jsx";
import { RendezVousPage } from "./pages/RendezVous.jsx";
import { ActivitiesAdmin, PayFlow, PaymentsHome, Scanner } from "./pages/Paiements.jsx";
import Universites from "./pages/Universites.jsx";
import { InscriptionCoordonnateur, MonUniversite } from "./pages/Coordonnateur.jsx";
import { COMPLETE, HOME, NEXT_KEY, ferme } from "./routes.js";
import Administration from "./pages/Administration.jsx";
import { MenuFerme } from "./pages/Inscriptions.jsx";
import { ModuleFerme } from "./components/UniversiteMarque.jsx";
import { moduleFerme, useApparence } from "./lib/apparence.js";

/** Remonte la page quand ses paramètres d’adresse changent (?tab=, ?id=…), comme les anciens modules. */
function Q({ children }) { const l = useLocation(); return React.cloneElement(children, { key: l.search }); }

function Guard({ roles, path, children }) {
  const me = window.SU.current(), loc = useLocation();
  useApparence(); // module ouvert ou fermé par l’université : la page suit
  if (!me) { // lien de paiement ouvert sans être connecté : la page est rouverte après la connexion
    if (/^\/payer\/PAY-[A-Z0-9]{5}$/i.test(loc.pathname)) try { sessionStorage.setItem(NEXT_KEY, loc.pathname.toUpperCase().replace("/PAYER/", "/payer/")); } catch { /* navigation privée */ }
    return <Navigate to="/connexion" replace />;
  }
  if (me.profileIncomplete) return <Navigate to={COMPLETE} replace />; // compte Google : inscription à terminer d'abord
  if (roles && !roles.includes(me.role)) return <Navigate to={HOME(me)} replace />;
  if (path && window.SU.Team && !window.SU.Team.canPage(path, me)) return <Navigate to={HOME(me)} replace />; // membre d’équipe : page hors de ses tâches
  if (path && ferme(path, me)) return <MenuFerme />;
  if (path && moduleFerme(path)) return <ModuleFerme />;
  return children;
}
/** Page de fin d'inscription : seulement pour un compte connecté dont l'inscription n'est pas terminée. */
function Incomplete({ children }) {
  const me = window.SU.current();
  if (!me) return <Navigate to="/connexion" replace />;
  return me.profileIncomplete ? children : <Navigate to={HOME(me)} replace />;
}
function Public({ children }) {
  const me = window.SU.current();
  return me ? <Navigate to={HOME(me)} replace /> : children;
}
/** Écrans de l’espace connecté. roles : accès restreint · remountOnQuery : remonte la page quand ?tab=, ?id=… changent. */
const ADMIN = ["superadmin"];
const ROUTES = [
  { path: "/tableau", element: <Dashboard /> },
  { path: "/admin", element: <Dashboard />, roles: ADMIN },
  { path: "/universite", element: <Dashboard extra={<UniHome />} />, roles: ["universite"] },
  { path: "/messages", element: <Messages /> },
  { path: "/cohorte", element: <CohorteStudent />, roles: ["etudiant"] },
  { path: "/coord/cohorte", element: <CohorteCoord />, roles: ["coordination", "superadmin"], remountOnQuery: true },
  { path: "/coord/auditoires", element: <AuditoiresAdmin />, roles: ["coordination", "superadmin"] },
  { path: "/coord/inscriptions", element: <InscriptionsAdmin />, roles: ["coordination", "superadmin"] },
  { path: "/elections", element: <ElectionsStudent />, remountOnQuery: true },
  { path: "/coord/elections", element: <ElectionsAdmin />, roles: ["coordination", "superadmin"], remountOnQuery: true },
  { path: "/sondages", element: <SondagesStudent />, roles: ["etudiant"], remountOnQuery: true },
  { path: "/coord/sondages", element: <SondagesAdmin />, roles: ["coordination", "superadmin"], remountOnQuery: true },
  { path: "/points", element: <PointsStudent />, roles: ["etudiant"] },
  { path: "/coord/points", element: <PointsCoord />, roles: ["coordination", "superadmin"] },
  { path: "/coord/activations", element: <ActivationsAdmin />, roles: ["coordination", "superadmin"] },
  { path: "/coord/signalements", element: <Signalements />, roles: ["coordination", "superadmin"] },
  { path: "/universite/administration", element: <Administration />, roles: ["universite"] },
  { path: "/universite/fiche", element: <MonUniversite />, roles: ["universite"] },
  { path: "/universite/codes", element: <UniCodes />, roles: ["universite"], remountOnQuery: true },
  { path: "/universite/cotations", element: <UniCotations />, roles: ["universite"], remountOnQuery: true },
  { path: "/stagiaires", element: <EntInterns />, roles: ["entreprise"] },
  { path: "/stage-academique", element: <StudentStage />, roles: ["etudiant"] },
  { path: "/stages/messages", element: <Threads />, roles: ["universite", "entreprise"], remountOnQuery: true },
  { path: "/cv", element: <CVEditor />, roles: ["etudiant"] },
  { path: "/emplois", element: <JobsStudent />, roles: ["etudiant"], remountOnQuery: true },
  { path: "/candidatures", element: <JobsEntreprise />, roles: ["entreprise"], remountOnQuery: true },
  { path: "/coord/candidatures", element: <JobsCoord />, roles: ["coordination", "superadmin"], remountOnQuery: true },
  { path: "/offres", element: <Offers />, roles: ["entreprise"], remountOnQuery: true },
  { path: "/agenda", element: <Agenda /> },
  { path: "/rendez-vous", element: <RendezVousPage />, roles: ["etudiant", "universite", "coordination", "superadmin"] },
  { path: "/actualites", element: <NewsPage /> },
  { path: "/e-valve", element: <Valve /> },
  { path: "/profil", element: <Profile /> },
  { path: "/admin/utilisateurs", element: <UsersAdmin />, roles: ADMIN },
  { path: "/admin/securite", element: <Security />, roles: ADMIN },
  { path: "/admin/journal", element: <Audit />, roles: ADMIN },
  { path: "/admin/referentiels", element: <Referentiels />, roles: ADMIN, remountOnQuery: true },
  { path: "/admin/universites", element: <Universites />, roles: ADMIN },
  { path: "/admin/campagnes", element: <CampaignsAdmin />, roles: ADMIN },
  { path: "/admin/parametres", element: <Settings />, roles: ADMIN },
  { path: "/paiements", element: <PaymentsHome /> },
  { path: "/payer/:code", element: <PayFlow /> },
  { path: "/coord/activites", element: <ActivitiesAdmin />, roles: ["coordination", "superadmin"] },
  { path: "/scan", element: <Scanner /> },
  { path: "/equipe", element: <Equipe />, roles: ["entreprise", "universite", "coordination", "superadmin"] },
];

export default function App() {
  return (
    <HashRouter>
      <Routes>
        <Route path="/connexion" element={<Public><Login /></Public>} />
        <Route path="/inscription" element={<Public><Register /></Public>} />
        <Route path="/mot-de-passe" element={<Public><Forgot /></Public>} />
        <Route path="/nouveau-mot-de-passe" element={<ResetPassword />} />
        <Route path="/coordonnateur" element={<Public><InscriptionCoordonnateur /></Public>} />
        <Route path="/invitation" element={<Invitation />} />
        <Route path="/campagne/:code" element={<CampaignJoin />} />
        <Route path={COMPLETE} element={<Incomplete><CompleteProfile /></Incomplete>} />
        <Route element={<Guard><Shell /></Guard>}>
          {ROUTES.map(({ path, element, roles, remountOnQuery }) => {
            const page = remountOnQuery ? <Q>{element}</Q> : element;
            return <Route key={path} path={path} element={<Guard roles={roles} path={path}>{page}</Guard>} />;
          })}
        </Route>
        <Route path="*" element={<Guard><HomeRedirect /></Guard>} />
      </Routes>
    </HashRouter>
  );
}
const HomeRedirect = () => <Navigate to={HOME(window.SU.current())} replace />;
