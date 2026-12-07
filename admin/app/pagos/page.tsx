'use client';
import { Suspense, useState } from 'react';
import { useSearchParams } from 'next/navigation';
import { useRpc, PageHead, ErrorBox, Loading, Empty, Pager, TipoBadge, ExportBtn } from '@/components/ui';
import { UserDrawer } from '@/components/UsersList';
import { fecha, usd, ESTADOS_PAGO } from '@/lib/format';

type P = { id: string; fecha: string; pagado: string | null; aplicado: string | null; usuario_id: string; tipo: string; pais: string | null; usuario: string;
  producto: string; clase: string; monto: number; moneda: string; estado: string; proveedor: string; id_externo: string | null; estado_proveedor: string | null };

export default function Page() { return <Suspense fallback={<div className="card"><Loading /></div>}><Pagos /></Suspense>; }

function Pagos() {
  const sp = useSearchParams();
  const [estado, setEstado] = useState(sp.get('estado') ?? '');
  const [offset, setOffset] = useState(0);
  const [sel, setSel] = useState<string | null>(null);
  const { data, error, loading, reload } = useRpc<{ total: number; rows: P[] }>('admin_payments', { p_estado: estado || null, p_limit: 50, p_offset: offset });
  const cls = (e: string) => (e === 'paid' ? 'ok' : e === 'rejected' ? 'bad' : e === 'pending' || e === 'review' ? 'warn' : '');

  return (
    <>
      <PageHead title="Pagos y transacciones" desc="Cada orden de pago con su estado en dLocal. Los créditos o el plan se acreditan solo cuando dLocal confirma el pago en el servidor.">
        <ExportBtn modulo="pagos" filas={(data?.rows ?? []) as unknown as Record<string, unknown>[]} />
      </PageHead>
      <div className="toolbar">
        <select className="select" value={estado} onChange={(e) => { setEstado(e.target.value); setOffset(0); }} aria-label="Estado del pago">
          <option value="">Todos los estados</option>
          {Object.entries(ESTADOS_PAGO).map(([k, v]) => <option key={k} value={k}>{v}</option>)}
        </select>
      </div>
      {error && <ErrorBox error={error} onRetry={reload} />}
      <div className="card">
        {loading && !data ? <Loading /> : !data?.rows.length ? <Empty title="Todavía no hay pagos">Cuando alguien compre créditos, un plan o Destacate, aparece acá.</Empty> : (
          <>
            <div className="table-wrap"><table>
              <thead><tr><th>Fecha</th><th>Usuario</th><th>Producto</th><th>Estado</th><th>Proveedor</th><th>ID externo</th><th className="r">Monto</th></tr></thead>
              <tbody>{data.rows.map((p) => (
                <tr key={p.id} className="click" onClick={() => setSel(p.usuario_id)}>
                  <td className="muted">{fecha(p.fecha, true)}</td>
                  <td><span className="nm" style={{ color: 'var(--ink)', fontWeight: 600 }}>{p.usuario ?? '—'}</span> <TipoBadge tipo={p.tipo} /></td>
                  <td>{p.producto}</td>
                  <td><span className={`badge ${cls(p.estado)}`}>{ESTADOS_PAGO[p.estado] ?? p.estado}</span>{p.estado === 'paid' && !p.aplicado && <span className="badge bad" style={{ marginLeft: 6 }}>Sin acreditar</span>}</td>
                  <td className="muted">{p.proveedor === 'dlocalgo' ? 'dLocal Go' : p.proveedor}</td>
                  <td className="muted small" style={{ fontFamily: 'ui-monospace, monospace' }}>{p.id_externo ?? '—'}</td>
                  <td className="r"><b style={{ color: 'var(--ink)' }}>{usd(Number(p.monto))}</b></td>
                </tr>
              ))}</tbody>
            </table></div>
            <Pager total={data.total} limit={50} offset={offset} onChange={setOffset} />
          </>
        )}
      </div>
      {sel && <UserDrawer id={sel} onClose={() => setSel(null)} />}
    </>
  );
}
