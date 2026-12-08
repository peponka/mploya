'use client';
import { useState } from 'react';
import { Area, AreaChart, CartesianGrid, ResponsiveContainer, Tooltip, XAxis, YAxis } from 'recharts';
import { Info } from 'lucide-react';
import { useRpc, PageHead, Card, ErrorBox, Loading, Seg, Kpi, Bars } from '@/components/ui';
import { num, fecha } from '@/lib/format';

type A = {
  eventos: number; usuarios_con_eventos: number; primer_evento: string | null;
  diario: { dia: string; activos: number; eventos: number }[];
  embudo: Record<string, number>;
  retencion: Record<string, number>;
  pantallas: { nombre: string; n: number; personas: number }[];
  acciones: { nombre: string; n: number; personas: number }[];
  plataformas: Record<string, number>;
};

const NOMBRES: Record<string, string> = {
  feed: 'Feed', perfil: 'Mi perfil', mensajes: 'Mensajes', notificaciones: 'Notificaciones', vacantes: 'Vacantes',
  buscar: 'Buscar', ajustes: 'Ajustes', historias: 'Historias', mapa: 'Mapa', postulaciones: 'Postulaciones',
  app_abierta: 'Abrió la app', registro_rol: 'Eligió su rol', perfil_guardado: 'Completó su perfil', video_subido: 'Subió su video',
  postulacion_enviada: 'Se postuló', vacante_publicada: 'Publicó una vacante', mensaje_enviado: 'Mandó un mensaje',
  perfil_visto: 'Vio un perfil', historia_publicada: 'Publicó una historia', compra_iniciada: 'Empezó una compra',
  verificacion_pedida: 'Pidió verificación', checklist_tocado: 'Tocó la guía de perfil', video_reproducido: 'Reprodujo un video',
};
const nombre = (s: string) => NOMBRES[s] ?? s.replace(/_/g, ' ');
const PLAT: Record<string, string> = { android: 'App Android', ios: 'App iOS', web: 'Web', desconocida: 'Sin dato' };
const pctTxt = (a: number, b: number) => (b ? `${Math.round((a / b) * 100)}%` : '—');

export default function Analytics() {
  const [dias, setDias] = useState<'7' | '30' | '90'>('30');
  const { data: a, error, loading, reload } = useRpc<A>('admin_analytics', { p_days: Number(dias) });
  const e = a?.embudo;
  const pasos: [string, number][] = e ? [
    ['Se registraron', e.registrados], ['Eligieron su rol', e.con_rol], ['Completaron el perfil', e.perfil], ['Dieron el primer paso', e.primer_paso],
  ] : [];
  const max = Math.max(1, ...pasos.map((p) => p[1]));

  return (
    <>
      <PageHead title="Analytics" desc="Cómo usa la gente Mploya: quién vuelve, dónde se traba el registro y qué pantallas usa.">
        <Seg value={dias} onChange={setDias} options={[['7', '7 días'], ['30', '30 días'], ['90', '90 días']]} />
      </PageHead>
      {error && <ErrorBox error={error} onRetry={reload} />}
      {loading && !a && <div className="card"><Loading /></div>}
      {a && (
        <>
          {a.eventos < 50 && (
            <div className="alert info" style={{ marginBottom: 14 }}><Info />
              <span>La app empezó a registrar el uso {a.primer_evento ? `el ${fecha(a.primer_evento)}` : 'en esta versión'}. Los números de pantallas, acciones y retención se van a ir llenando a medida que la gente use la versión nueva.</span>
            </div>
          )}
          <div className="grid g4">
            <Kpi hero label="Personas activas" value={num(a.usuarios_con_eventos)} sub={`en los últimos ${dias} días`} />
            <Kpi label="Volvieron al día siguiente" value={pctTxt(a.retencion.d1, a.retencion.d1_base)} sub={`${num(a.retencion.d1)} de ${num(a.retencion.d1_base)} registrados`} />
            <Kpi label="Volvieron a la semana" value={pctTxt(a.retencion.d7, a.retencion.d7_base)} sub={`${num(a.retencion.d7)} de ${num(a.retencion.d7_base)}`} />
            <Kpi label="Volvieron al mes" value={pctTxt(a.retencion.d30, a.retencion.d30_base)} sub={`${num(a.retencion.d30)} de ${num(a.retencion.d30_base)}`} />
          </div>

          <div className="grid g-2-1 section">
            <Card title="Personas activas por día">
              <div style={{ height: 240 }}>
                <ResponsiveContainer>
                  <AreaChart data={a.diario} margin={{ top: 8, right: 4, left: -18, bottom: 0 }}>
                    <defs><linearGradient id="gaa" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stopColor="#1F5ED9" stopOpacity={0.28} /><stop offset="1" stopColor="#1F5ED9" stopOpacity={0} /></linearGradient></defs>
                    <CartesianGrid stroke="var(--line)" vertical={false} />
                    <XAxis dataKey="dia" tickFormatter={(s) => new Date(s + 'T12:00').toLocaleDateString('es-PY', { day: 'numeric', month: 'short' })} tick={{ fill: 'var(--soft)', fontSize: 11 }} axisLine={false} tickLine={false} minTickGap={24} />
                    <YAxis allowDecimals={false} tick={{ fill: 'var(--soft)', fontSize: 11 }} axisLine={false} tickLine={false} />
                    <Tooltip contentStyle={{ background: 'var(--surface)', border: '1px solid var(--line)', borderRadius: 10, fontSize: 12 }}
                      labelFormatter={(s) => new Date(s + 'T12:00').toLocaleDateString('es-PY', { weekday: 'short', day: 'numeric', month: 'long' })}
                      formatter={(v: number) => [v, 'Personas']} />
                    <Area type="monotone" dataKey="activos" stroke="#1F5ED9" strokeWidth={2} fill="url(#gaa)" />
                  </AreaChart>
                </ResponsiveContainer>
              </div>
            </Card>
            <Card title="Desde dónde entran">
              <Bars data={Object.entries(a.plataformas).map(([k, v]) => ({ label: PLAT[k] ?? k, n: v }))} />
            </Card>
          </div>

          <div className="grid g2 section">
            <Card title={`Registro de quienes entraron en ${dias} días`}>
              <div className="funnel">
                {pasos.map(([l, n], i) => (
                  <div key={l} className="funnel-row">
                    <span>{l}</span>
                    <span className="funnel-bar"><i style={{ width: `${(n / max) * 100}%` }} /></span>
                    <span className="num" style={{ textAlign: 'right' }}><b style={{ color: 'var(--ink)' }}>{num(n)}</b>
                      {i > 0 && <div className="muted small">{pctTxt(n, pasos[i - 1][1])}</div>}</span>
                  </div>
                ))}
              </div>
              <div className="stat-list" style={{ marginTop: 16 }}>
                <div className="stat-row"><span>Candidatos que subieron su video</span><b>{num(e!.candidatos_con_video)} de {num(e!.candidatos)}</b></div>
                <div className="stat-row"><span>Empresas que publicaron una vacante</span><b>{num(e!.empresas_con_vacante)} de {num(e!.empresas)}</b></div>
              </div>
            </Card>
            <Card title="Pantallas más usadas">
              {a.pantallas.length ? <Bars data={a.pantallas.map((p) => ({ label: nombre(p.nombre), n: p.n }))} /> : <p className="muted">Todavía sin datos.</p>}
            </Card>
          </div>

          <div className="section">
            <Card title="Acciones clave" pad={false}>
              {!a.acciones.length ? <div className="card-b"><p className="muted">Todavía sin datos.</p></div> : (
                <div className="table-wrap"><table>
                  <thead><tr><th>Acción</th><th className="r">Veces</th><th className="r">Personas</th></tr></thead>
                  <tbody>{a.acciones.map((x) => <tr key={x.nombre}><td><b style={{ color: 'var(--ink)' }}>{nombre(x.nombre)}</b></td><td className="r">{num(x.n)}</td><td className="r">{num(x.personas)}</td></tr>)}</tbody>
                </table></div>
              )}
            </Card>
          </div>
          <p className="muted small" style={{ marginTop: 10 }}>“Volvió” = la persona usó la app después de ese plazo desde su registro. Solo cuenta desde que la app registra eventos; no se guarda contenido personal, solo qué pantalla o acción.</p>
        </>
      )}
    </>
  );
}
