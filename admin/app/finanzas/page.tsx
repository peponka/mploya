'use client';
import { Info } from 'lucide-react';
import { useRpc, PageHead, Card, ErrorBox, Loading, Kpi, Bars } from '@/components/ui';
import { usd, num, TIPOS } from '@/lib/format';

type F = { bruto_total: number; bruto_30d: number; por_producto: { producto: string; n: number; monto: number }[]; por_clase: Record<string, number>;
  por_rol: Record<string, number>; por_pais: Record<string, number>; por_mes: { mes: string; monto: number }[]; recurrente: number; no_recurrente: number;
  mrr: number; pagadores: number; usuarios: number; planes_vencidos_30d: number; planes_activos_pagos: number; ordenes_por_estado: Record<string, number> };

const CLASE: Record<string, string> = { plan: 'Planes', credits: 'Créditos', boost: 'Destacate' };
const INSUF = 'Datos insuficientes';

export default function Finanzas() {
  const { data: f, error, loading, reload } = useRpc<F>('admin_finance');
  const sinPagos = f && f.pagadores === 0;
  const churn = f && f.planes_activos_pagos + f.planes_vencidos_30d > 0 ? Math.round((f.planes_vencidos_30d / (f.planes_activos_pagos + f.planes_vencidos_30d)) * 100) : null;

  return (
    <>
      <PageHead title="Finanzas" desc="Cuánto genera Mploya. Todo sale de los pagos aprobados por dLocal, en USD." />
      {error && <ErrorBox error={error} onRetry={reload} />}
      {loading && !f && <div className="card"><Loading /></div>}
      {f && (
        <>
          {sinPagos && <div className="alert info" style={{ marginBottom: 14 }}><Info /><span>Todavía no entró ningún pago aprobado. Las métricas que dependen de ventas muestran “{INSUF}” en vez de inventar un número.</span></div>}
          <div className="grid g4">
            <Kpi hero label="Facturación bruta total" value={usd(f.bruto_total)} sub={`${usd(f.bruto_30d)} en los últimos 30 días`} />
            <Kpi label="MRR" value={usd(f.mrr)} sub={`ARR ${usd(f.mrr * 12)}`} />
            <Kpi label="ARPU" value={f.usuarios ? usd(f.bruto_total / f.usuarios) : null} na={sinPagos ? INSUF : undefined} sub="ingreso total / usuarios" />
            <Kpi label="ARPPU" value={f.pagadores ? usd(f.bruto_total / f.pagadores) : null} na={sinPagos ? INSUF : undefined} sub="ingreso total / quienes pagaron" />
            <Kpi label="Ingresos recurrentes" value={usd(f.recurrente)} sub="planes" />
            <Kpi label="Ingresos no recurrentes" value={usd(f.no_recurrente)} sub="créditos y Destacate" />
            <Kpi label="Conversión a pago" value={f.usuarios ? `${((f.pagadores / f.usuarios) * 100).toFixed(1)}%` : '—'} sub={`${num(f.pagadores)} de ${num(f.usuarios)}`} />
            <Kpi label="Churn de planes (30 d)" value={churn != null ? `${churn}%` : null} na={churn == null ? INSUF : undefined} />
          </div>
          <div className="grid g3 section">
            <Card title="Por producto"><Bars data={f.por_producto.map((p) => ({ label: p.producto, n: Number(p.monto) }))} fmt={usd} /></Card>
            <Card title="Por tipo de cuenta"><Bars data={Object.entries(f.por_rol).map(([k, v]) => ({ label: TIPOS[k] ?? k, n: Number(v) }))} fmt={usd} /></Card>
            <Card title="Por país"><Bars data={Object.entries(f.por_pais).map(([k, v]) => ({ label: k === '—' ? 'Sin país' : k, n: Number(v) }))} fmt={usd} /></Card>
          </div>
          <div className="grid g2 section">
            <Card title="Por mes"><Bars data={f.por_mes.map((m) => ({ label: m.mes, n: Number(m.monto) }))} fmt={usd} /></Card>
            <Card title="Lo que todavía no se puede medir">
              <ul className="muted small" style={{ margin: 0, paddingLeft: 18, display: 'grid', gap: 6 }}>
                <li><b>Ingreso neto y comisiones:</b> dLocal no devuelve su comisión en la notificación. Hay que cargarla desde la liquidación o consultar su API de reportes.</li>
                <li><b>Impuestos:</b> no se calculan ni se guardan todavía.</li>
                <li><b>Reembolsos y contracargos:</b> no hay flujo de reembolso integrado.</li>
                <li><b>CAC y LTV:</b> falta registrar el gasto en marketing.</li>
                <li><b>Google Play / App Store:</b> no hay cobros por las tiendas todavía.</li>
              </ul>
            </Card>
          </div>
        </>
      )}
    </>
  );
}
