'use client';
import { useState } from 'react';
import { Pencil, AlertTriangle } from 'lucide-react';
import { useRpc, PageHead, Card, ErrorBox, Loading, ReasonDialog, TipoBadge } from '@/components/ui';
import { useAdmin } from '@/components/AdminProvider';
import { rpc } from '@/lib/supabase';
import { usd } from '@/lib/format';

type P = { product_key: string; kind: 'credits' | 'plan' | 'boost'; name: string; amount_usd: number; credits: number | null; days: number | null;
  boost_type: string | null; roles: string[]; trial_days: number; active: boolean; sort: number };

const GRUPO: Record<string, string> = { plan: 'Planes', credits: 'Paquetes de créditos', boost: 'Destacate' };

export default function Precios() {
  const { can, toast } = useAdmin();
  const { data, error, loading, reload } = useRpc<P[]>('admin_products');
  const [edit, setEdit] = useState<P | null>(null);
  const [f, setF] = useState({ amount: 0, days: 0, credits: 0, trial: 0, active: true });
  const abrir = (p: P) => { setEdit(p); setF({ amount: Number(p.amount_usd), days: p.days ?? 0, credits: p.credits ?? 0, trial: p.trial_days, active: p.active }); };

  return (
    <>
      <PageHead title="Precios y planes" desc="Lo que se cobra en la app sale de esta tabla. Un cambio acá aplica a las compras nuevas al instante; no toca a quien ya pagó." />
      {error && <ErrorBox error={error} onRetry={reload} />}
      {loading && !data && <div className="card"><Loading /></div>}
      {data && (['plan', 'credits', 'boost'] as const).map((k) => (
        <div key={k} className="section">
          <Card title={GRUPO[k]} pad={false}>
            <div className="table-wrap"><table>
              <thead><tr><th>Producto</th><th>Para</th><th className="r">Precio</th><th className="r">{k === 'credits' ? 'Créditos' : 'Días'}</th>{k === 'plan' && <th className="r">Prueba gratis</th>}<th>Estado</th>{can('precios_editar') && <th />}</tr></thead>
              <tbody>{data.filter((p) => p.kind === k).map((p) => (
                <tr key={p.product_key}>
                  <td><b style={{ color: 'var(--ink)' }}>{p.name}</b><div className="muted small" style={{ fontFamily: 'ui-monospace, monospace' }}>{p.product_key}</div></td>
                  <td><div style={{ display: 'flex', gap: 4, flexWrap: 'wrap' }}>{p.roles.map((r) => <TipoBadge key={r} tipo={r} />)}</div></td>
                  <td className="r"><b style={{ color: 'var(--ink)' }}>{usd(Number(p.amount_usd))}</b></td>
                  <td className="r">{k === 'credits' ? p.credits : p.days}</td>
                  {k === 'plan' && <td className="r">{p.trial_days ? `${p.trial_days} días` : '—'}</td>}
                  <td>{p.active ? <span className="badge ok"><span className="dot" />A la venta</span> : <span className="badge">Apagado</span>}</td>
                  {can('precios_editar') && <td><button className="btn sm" onClick={() => abrir(p)}><Pencil /> Editar</button></td>}
                </tr>
              ))}</tbody>
            </table></div>
          </Card>
        </div>
      ))}
      <p className="muted small" style={{ marginTop: 12 }}>Los planes Empresa Standard y Premium están cargados pero apagados. Prenderlos acá los deja con precio, pero la app todavía no los ofrece ni aplica el radio de búsqueda: eso es un cambio en la app.</p>
      {edit && (
        <ReasonDialog title={`Editar ${edit.name}`} confirm="Guardar cambio" onClose={() => setEdit(null)}
          extra={
            <div style={{ display: 'grid', gap: 10 }}>
              <label className="small muted">Precio en USD<input className="input" style={{ width: '100%', marginTop: 4 }} type="number" step="0.01" min="0.5" value={f.amount} onChange={(e) => setF({ ...f, amount: parseFloat(e.target.value) })} /></label>
              {edit.kind === 'credits'
                ? <label className="small muted">Créditos del paquete<input className="input" style={{ width: '100%', marginTop: 4 }} type="number" min="1" value={f.credits} onChange={(e) => setF({ ...f, credits: parseInt(e.target.value, 10) })} /></label>
                : <label className="small muted">Duración en días<input className="input" style={{ width: '100%', marginTop: 4 }} type="number" min="1" value={f.days} onChange={(e) => setF({ ...f, days: parseInt(e.target.value, 10) })} /></label>}
              {edit.kind === 'plan' && <label className="small muted">Días de prueba gratis<input className="input" style={{ width: '100%', marginTop: 4 }} type="number" min="0" value={f.trial} onChange={(e) => setF({ ...f, trial: parseInt(e.target.value, 10) })} /></label>}
              <label style={{ display: 'flex', gap: 8, alignItems: 'center' }}><input type="checkbox" checked={f.active} onChange={(e) => setF({ ...f, active: e.target.checked })} /> A la venta</label>
              {f.active && !edit.active && edit.product_key.startsWith('plan_empresa') && (
                <div className="alert warn"><AlertTriangle /><span>La app todavía no muestra este plan. Prenderlo solo lo habilita en la base.</span></div>
              )}
            </div>
          }
          onConfirm={async (r) => {
            await rpc('admin_update_product', { p_key: edit.product_key, p_amount: f.amount, p_days: f.days || null, p_credits: f.credits || null, p_trial_days: f.trial, p_active: f.active, p_reason: r });
            toast('Precio actualizado'); reload();
          }} />
      )}
    </>
  );
}
