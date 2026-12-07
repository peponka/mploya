'use client';
import { useState } from 'react';
import { useRpc, PageHead, Card, ErrorBox, Loading, Seg, Kpi, Bars } from '@/components/ui';
import { num } from '@/lib/format';

type F = { vistas: number; postulaciones: number; por_estado: Record<string, number>; entrevistas: number; ofertas: number; ofertas_aceptadas: number;
  contrataciones: number; dias_promedio_contratacion: number | null; top_vacantes: { titulo: string; n: number }[]; placements_headhunter: number };

const ESTADOS: Record<string, string> = { pending: 'Pendiente', reviewed: 'Revisada', shortlisted: 'Preseleccionada', interview: 'Entrevista', accepted: 'Aceptada', rejected: 'Rechazada', hired: 'Contratada' };

export default function Postulaciones() {
  const [dias, setDias] = useState<'30' | '90' | '365' | '3650'>('90');
  const { data: f, error, loading, reload } = useRpc<F>('admin_funnel', { p_days: Number(dias) });
  const pasos = f ? [
    ['Vistas de vacantes', f.vistas], ['Postulaciones', f.postulaciones], ['Entrevistas', f.entrevistas], ['Ofertas', f.ofertas], ['Contrataciones', f.contrataciones],
  ] as [string, number][] : [];
  const max = Math.max(1, ...pasos.map((p) => p[1]));

  return (
    <>
      <PageHead title="Postulaciones y procesos" desc="El embudo completo, de la vista de la vacante a la contratación. El admin supervisa: no interviene en las decisiones de las empresas.">
        <Seg value={dias} onChange={setDias} options={[['30', '30 días'], ['90', '90 días'], ['365', '12 meses'], ['3650', 'Todo']]} />
      </PageHead>
      {error && <ErrorBox error={error} onRetry={reload} />}
      {loading && !f && <div className="card"><Loading /></div>}
      {f && (
        <>
          <div className="grid g4">
            <Kpi label="Postulaciones" value={num(f.postulaciones)} />
            <Kpi label="Entrevistas" value={num(f.entrevistas)} />
            <Kpi label="Contrataciones" value={num(f.contrataciones)} sub={`${num(f.placements_headhunter)} colocaciones de headhunters`} />
            <Kpi label="Días promedio hasta contratar" value={f.dias_promedio_contratacion ?? null} na={f.dias_promedio_contratacion == null ? 'Datos insuficientes' : undefined} />
          </div>
          <div className="grid g-2-1 section">
            <Card title="Embudo">
              <div className="funnel">
                {pasos.map(([l, n], i) => (
                  <div key={l} className="funnel-row">
                    <span>{l}</span>
                    <span className="funnel-bar"><i style={{ width: `${(n / max) * 100}%` }} /></span>
                    <span className="num" style={{ textAlign: 'right' }}><b style={{ color: 'var(--ink)' }}>{num(n)}</b>
                      {i > 0 && pasos[i - 1][1] > 0 && <div className="muted small">{Math.round((n / pasos[i - 1][1]) * 100)}%</div>}</span>
                  </div>
                ))}
              </div>
              {f.vistas === 0 && <p className="muted small" style={{ marginTop: 12 }}>Las vistas de vacantes se registran desde la versión que agregó el contador; las anteriores no se cuentan.</p>}
            </Card>
            <Card title="Postulaciones por estado">
              <Bars data={Object.entries(f.por_estado).map(([k, n]) => ({ label: ESTADOS[k] ?? k, n }))} />
              <div className="stat-list" style={{ marginTop: 14 }}>
                <div className="stat-row"><span>Ofertas aceptadas</span><b>{num(f.ofertas_aceptadas)} de {num(f.ofertas)}</b></div>
              </div>
            </Card>
          </div>
          <div className="section">
            <Card title="Vacantes con más postulaciones"><Bars data={f.top_vacantes.map((t) => ({ label: t.titulo, n: t.n }))} /></Card>
          </div>
        </>
      )}
    </>
  );
}
