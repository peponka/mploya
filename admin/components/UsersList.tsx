'use client';
import { Suspense, useEffect, useState } from 'react';
import { useSearchParams } from 'next/navigation';
import { ShieldOff, ShieldCheck, Eye, Coins, ExternalLink, Lock } from 'lucide-react';
import { useRpc, PageHead, Card, ErrorBox, Loading, Empty, Pager, TipoBadge, Avatar, ExportBtn, ReasonDialog, Drawer, Kpi } from './ui';
import { useAdmin } from './AdminProvider';
import { rpc } from '@/lib/supabase';
import { fecha, hace, num, usd, ESTADOS_PAGO } from '@/lib/format';

type Row = {
  id: string; tipo: string; name: string; email: string | null; avatar_url: string | null; city: string | null; pais: string | null;
  created_at: string; ultimo_uso: string | null; proveedor: string; verificado: boolean; tiene_video: boolean; suspendido: boolean;
  eliminado: boolean; plan: string | null; boost_hasta: string | null; creditos: number | null; denuncias: number;
};

const COPY: Record<string, { title: string; desc: string }> = {
  todos: { title: 'Usuarios', desc: 'Todas las cuentas de Mploya, de la app Android y la web.' },
  empresa: { title: 'Empresas', desc: 'Cuentas de empresa: vacantes, créditos y actividad.' },
  candidato: { title: 'Candidatos', desc: 'Candidatos con perfil público.' },
  confidencial: { title: 'Candidatos confidenciales', desc: 'Identidad oculta por defecto. Para verla hace falta permiso y un motivo, y queda registrado.' },
  headhunter: { title: 'Headhunters', desc: 'Reclutadores independientes: plan, créditos y pipeline.' },
};

export default function UsersList({ tipo }: { tipo?: string }) {
  return <Suspense fallback={<div className="card"><Loading /></div>}><Inner tipo={tipo} /></Suspense>;
}

function Inner({ tipo }: { tipo?: string }) {
  const sp = useSearchParams();
  const [q, setQ] = useState(sp.get('q') ?? '');
  const [buscar, setBuscar] = useState(sp.get('q') ?? '');
  const [estado, setEstado] = useState(sp.get('estado') ?? '');
  const [ftipo, setFtipo] = useState(tipo ?? '');
  const [orden, setOrden] = useState('recientes');
  const [offset, setOffset] = useState(0);
  const [sel, setSel] = useState<string | null>(null);
  const limit = 50;

  useEffect(() => { const v = sp.get('q') ?? ''; setQ(v); setBuscar(v); setOffset(0); }, [sp]);
  useEffect(() => { const t = setTimeout(() => { setBuscar(q); setOffset(0); }, 350); return () => clearTimeout(t); }, [q]);

  const { data, error, loading, reload } = useRpc<{ total: number; rows: Row[] }>('admin_users', {
    p_search: buscar || null, p_tipo: ftipo || null, p_estado: estado || null, p_pais: null, p_orden: orden, p_limit: limit, p_offset: offset,
  });
  const c = COPY[tipo ?? 'todos'];

  return (
    <>
      <PageHead title={c.title} desc={c.desc}>
        <ExportBtn modulo={tipo ? `usuarios_${tipo}` : 'usuarios'} filas={(data?.rows ?? []) as unknown as Record<string, unknown>[]} />
      </PageHead>
      <div className="toolbar">
        <input className="input" placeholder={tipo === 'confidencial' ? 'Buscar por ID o ciudad' : 'Buscar por nombre, email, ciudad o ID'} value={q} onChange={(e) => setQ(e.target.value)} aria-label="Buscar" />
        {!tipo && (
          <select className="select" value={ftipo} onChange={(e) => { setFtipo(e.target.value); setOffset(0); }} aria-label="Tipo de cuenta">
            <option value="">Todos los tipos</option><option value="candidato">Candidatos</option><option value="confidencial">Confidenciales</option>
            <option value="empresa">Empresas</option><option value="headhunter">Headhunters</option><option value="sin_rol">Sin rol</option>
          </select>
        )}
        <select className="select" value={estado} onChange={(e) => { setEstado(e.target.value); setOffset(0); }} aria-label="Estado">
          <option value="">Cualquier estado</option><option value="activo">Activos</option><option value="suspendido">Suspendidos</option>
          <option value="eliminado">Eliminados</option><option value="boost">Con Destacate activo</option><option value="sin_video">Sin video</option>
        </select>
        <select className="select" value={orden} onChange={(e) => setOrden(e.target.value)} aria-label="Orden">
          <option value="recientes">Más recientes</option><option value="ultimo_uso">Último uso</option><option value="denuncias">Más denunciados</option>
        </select>
      </div>
      {error && <ErrorBox error={error} onRetry={reload} />}
      <div className="card">
        {loading && !data ? <Loading /> : !data?.rows.length ? <Empty title="No hay usuarios con esos filtros" /> : (
          <>
            <div className="table-wrap">
              <table>
                <thead><tr><th>Usuario</th><th>Tipo</th><th>Ubicación</th><th>Registro</th><th>Último uso</th><th>Estado</th>{(tipo === 'empresa' || tipo === 'headhunter') && <th className="r">Créditos</th>}<th className="r">Denuncias</th></tr></thead>
                <tbody>
                  {data.rows.map((u) => (
                    <tr key={u.id} className="click" onClick={() => setSel(u.id)} tabIndex={0} onKeyDown={(e) => e.key === 'Enter' && setSel(u.id)}>
                      <td><div className="person">{u.tipo === 'confidencial' ? <span className="av"><Lock size={13} /></span> : <Avatar src={u.avatar_url} name={u.name} />}
                        <div style={{ minWidth: 0 }}><div className="nm">{u.name || 'Sin nombre'}</div>{u.email && <div className="muted small">{u.email}</div>}</div></div></td>
                      <td><TipoBadge tipo={u.tipo} /></td>
                      <td className="muted">{[u.city, u.pais].filter(Boolean).join(', ') || '—'}</td>
                      <td className="muted">{fecha(u.created_at)}</td>
                      <td className="muted">{hace(u.ultimo_uso)}</td>
                      <td>
                        {u.eliminado ? <span className="badge">Eliminado</span> : u.suspendido ? <span className="badge bad"><span className="dot" />Suspendido</span> : <span className="badge ok"><span className="dot" />Activo</span>}
                        {u.boost_hasta && <span className="badge blue" style={{ marginLeft: 6 }}>Destacado</span>}
                        {u.plan && <span className="badge blue" style={{ marginLeft: 6 }}>{u.plan.replace('plan_', 'Plan ')}</span>}
                      </td>
                      {(tipo === 'empresa' || tipo === 'headhunter') && <td className="r">{num(u.creditos ?? 0)}</td>}
                      <td className="r" style={{ color: u.denuncias ? 'var(--bad)' : undefined }}>{u.denuncias}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
            <Pager total={data.total} limit={limit} offset={offset} onChange={setOffset} />
          </>
        )}
      </div>
      {sel && <UserDrawer id={sel} onClose={() => setSel(null)} onChanged={reload} />}
    </>
  );
}

type Detail = Record<string, any>;

export function UserDrawer({ id, onClose, onChanged }: { id: string; onClose: () => void; onChanged?: () => void }) {
  const { can, toast } = useAdmin();
  const { data: u, error, loading, reload } = useRpc<Detail>('admin_user_detail', { p_user_id: id });
  const [dlg, setDlg] = useState<null | 'suspender' | 'reactivar' | 'revelar' | 'creditos'>(null);
  const [revelado, setRevelado] = useState<Record<string, string> | null>(null);
  const [delta, setDelta] = useState(10);
  const hecho = (m: string) => { toast(m); reload(); onChanged?.(); };

  return (
    <Drawer title={u ? u.name : 'Usuario'} onClose={onClose}>
      {error && <ErrorBox error={error} onRetry={reload} />}
      {loading && !u && <Loading rows={10} />}
      {u && (
        <>
          <div style={{ display: 'flex', gap: 14, alignItems: 'center' }}>
            {u.tipo === 'confidencial' ? <span className="av" style={{ width: 52, height: 52 }}><Lock /></span> : <Avatar src={u.avatar_url} name={u.name} />}
            <div style={{ display: 'grid', gap: 4 }}>
              <div style={{ display: 'flex', gap: 6, flexWrap: 'wrap' }}>
                <TipoBadge tipo={u.tipo} />
                {u.suspension ? <span className="badge bad">Suspendido</span> : u.deleted_at ? <span className="badge">Eliminado</span> : <span className="badge ok">Activo</span>}
                {u.verificado && <span className="badge blue">Verificado</span>}
              </div>
              {u.headline && <span className="muted">{u.headline}</span>}
            </div>
          </div>

          {u.suspension && <div className="alert warn"><ShieldOff /><span>Suspendido {fecha(u.suspension.desde)}: {u.suspension.motivo}</span></div>}

          <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
            {can('usuarios_suspender') && (u.suspension
              ? <button className="btn" onClick={() => setDlg('reactivar')}><ShieldCheck /> Reactivar cuenta</button>
              : <button className="btn danger" onClick={() => setDlg('suspender')}><ShieldOff /> Suspender cuenta</button>)}
            {u.tipo === 'confidencial' && can('confidencial_revelar') && !revelado && <button className="btn" onClick={() => setDlg('revelar')}><Eye /> Ver identidad</button>}
            {(u.tipo === 'empresa' || u.tipo === 'headhunter') && can('creditos_ajustar') && <button className="btn" onClick={() => setDlg('creditos')}><Coins /> Ajustar créditos</button>}
            {u.video_url && <a className="btn" href={u.video_url} target="_blank" rel="noreferrer"><ExternalLink /> Ver video</a>}
          </div>

          {revelado && (
            <div className="card" style={{ padding: 14, boxShadow: '0 0 0 1px var(--warn)' }}>
              <p className="small" style={{ color: 'var(--warn)', fontWeight: 600, marginBottom: 8 }}>Identidad revelada. Este acceso quedó registrado en la auditoría.</p>
              <dl className="kv"><dt>Nombre</dt><dd>{revelado.name || '—'}</dd><dt>Email</dt><dd>{revelado.email || '—'}</dd><dt>Empresa actual</dt><dd>{revelado.company || '—'}</dd></dl>
            </div>
          )}

          <dl className="kv">
            <dt>ID</dt><dd className="small" style={{ fontFamily: 'ui-monospace, monospace' }}>{u.id}</dd>
            {u.email && <><dt>Email</dt><dd>{u.email}</dd></>}
            <dt>Ubicación</dt><dd>{[u.city, u.pais].filter(Boolean).join(', ') || '—'}</dd>
            {u.company && <><dt>Empresa</dt><dd>{u.company}</dd></>}
            <dt>Registro</dt><dd>{fecha(u.created_at, true)}</dd>
            <dt>Método de ingreso</dt><dd>{u.auth?.proveedor === 'google' ? 'Google' : u.auth?.proveedor === 'apple' ? 'Apple' : 'Email'}{u.auth?.email_confirmado ? '' : ' · email sin confirmar'}</dd>
            <dt>Último login</dt><dd>{fecha(u.auth?.ultimo_login, true)}</dd>
            <dt>Dispositivos</dt><dd>{u.sesiones.length ? u.sesiones.map((s: any, i: number) => <div key={i}>{s.plataforma} · {hace(s.ultimo_uso)}</div>) : 'Sin sesiones abiertas'}</dd>
            <dt>Notificaciones push</dt><dd>{u.fcm ? (u.push === false ? 'Desactivadas por el usuario' : 'Activas') : 'Sin dispositivo registrado'}</dd>
            <dt>Video de perfil</dt><dd>{u.tiene_video ? 'Sí' : 'No'}</dd>
            {u.plan && <><dt>Plan</dt><dd>{u.plan.plan} · hasta {fecha(u.plan.hasta)} ({u.plan.origen === 'trial' ? 'prueba' : 'pago'})</dd></>}
            {u.creditos != null && <><dt>Créditos</dt><dd>{num(u.creditos)}</dd></>}
            {u.boost?.hasta && <><dt>Destacate</dt><dd>{u.boost.tipo ?? '—'} · {fecha(u.boost.desde)} → {fecha(u.boost.hasta)}</dd></>}
          </dl>

          <div className="grid g3">
            {u.tipo === 'empresa' || u.tipo === 'headhunter' ? (
              <>
                <Kpi label="Vacantes" value={num(u.actividad.vacantes)} />
                <Kpi label="Postulaciones recibidas" value={num(u.actividad.postulaciones_recibidas)} />
                <Kpi label="Desbloqueos" value={num(u.actividad.desbloqueos_hechos)} />
              </>
            ) : (
              <>
                <Kpi label="Postulaciones" value={num(u.actividad.postulaciones)} />
                <Kpi label="Vistas de perfil" value={num(u.actividad.vistas_perfil)} />
                <Kpi label={u.tipo === 'confidencial' ? 'Desbloqueado por' : 'Entrevistas'} value={num(u.tipo === 'confidencial' ? u.actividad.desbloqueos_recibidos : u.actividad.entrevistas)} />
              </>
            )}
          </div>

          <div>
            <h3 style={{ marginBottom: 8 }}>Pagos</h3>
            {!u.pagos.length ? <p className="muted small">Sin pagos.</p> : (
              <table><tbody>{u.pagos.map((p: any) => (
                <tr key={p.id}><td>{p.producto}</td><td className="muted">{fecha(p.fecha)}</td><td><span className={`badge ${p.estado === 'paid' ? 'ok' : p.estado === 'rejected' ? 'bad' : ''}`}>{ESTADOS_PAGO[p.estado] ?? p.estado}</span></td><td className="r">{usd(Number(p.monto))}</td></tr>
              ))}</tbody></table>
            )}
          </div>

          <div>
            <h3 style={{ marginBottom: 8 }}>Denuncias recibidas ({u.denuncias_recibidas.length}) · hechas ({u.denuncias_hechas})</h3>
            {!u.denuncias_recibidas.length ? <p className="muted small">Ninguna.</p> : u.denuncias_recibidas.map((r: any) => (
              <div key={r.id} className="stat-row"><span>{r.motivo}</span><span className="muted small">{r.estado} · {fecha(r.fecha)}</span></div>
            ))}
          </div>

          {u.auditoria.length > 0 && (
            <div>
              <h3 style={{ marginBottom: 8 }}>Acciones de administradores</h3>
              {u.auditoria.map((a: any, i: number) => <div key={i} className="stat-row"><span>{a.accion.replace(/_/g, ' ')}{a.motivo ? ` — ${a.motivo}` : ''}</span><span className="muted small">{fecha(a.fecha, true)}</span></div>)}
            </div>
          )}
        </>
      )}

      {dlg === 'suspender' && <ReasonDialog title="Suspender cuenta" danger confirm="Suspender"
        desc="La persona no va a poder usar Mploya hasta que la reactives. Ve un aviso de cuenta suspendida al entrar."
        onClose={() => setDlg(null)} onConfirm={async (r) => { await rpc('admin_set_suspension', { p_user_id: id, p_suspender: true, p_reason: r }); hecho('Cuenta suspendida'); }} />}
      {dlg === 'reactivar' && <ReasonDialog title="Reactivar cuenta" confirm="Reactivar"
        onClose={() => setDlg(null)} onConfirm={async (r) => { await rpc('admin_set_suspension', { p_user_id: id, p_suspender: false, p_reason: r }); hecho('Cuenta reactivada'); }} />}
      {dlg === 'revelar' && <ReasonDialog title="Ver identidad del confidencial" confirm="Ver identidad"
        desc="Solo para soporte, seguridad o un requerimiento legal. Tu nombre, la fecha y el motivo quedan en la auditoría."
        onClose={() => setDlg(null)} onConfirm={async (r) => { setRevelado(await rpc('admin_reveal_confidential', { p_user_id: id, p_reason: r })); }} />}
      {dlg === 'creditos' && <ReasonDialog title="Ajustar créditos" confirm="Aplicar ajuste"
        desc={`Saldo actual: ${num(u?.creditos ?? 0)}. Usá un número negativo para descontar.`}
        extra={<input className="input" type="number" value={delta} onChange={(e) => setDelta(parseInt(e.target.value || '0', 10))} aria-label="Cantidad de créditos" />}
        onClose={() => setDlg(null)} onConfirm={async (r) => { const x = await rpc<{ saldo: number }>('admin_adjust_credits', { p_company_id: id, p_delta: delta, p_reason: r }); hecho(`Nuevo saldo: ${x.saldo}`); }} />}
    </Drawer>
  );
}
