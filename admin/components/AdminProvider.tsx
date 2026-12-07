'use client';
import { createContext, useCallback, useContext, useEffect, useRef, useState } from 'react';
import type { Session } from '@supabase/supabase-js';
import { sb, rpc } from '@/lib/supabase';
import Login from './Login';

export type Who = { is_admin: boolean; role: string | null; aal: string; perms: string[]; name: string | null };
type Ctx = { who: Who; can: (p: string) => boolean; salir: () => Promise<void>; toast: (m: string) => void };

const AdminCtx = createContext<Ctx | null>(null);
export const useAdmin = () => useContext(AdminCtx)!;

const INACTIVIDAD_MIN = 30;

export default function AdminProvider({ children }: { children: React.ReactNode }) {
  const [session, setSession] = useState<Session | null | undefined>(undefined);
  const [who, setWho] = useState<Who | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [msg, setMsg] = useState<string | null>(null);
  const ultimo = useRef(Date.now());

  const cargarWho = useCallback(async () => {
    try { setWho(await rpc<Who>('admin_whoami')); setError(null); }
    catch (e) { setError((e as Error).message); setWho(null); }
  }, []);

  useEffect(() => {
    sb().auth.getSession().then(({ data }) => setSession(data.session));
    const { data } = sb().auth.onAuthStateChange((_e, s) => setSession(s));
    return () => data.subscription.unsubscribe();
  }, []);

  useEffect(() => { if (session) cargarWho(); else setWho(null); }, [session, cargarWho]);

  const salir = useCallback(async () => { await sb().auth.signOut(); setWho(null); }, []);

  // Cierre de sesión por inactividad.
  useEffect(() => {
    if (!session) return;
    const marcar = () => { ultimo.current = Date.now(); };
    const evs = ['mousemove', 'keydown', 'click', 'touchstart', 'scroll'];
    evs.forEach((e) => window.addEventListener(e, marcar, { passive: true }));
    const t = setInterval(() => {
      if (Date.now() - ultimo.current > INACTIVIDAD_MIN * 60000) { salir(); setMsg(`Se cerró la sesión por ${INACTIVIDAD_MIN} minutos sin actividad.`); }
    }, 30000);
    return () => { evs.forEach((e) => window.removeEventListener(e, marcar)); clearInterval(t); };
  }, [session, salir]);

  const toast = useCallback((m: string) => { setMsg(m); setTimeout(() => setMsg(null), 3200); }, []);

  if (session === undefined) return <div className="auth"><div className="skel" style={{ width: 120, height: 14 }} /></div>;

  const listo = session && who?.is_admin && who.aal === 'aal2';
  if (!listo) {
    return (
      <>
        <Login session={session} who={who} error={error} onReady={cargarWho} onSalir={salir} />
        {msg && <div className="toast" role="status">{msg}</div>}
      </>
    );
  }

  return (
    <AdminCtx.Provider value={{ who: who!, can: (p) => who!.perms.includes(p), salir, toast }}>
      {children}
      {msg && <div className="toast" role="status">{msg}</div>}
    </AdminCtx.Provider>
  );
}
