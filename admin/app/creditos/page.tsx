'use client';
import { useState } from 'react';
import { useRpc, PageHead, Card, ErrorBox, Loading, Empty, Kpi, TipoBadge } from '@/components/ui';
import { UserDrawer } from '@/components/UsersList';
import { fecha, num } from '@/lib/format';

type C = { saldo_total: number; consumidos: number; vendidos: number; precio_desbloqueo: Record<string, number> | null;
  billeteras: { id: string; nombre: string; tipo: string; saldo: number; actualizado: string }[];
  movimientos: { fecha: string; tipo: string; actor: string; detalle: string; creditos: number; saldo: number }[] };

export default function Creditos() {
  const { data: c, error, loading, reload } = useRpc<C>('admin_credits', { p_limit: 100 });
  const [sel, setSel] = useState<string | null>(null);
  return (
    <>
      <PageHead title="Créditos" desc="Empresas y headhunters usan créditos para desbloquear candidatos confidenciales. Los saldos solo cambian por compra, consumo o ajuste auditado." />
      {error && <ErrorBox error={error} onRetry={reload} />}
      {loading && !c && <div className="card"><Loading /></div>}
      {c && (
        <>
          <div className="grid g4">
            <Kpi label="Saldo total en billeteras" value={num(c.saldo_total)} />
            <Kpi label="Créditos vendidos" value={num(c.vendidos)} />
            <Kpi label="Créditos consumidos" value={num(c.consumidos)} />
            <Kpi label="Costo de un desbloqueo" value={c.precio_desbloqueo?.stealth_profile != null ? `${c.precio_desbloqueo.stealth_profile} crédito${c.precio_desbloqueo.stealth_profile === 1 ? '' : 's'}` : '—'} />
          </div>
          <p className="muted small" style={{ marginTop: 10 }}>Parte del saldo es promocional (créditos de bienvenida y referidos) y no proviene de ventas.</p>
          <div className="grid g2 section">
            <Card title="Billeteras" pad={false}>
              {!c.billeteras.length ? <Empty title="Sin billeteras" /> : (
                <div className="table-wrap"><table>
                  <thead><tr><th>Cuenta</th><th>Tipo</th><th>Última modificación</th><th className="r">Saldo</th></tr></thead>
                  <tbody>{c.billeteras.map((w) => (
                    <tr key={w.id} className="click" onClick={() => setSel(w.id)}><td><b style={{ color: 'var(--ink)' }}>{w.nombre ?? '—'}</b></td><td><TipoBadge tipo={w.tipo} /></td><td className="muted">{fecha(w.actualizado)}</td><td className="r">{num(w.saldo)}</td></tr>
                  ))}</tbody>
                </table></div>
              )}
            </Card>
            <Card title="Movimientos" pad={false}>
              {!c.movimientos.length ? <Empty title="Sin movimientos todavía" /> : (
                <div className="table-wrap"><table>
                  <thead><tr><th>Fecha</th><th>Cuenta</th><th>Detalle</th><th className="r">Créditos</th><th className="r">Saldo</th></tr></thead>
                  <tbody>{c.movimientos.map((m, i) => (
                    <tr key={i}><td className="muted">{fecha(m.fecha, true)}</td><td>{m.actor ?? '—'}</td>
                      <td>{m.tipo === 'ajuste_admin' ? <span className="badge blue">Ajuste admin</span> : null} <span className="muted">{m.detalle}</span></td>
                      <td className="r" style={{ color: m.creditos < 0 ? 'var(--bad)' : 'var(--ok)', fontWeight: 600 }}>{m.creditos > 0 ? '+' : ''}{m.creditos}</td><td className="r">{m.saldo ?? '—'}</td></tr>
                  ))}</tbody>
                </table></div>
              )}
            </Card>
          </div>
        </>
      )}
      {sel && <UserDrawer id={sel} onClose={() => setSel(null)} onChanged={reload} />}
    </>
  );
}
