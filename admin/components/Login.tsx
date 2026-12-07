'use client';
import { useEffect, useState } from 'react';
import type { Session } from '@supabase/supabase-js';
import { ShieldCheck, AlertCircle, LogOut } from 'lucide-react';
import { sb, mensajeError } from '@/lib/supabase';
import type { Who } from './AdminProvider';
import Logo from './Logo';

type Props = { session: Session | null; who: Who | null; error: string | null; onReady: () => Promise<void>; onSalir: () => Promise<void> };

export default function Login({ session, who, error, onReady, onSalir }: Props) {
  return (
    <div className="auth">
      <div className="auth-card">
        <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
          <Logo size={30} />
          <div><b style={{ color: 'var(--ink)', fontSize: '1.08rem' }}>Mploya Admin</b><div className="muted small">Centro de control</div></div>
        </div>
        {!session ? <Entrar /> :
          error ? <Bloqueo texto={error} onSalir={onSalir} /> :
          !who ? <div className="skel" style={{ height: 40 }} /> :
          !who.is_admin ? <Bloqueo texto="Esta cuenta no tiene acceso al panel de administración." onSalir={onSalir} /> :
          <DobleFactor onReady={onReady} onSalir={onSalir} />}
      </div>
    </div>
  );
}

function Bloqueo({ texto, onSalir }: { texto: string; onSalir: () => Promise<void> }) {
  return (
    <>
      <div className="alert"><AlertCircle /><span>{texto}</span></div>
      <button className="btn" onClick={onSalir}><LogOut /> Entrar con otra cuenta</button>
    </>
  );
}

function Entrar() {
  const [email, setEmail] = useState('');
  const [pass, setPass] = useState('');
  const [err, setErr] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  const google = async () => {
    setErr(null);
    const { error } = await sb().auth.signInWithOAuth({ provider: 'google', options: { redirectTo: window.location.origin + '/' } });
    if (error) setErr(mensajeError(error));
  };
  const conClave = async (e: React.FormEvent) => {
    e.preventDefault(); setBusy(true); setErr(null);
    const { error } = await sb().auth.signInWithPassword({ email: email.trim(), password: pass });
    setBusy(false);
    if (error) setErr(error.message.includes('Invalid login') ? 'Email o contraseña incorrectos.' : mensajeError(error));
  };

  return (
    <>
      <p className="muted">Entrá con tu cuenta de Mploya. Solo las cuentas administradoras pasan, y siempre con doble factor.</p>
      <button className="btn" style={{ height: 40 }} onClick={google}>
        <svg viewBox="0 0 24 24" aria-hidden="true"><path fill="#4285F4" d="M22.6 12.2c0-.8-.1-1.5-.2-2.2H12v4.2h5.9a5 5 0 0 1-2.2 3.3v2.7h3.6c2.1-1.9 3.3-4.8 3.3-8z"/><path fill="#34A853" d="M12 23c3 0 5.5-1 7.3-2.7l-3.6-2.7c-1 .7-2.2 1-3.7 1-2.9 0-5.3-1.9-6.2-4.5H2.1v2.8A11 11 0 0 0 12 23z"/><path fill="#FBBC05" d="M5.8 14.1a6.6 6.6 0 0 1 0-4.2V7.1H2.1a11 11 0 0 0 0 9.8l3.7-2.8z"/><path fill="#EA4335" d="M12 5.4c1.6 0 3.1.6 4.2 1.7l3.2-3.2A11 11 0 0 0 2.1 7.1l3.7 2.8C6.7 7.3 9.1 5.4 12 5.4z"/></svg>
        Entrar con Google
      </button>
      <div className="divider">o con email</div>
      <form onSubmit={conClave} style={{ display: 'grid', gap: 12 }}>
        <div className="field"><label htmlFor="em">Email</label><input id="em" type="email" autoComplete="username" value={email} onChange={(e) => setEmail(e.target.value)} required /></div>
        <div className="field"><label htmlFor="pw">Contraseña</label><input id="pw" type="password" autoComplete="current-password" value={pass} onChange={(e) => setPass(e.target.value)} required /></div>
        {err && <div className="alert"><AlertCircle /><span>{err}</span></div>}
        <button className="btn primary" style={{ height: 40 }} disabled={busy}>{busy ? 'Entrando…' : 'Entrar'}</button>
      </form>
    </>
  );
}

function DobleFactor({ onReady, onSalir }: { onReady: () => Promise<void>; onSalir: () => Promise<void> }) {
  const [modo, setModo] = useState<'cargando' | 'alta' | 'codigo'>('cargando');
  const [factorId, setFactorId] = useState<string | null>(null);
  const [qr, setQr] = useState<string | null>(null);
  const [secret, setSecret] = useState<string | null>(null);
  const [code, setCode] = useState('');
  const [err, setErr] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    (async () => {
      const { data, error } = await sb().auth.mfa.listFactors();
      if (error) { setErr(mensajeError(error)); return; }
      const ok = data.totp.find((f) => f.status === 'verified');
      if (ok) { setFactorId(ok.id); setModo('codigo'); return; }
      // Limpia altas a medias y crea una nueva.
      for (const f of data.all.filter((f) => f.status !== 'verified')) await sb().auth.mfa.unenroll({ factorId: f.id });
      const en = await sb().auth.mfa.enroll({ factorType: 'totp', friendlyName: 'Mploya Admin ' + new Date().toISOString().slice(0, 10) });
      if (en.error) { setErr(mensajeError(en.error)); return; }
      setFactorId(en.data.id); setQr(en.data.totp.qr_code); setSecret(en.data.totp.secret); setModo('alta');
    })();
  }, []);

  const verificar = async (e: React.FormEvent) => {
    e.preventDefault(); if (!factorId) return;
    setBusy(true); setErr(null);
    const { error } = await sb().auth.mfa.challengeAndVerify({ factorId, code: code.replace(/\D/g, '') });
    setBusy(false);
    if (error) { setErr('El código no coincide o ya venció. Probá con el que aparece ahora.'); setCode(''); return; }
    await onReady();
  };

  return (
    <form onSubmit={verificar} style={{ display: 'grid', gap: 14 }}>
      <div style={{ display: 'flex', gap: 10, alignItems: 'center' }}><ShieldCheck color="var(--blue)" /><h2>Doble factor</h2></div>
      {modo === 'cargando' && !err && <div className="skel" style={{ height: 60 }} />}
      {modo === 'alta' && (
        <>
          <p className="muted small">Es la primera vez: escaneá este código con Google Authenticator, Microsoft Authenticator o 1Password, y escribí los 6 números que te muestra.</p>
          {qr && <img className="qr" src={qr} alt="Código QR para configurar el doble factor" />}
          {secret && <p className="muted small" style={{ textAlign: 'center', wordBreak: 'break-all' }}>¿No podés escanear? Cargá esta clave a mano: <code>{secret}</code></p>}
        </>
      )}
      {modo === 'codigo' && <p className="muted small">Abrí tu app de autenticación y escribí el código de Mploya Admin.</p>}
      {modo !== 'cargando' && (
        <input className="otp" inputMode="numeric" autoComplete="one-time-code" maxLength={6} value={code} autoFocus
          aria-label="Código de 6 dígitos" onChange={(e) => setCode(e.target.value.replace(/\D/g, ''))} />
      )}
      {err && <div className="alert"><AlertCircle /><span>{err}</span></div>}
      <button className="btn primary" style={{ height: 40 }} disabled={busy || code.length !== 6}>{busy ? 'Verificando…' : 'Verificar'}</button>
      <button type="button" className="btn ghost" onClick={onSalir}>Cancelar y salir</button>
    </form>
  );
}
