import { useEffect, useReducer, useState } from "react";

/** Re-rendu quand les données locales changent (autre onglet, action d'un module, rafraîchissement demandé). */
export function useSUData() {
  const [, bump] = useReducer((x) => x + 1, 0);
  useEffect(() => {
    const on = () => bump();
    const onStorage = (e) => { if (!e.key || e.key === "stepup.db.v2") bump(); };
    window.addEventListener("su:refresh", on);
    window.addEventListener("storage", onStorage);
    return () => { window.removeEventListener("su:refresh", on); window.removeEventListener("storage", onStorage); };
  }, []);
  return window.SU;
}

export function useLocalPref(key, initial) {
  const [v, setV] = useState(() => { try { const x = localStorage.getItem(key); return x === null ? initial : JSON.parse(x); } catch (_) { return initial; } });
  useEffect(() => { try { localStorage.setItem(key, JSON.stringify(v)); } catch (_) {} }, [key, v]);
  return [v, setV];
}
