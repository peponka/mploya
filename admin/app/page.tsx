'use client';
import { useState } from 'react';
import { Area, AreaChart, CartesianGrid, ResponsiveContainer, Tooltip, XAxis, YAxis, Bar, BarChart } from 'recharts';
import { Info } from 'lucide-react';
import { useRpc, PageHead, Kpi, Card, ErrorBox, Loading, Seg, Bars, Delta } from '@/components/ui';
import { useAdmin } from '@/components/AdminProvider';
import { usd, num, pct, hace, TIPOS } from '@/lib/format';

type D = {
  generated_at: string;
  users: Record<string, number>; roles: Record<string, number>;
  negocio: Record<string, any>; laboral: Record<string, number>; contenido: Record<string, number>;
  serie: { dia: string; registros: number; ingresos: number; postulaciones: number }[];
  paises: { pais: string; n: number }[];
};

export default function Dashboard() {
  const [dias, setDias] = useState<'30' | '90' | '365'>('30');
  const { data: d, error, loading, reload } = useRpc<D>('admin_dashboard', { p_days: Number(dias) });
  const { can } = useAdmin();
  const [serie, setSerie] = useState<'registros' | 'postulaciones' | 'ingresos'>('registros');

  return (
    <>
      <PageHead title="Dashboard" desc={d ? `Datos reales de la base, actualizados ${hace(d.generated_at)}.` : 'Estado general del negocio.'}>
        <Seg value={dias} onChange={setDias} options={[['30', '30 días'], ['90', '90 días'], ['365', '12 meses']]} />
        <button className="btn" onClick={reload}>Actualizar</button>
      </PageHead>
      {error && <ErrorBox error={error} onRetry={reload} />}
      {loading && !d && <div className="card"><Loading rows={8} /></div>}
      {d && (
        <>
          <div className="grid g4">
            <Kpi hero label="Usuarios registrados" value={num(d.users.total)} delta={pct(d.users.mes, d.users.mes_anterior)}
              sub={`${num(d.users.mes)} nuevos en 30 días`} href="/usuarios/" />
            <Kpi label="Ingresos últimos 30 días" value={usd(d.negocio.ingresos_30d)} href={can('finanzas_ver') ? '/finanzas/' : undefined}
              sub={`${usd(d.negocio.ingresos_total)} desde el inicio`} />
            <Kpi label="Activos hoy" value={num(d.users.dau)} sub={`${num(d.users.wau)} en 7 días · ${num(d.users.mau)} en 30`} />
            <Kpi label="Vacantes activas" value={num(d.laboral.vacantes_activas)} href={can('vacantes_ver') ? '/vacantes/' : undefined}
              sub={`${num(d.laboral.postulaciones_30d)} postulaciones en 30 días`} />
          </div>

          <div className="grid g-2-1 section">
            <Card title="Evolución" action={<Seg value={serie} onChange={setSerie} options={[['registros', 'Registros'], ['postulaciones', 'Postulaciones'], ['ingresos', 'Ingresos']]} />}>
              <div style={{ height: 260 }}>
                <ResponsiveContainer>
                  <AreaChart data={d.serie} margin={{ top: 8, right: 4, left: -18, bottom: 0 }}>
                    <defs><linearGradient id="ga" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stopColor="#1F5ED9" stopOpacity={0.28} /><stop offset="1" stopColor="#1F5ED9" stopOpacity={0} /></linearGradient></defs>
                    <CartesianGrid stroke="var(--line)" vertical={false} />
                    <XAxis dataKey="dia" tickFormatter={(s) => new Date(s + 'T12:00').toLocaleDateString('es-PY', { day: 'numeric', month: 'short' })} tick={{ fill: 'var(--soft)', fontSize: 11 }} axisLine={false} tickLine={false} minTickGap={28} />
                    <YAxis allowDecimals={false} tick={{ fill: 'var(--soft)', fontSize: 11 }} axisLine={false} tickLine={false} />
                    <Tooltip contentStyle={{ background: 'var(--surface)', border: '1px solid var(--line)', borderRadius: 10, fontSize: 12 }}
                      labelFormatter={(s) => new Date(s + 'T12:00').toLocaleDateString('es-PY', { weekday: 'short', day: 'numeric', month: 'long' })}
                      formatter={(v: number) => [serie === 'ingresos' ? usd(v) : v, serie === 'ingresos' ? 'Ingresos' : serie === 'registros' ? 'Registros' : 'Postulaciones']} />
                    <Area type="monotone" dataKey={serie} stroke="#1F5ED9" strokeWidth={2} fill="url(#ga)" />
                  </AreaChart>
                </ResponsiveContainer>
              </div>
            </Card>
            <Card title="Usuarios por tipo">
              <Bars data={['candidato', 'empresa', 'confidencial', 'headhunter', 'sin_rol'].filter((t) => d.roles[t]).map((t) => ({ label: TIPOS[t], n: d.roles[t] }))} />
              <div className="stat-list" style={{ marginTop: 16 }}>
                <div className="stat-row"><span>Perfiles completos</span><b>{num(d.users.completos)}</b></div>
                <div className="stat-row"><span>Perfiles incompletos</span><b>{num(d.users.incompletos)}</b></div>
                <div className="stat-row"><span>Registro sin terminar</span><b>{num(d.users.registro_abandonado)}</b></div>
              </div>
            </Card>
          </div>

          <div className="section">
            <h2>Usuarios</h2>
            <div className="grid g4">
              <Kpi label="Nuevos hoy" value={num(d.users.hoy)} sub={`Ayer: ${num(d.users.ayer)}`} />
              <Kpi label="Nuevos esta semana" value={num(d.users.semana)} />
              <Kpi label="Nuevos en 30 días" value={num(d.users.mes)} sub={<>vs. 30 días anteriores <Delta a={d.users.mes} b={d.users.mes_anterior} /></>} />
              <Kpi label="Sin actividad en 30 días" value={num(d.users.inactivos_30d)} />
              <Kpi label="Suspendidos" value={num(d.users.suspendidos)} href="/usuarios/?estado=suspendido" />
              <Kpi label="Eliminados" value={num(d.users.eliminados)} />
              <Kpi label="Usaron la app Android (30 d)" value={num(d.users.app_android_30d)} />
              <Kpi label="Usaron la web (30 d)" value={num(d.users.web_30d)} />
            </div>
          </div>

          <div className="section">
            <h2>Negocio</h2>
            {d.negocio.ordenes_pagas === 0 && (
              <div className="alert info" style={{ marginBottom: 12 }}><Info /><span>Todavía no hay pagos aprobados. Los indicadores de ingresos van a empezar a moverse con el primer cobro por dLocal.</span></div>
            )}
            <div className="grid g4">
              <Kpi label="Ingresos hoy" value={usd(d.negocio.ingresos_hoy)} sub={`Ayer: ${usd(d.negocio.ingresos_ayer)}`} />
              <Kpi label="Ingresos 7 días" value={usd(d.negocio.ingresos_7d)} />
              <Kpi label="Ingresos 12 meses" value={usd(d.negocio.ingresos_365d)} />
              <Kpi label="MRR" value={usd(d.negocio.mrr)} sub={`ARR ${usd(d.negocio.mrr * 12)}`} />
              <Kpi label="Planes pagos activos" value={num(d.negocio.planes_activos_pagos)} sub={`${num(d.negocio.planes_en_prueba)} en prueba gratis`} />
              <Kpi label="Créditos vendidos" value={num(d.negocio.creditos_vendidos)} href={can('finanzas_ver') ? '/creditos/' : undefined} />
              <Kpi label="Destacate vendidos" value={num(d.negocio.boosts_vendidos)} sub={`${num(d.negocio.boosts_activos)} activos ahora`} href={can('finanzas_ver') ? '/boosts/' : undefined} />
              <Kpi label="Ticket promedio" value={d.negocio.ordenes_pagas ? usd(d.negocio.ingresos_total / d.negocio.ordenes_pagas) : null}
                na={d.negocio.ordenes_pagas ? undefined : 'Datos insuficientes'} />
              <Kpi label="Conversión a pago" value={d.users.total ? `${((d.negocio.pagadores / d.users.total) * 100).toFixed(1)}%` : null}
                sub={`${num(d.negocio.pagadores)} personas pagaron`} />
              <Kpi label="Pagos pendientes" value={num(d.negocio.ordenes_pendientes)} href={can('finanzas_ver') ? '/pagos/?estado=pending' : undefined} />
              <Kpi label="Pagos rechazados" value={num(d.negocio.ordenes_rechazadas)} href={can('finanzas_ver') ? '/pagos/?estado=rejected' : undefined} />
            </div>
          </div>

          <div className="grid g2 section">
            <Card title="Trabajo">
              <div className="stat-list">
                <div className="stat-row"><span>Vacantes publicadas hoy</span><b>{num(d.laboral.vacantes_hoy)}</b></div>
                <div className="stat-row"><span>Vacantes totales / cerradas</span><b>{num(d.laboral.vacantes_total)} / {num(d.laboral.vacantes_cerradas)}</b></div>
                <div className="stat-row"><span>Vistas de vacantes (30 d)</span><b>{num(d.laboral.vistas_vacantes_30d)}</b></div>
                <div className="stat-row"><span>Postulaciones totales</span><b>{num(d.laboral.postulaciones)}</b></div>
                <div className="stat-row"><span>Matches</span><b>{num(d.laboral.matches)}</b></div>
                <div className="stat-row"><span>Entrevistas próximas / totales</span><b>{num(d.laboral.entrevistas_programadas)} / {num(d.laboral.entrevistas_total)}</b></div>
                <div className="stat-row"><span>Ofertas enviadas</span><b>{num(d.laboral.ofertas)}</b></div>
                <div className="stat-row"><span>Contrataciones confirmadas</span><b>{num(d.laboral.contrataciones)}</b></div>
              </div>
            </Card>
            <Card title="Contenido">
              <div className="stat-list">
                <div className="stat-row"><span>Perfiles con video</span><b>{num(d.contenido.videos_perfil)}</b></div>
                <div className="stat-row"><span>Historias activas</span><b>{num(d.contenido.historias_activas)}</b></div>
                <div className="stat-row"><span>Historias publicadas hoy</span><b>{num(d.contenido.historias_hoy)}</b></div>
                <div className="stat-row"><span>Vistas de historias</span><b>{num(d.contenido.vistas_historias)}</b></div>
                <div className="stat-row"><span>Reacciones a historias</span><b>{num(d.contenido.reacciones_historias)}</b></div>
                <div className="stat-row"><span>Denuncias pendientes</span><b style={{ color: d.contenido.denuncias_pendientes ? 'var(--bad)' : undefined }}>{num(d.contenido.denuncias_pendientes)}</b></div>
                <div className="stat-row"><span>Denuncias totales</span><b>{num(d.contenido.denuncias_total)}</b></div>
              </div>
            </Card>
          </div>

          <div className="grid g2 section">
            <Card title="Usuarios por país">
              <div style={{ height: 220 }}>
                <ResponsiveContainer>
                  <BarChart data={d.paises.slice(0, 8)} layout="vertical" margin={{ left: 0, right: 16 }}>
                    <XAxis type="number" hide allowDecimals={false} />
                    <YAxis type="category" dataKey="pais" width={44} tick={{ fill: 'var(--soft)', fontSize: 12 }} axisLine={false} tickLine={false}
                      tickFormatter={(p) => (p === '—' ? 'Sin país' : p)} />
                    <Tooltip cursor={{ fill: 'var(--surface-2)' }} contentStyle={{ background: 'var(--surface)', border: '1px solid var(--line)', borderRadius: 10, fontSize: 12 }} formatter={(v: number) => [v, 'Usuarios']} />
                    <Bar dataKey="n" fill="#1F5ED9" radius={[0, 6, 6, 0]} barSize={16} />
                  </BarChart>
                </ResponsiveContainer>
              </div>
              {d.paises[0]?.pais === '—' && <p className="muted small">La mayoría de las cuentas son anteriores a que la app guardara el país.</p>}
            </Card>
            <Card title="Cómo se calculan">
              <ul className="muted small" style={{ margin: 0, paddingLeft: 18, display: 'grid', gap: 6 }}>
                <li><b>Activos:</b> personas que usaron su sesión en la ventana (24 h, 7 o 30 días). Si alguien cerró sesión, no cuenta hasta volver a entrar.</li>
                <li><b>App / web:</b> se distingue por el dispositivo de la sesión. iOS todavía no existe.</li>
                <li><b>Perfil completo:</b> nombre, más video (candidatos) o descripción (empresas y headhunters). La foto no cuenta porque el video hace de portada.</li>
                <li><b>Ingresos:</b> solo órdenes de dLocal aprobadas, en USD brutos. dLocal no informa su comisión: el neto figura como dato pendiente.</li>
                <li><b>MRR:</b> planes pagos vigentes llevados a 30 días.</li>
              </ul>
            </Card>
          </div>
        </>
      )}
    </>
  );
}
