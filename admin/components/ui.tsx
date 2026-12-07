'use client';
import { useCallback, useEffect, useState } from 'react';
import Link from 'next/link';
import { AlertCircle, X, Download, RefreshCw, ChevronLeft, ChevronRight } from 'lucide-react';
import { rpc } from '@/lib/supabase';
import { descargarCSV, pct, TIPOS } from '@/lib/format';
import { useAdmin } from './AdminProvider';

/** Llama a una función admin_* y maneja carga/error/recarga. */
export function useRpc<T>(fn: string, params: Record<string, unknown> = {}, deps: unknown[] = []) {
  const [data, setData] = useState<T | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [loading, setLoading] = useState(true);
  const key = JSON.stringify(params);
  const load = useCallback(async () => {
    setLoading(true); setError(null);
    try { setData(await rpc<T>(fn, params)); } catch (e) { setError((e as Error).message); }
    setLoading(false);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [fn, key, ...deps]);
  useEffect(() => { load(); }, [load]);
  return { data, error, loading, reload: load };
}

export function PageHead({ title, desc, children }: { title: string; desc?: string; children?: React.ReactNode }) {
  return (
    <div className="pagehead">
      <div><h1>{title}</h1>{desc && <p>{desc}</p>}</div>
      {children && <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>{children}</div>}
    </div>
  );
}

export function ErrorBox({ error, onRetry }: { error: string; onRetry?: () => void }) {
  return (
    <div className="alert" role="alert"><AlertCircle /><div style={{ flex: 1 }}>{error}</div>
      {onRetry && <button className="btn sm" onClick={onRetry}><RefreshCw /> Reintentar</button>}
    </div>
  );
}

export function Kpi({ label, value, sub, href, delta, hero, na }: {
  label: string; value: React.ReactNode; sub?: React.ReactNode; href?: string; delta?: number | null; hero?: boolean; na?: string;
}) {
  const body = (
    <>
      <span className="lbl">{label}</span>
      <span className="val">{na ? <span className="na">{na}</span> : value}</span>
      {(sub || delta != null) && (
        <span className="sub">
          {delta != null && <span className={`delta ${delta >= 0 ? 'up' : 'down'}`}>{delta >= 0 ? '▲' : '▼'} {Math.abs(delta)}% </span>}
          {sub}
        </span>
      )}
    </>
  );
  const cls = `card kpi${hero ? ' hero' : ''}`;
  return href ? <Link href={href} className={cls}>{body}</Link> : <div className={cls}>{body}</div>;
}

export const Delta = ({ a, b }: { a: number; b: number }) => {
  const d = pct(a, b);
  return d == null ? null : <span className={`delta ${d >= 0 ? 'up' : 'down'}`}>{d >= 0 ? '▲' : '▼'} {Math.abs(d)}%</span>;
};

export function Card({ title, action, children, pad = true }: { title?: React.ReactNode; action?: React.ReactNode; children: React.ReactNode; pad?: boolean }) {
  return (
    <section className="card">
      {(title || action) && <div className="card-h">{typeof title === 'string' ? <h2>{title}</h2> : title}{action}</div>}
      <div className={pad ? 'card-b' : ''} style={!pad && title ? { marginTop: 12 } : undefined}>{children}</div>
    </section>
  );
}

export function Empty({ title, children }: { title: string; children?: React.ReactNode }) {
  return <div className="empty"><h3>{title}</h3>{children && <p style={{ marginTop: 4 }}>{children}</p>}</div>;
}

export function Loading({ rows = 6 }: { rows?: number }) {
  return <div style={{ display: 'grid', gap: 10, padding: 18 }}>{Array.from({ length: rows }).map((_, i) => <div key={i} className="skel" style={{ height: 18, width: `${90 - (i % 3) * 15}%` }} />)}</div>;
}

export const TipoBadge = ({ tipo }: { tipo: string }) => (
  <span className={`badge ${tipo === 'empresa' ? 'blue' : tipo === 'confidencial' ? 'warn' : tipo === 'headhunter' ? 'ok' : ''}`}>{TIPOS[tipo] ?? tipo}</span>
);

export function Avatar({ src, name }: { src?: string | null; name?: string | null }) {
  // eslint-disable-next-line @next/next/no-img-element
  if (src) return <img className="av" src={src} alt="" loading="lazy" />;
  const ini = (name ?? '?').split(/\s+/).map((s) => s[0]).slice(0, 2).join('').toUpperCase();
  return <span className="av" aria-hidden="true">{ini}</span>;
}

export function Pager({ total, limit, offset, onChange }: { total: number; limit: number; offset: number; onChange: (o: number) => void }) {
  if (total <= limit) return <div className="pager"><span>{total} {total === 1 ? 'resultado' : 'resultados'}</span></div>;
  return (
    <div className="pager">
      <span>{offset + 1}–{Math.min(offset + limit, total)} de {total}</span>
      <div style={{ display: 'flex', gap: 6 }}>
        <button className="btn sm" disabled={offset === 0} onClick={() => onChange(Math.max(0, offset - limit))} aria-label="Anterior"><ChevronLeft /></button>
        <button className="btn sm" disabled={offset + limit >= total} onClick={() => onChange(offset + limit)} aria-label="Siguiente"><ChevronRight /></button>
      </div>
    </div>
  );
}

/** Botón de exportación: registra la exportación en la auditoría antes de bajar el archivo. */
export function ExportBtn({ modulo, filas }: { modulo: string; filas: Record<string, unknown>[] }) {
  const { toast } = useAdmin();
  return (
    <button className="btn" disabled={!filas.length} onClick={async () => {
      try { await rpc('admin_log_export', { p_module: modulo, p_rows: filas.length }); descargarCSV(modulo, filas); }
      catch (e) { toast((e as Error).message); }
    }}><Download /> Exportar CSV</button>
  );
}

/** Pide motivo (obligatorio) antes de una acción sensible. */
export function ReasonDialog({ title, desc, confirm, danger, onClose, onConfirm, extra }: {
  title: string; desc?: React.ReactNode; confirm: string; danger?: boolean; extra?: React.ReactNode;
  onClose: () => void; onConfirm: (reason: string) => Promise<void>;
}) {
  const [reason, setReason] = useState('');
  const [err, setErr] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  useEffect(() => {
    const k = (e: KeyboardEvent) => { if (e.key === 'Escape') onClose(); };
    window.addEventListener('keydown', k); return () => window.removeEventListener('keydown', k);
  }, [onClose]);
  return (
    <div className="overlay" onMouseDown={(e) => e.target === e.currentTarget && onClose()}>
      <form className="dialog" role="dialog" aria-modal="true" aria-label={title} onSubmit={async (e) => {
        e.preventDefault(); setBusy(true); setErr(null);
        try { await onConfirm(reason.trim()); onClose(); } catch (x) { setErr((x as Error).message); }
        setBusy(false);
      }}>
        <h2>{title}</h2>
        {desc && <div className="muted">{desc}</div>}
        {extra}
        <label className="small muted" htmlFor="motivo">Motivo (queda en la auditoría)</label>
        <textarea id="motivo" value={reason} onChange={(e) => setReason(e.target.value)} autoFocus placeholder="Ej.: denuncia confirmada por suplantación de identidad" />
        {err && <div className="alert"><AlertCircle /><span>{err}</span></div>}
        <div className="acts">
          <button type="button" className="btn" onClick={onClose}>Cancelar</button>
          <button className={`btn ${danger ? 'danger' : 'primary'}`} disabled={busy || reason.trim().length < 5}>{busy ? 'Guardando…' : confirm}</button>
        </div>
      </form>
    </div>
  );
}

export function Drawer({ title, onClose, children }: { title: React.ReactNode; onClose: () => void; children: React.ReactNode }) {
  useEffect(() => {
    const k = (e: KeyboardEvent) => { if (e.key === 'Escape') onClose(); };
    window.addEventListener('keydown', k); return () => window.removeEventListener('keydown', k);
  }, [onClose]);
  return (
    <>
      <div className="overlay" style={{ background: 'rgba(8,15,28,.3)', zIndex: 45 }} onClick={onClose} />
      <aside className="drawer" role="dialog" aria-modal="true">
        <div className="drawer-h"><h2>{title}</h2><button className="iconbtn" onClick={onClose} aria-label="Cerrar"><X /></button></div>
        <div className="drawer-b">{children}</div>
      </aside>
    </>
  );
}

export function Seg<T extends string>({ value, options, onChange }: { value: T; options: [T, string][]; onChange: (v: T) => void }) {
  return (
    <div className="seg" role="tablist">
      {options.map(([v, l]) => <button key={v} type="button" role="tab" aria-selected={value === v} className={value === v ? 'on' : ''} onClick={() => onChange(v)}>{l}</button>)}
    </div>
  );
}

export function Bars({ data, fmt }: { data: { label: string; n: number }[]; fmt?: (n: number) => string }) {
  const max = Math.max(1, ...data.map((d) => d.n));
  if (!data.length) return <Empty title="Sin datos todavía" />;
  return (
    <div className="bars">
      {data.map((d) => (
        <div key={d.label} className="bar-row">
          <span style={{ overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }} title={d.label}>{d.label}</span>
          <span className="track"><i style={{ width: `${(d.n / max) * 100}%` }} /></span>
          <b className="num" style={{ textAlign: 'right', color: 'var(--ink)' }}>{fmt ? fmt(d.n) : d.n}</b>
        </div>
      ))}
    </div>
  );
}
