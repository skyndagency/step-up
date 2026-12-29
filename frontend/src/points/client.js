// Lien entre les écrans des points et l'API (backend/points) ; la session reste celle de js/api.js.
let monnaie = 'FC';
export const devise = () => monnaie;
export const montant = (n) => Number(n || 0).toLocaleString('fr-FR') + ' ' + monnaie;

const NOMS = { MISSION: 'Mission', INFORMATION: 'Information', PRESENCE: 'Présence', SONDAGE: 'Sondage', RECOMMANDATION: 'Invitation', ADHESION: 'Bienvenue', AJUSTEMENT: 'Ajustement',
  RECOMPENSE: 'Récompense', OPPORTUNITE: 'Opportunité', CONVERSION: 'Échange', EVENEMENT: 'Événement payant', ACHAT: 'Achat' };
export const nomAction = (type) => NOMS[type] || type;

export async function api(chemin, { method = 'GET', body } = {}) {
  const [p, q] = chemin.split('?');
  const adresse = '/points' + p + '/' + (q ? '?' + q : '');
  const r = method === 'GET' ? await window.SUApi.get(adresse) : await window.SUApi.send(method, adresse, body);
  if (!r.ok) throw Object.assign(new Error(r.data?.detail || r.err || (r.network ? 'Serveur STEP-Up injoignable : réessayez.' : 'Erreur ' + r.status)), { status: r.status, champs: r.data?.champs });
  if (chemin === '/moi') monnaie = r.data.devise;
  return r.data;
}
