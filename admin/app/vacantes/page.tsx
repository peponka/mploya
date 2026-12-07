'use client';
import { useEffect, useState } from 'react';
import { useRpc, PageHead, ErrorBox, Loading, Empty, Pager, ExportBtn, ReasonDialog } from '@/components/ui';
import { useAdmin } from '@/components/AdminProvider';
import { UserDrawer } from '@/components/UsersList';
import { rpc } from '@/lib/supabase';
import { fecha, num } from '@/lib/format';

type Job = { id: string; titulo: string; empresa: string | null; empresa_id: string; tipo_autor: string; ubicacion: string | null; modalidad: string | null;
  salario_min: number | null; salario_max: number | null; moneda: string | null; activa: boolean; creada: string; vistas: number; postulaciones: number; entrevistas: number; contratados: number };

export default function Vacantes() {
  const { can, toast } = useAdmin();
  const [q, setQ] = useState(''); const [buscar, setBuscar] = useState('');
  const [estado, setEstado] = useState(''); const [offset, setOffset] = useState(0);
  const [accion, setAccion] = useState<Job | null>(null); const [empresa, setEmpresa] = useState<string | null>(null);
  useEffect(() => { const t = setTimeout(() => { setBuscar(q); setOffset(0); }, 350); return () => clearTimeout(t); }, [q]);
  const { data, error, loading, reload } = useRpc<{ total: number; rows: Job[] }>('admin_jobs', { p_search: buscar || null, p_estado: estado || null, p_limit: 50, p_offset: offset });

  const sal = (j: Job) => j.salario_min || j.salario_max ? `${j.moneda ?? ''} ${[j.salario_min, j.salario_max].filter(Boolean).map((n) => num(n)).join('–')}`.trim() : '—';

  return (
    <>
      <PageHead title="Vacantes" desc="Todas las búsquedas publicadas por empresas y headhunters, con su rendimiento real.">
        <ExportBtn modulo="vacantes" filas={(data?.rows ?? []) as unknown as Record<string, unknown>[]} />
      </PageHead>
      <div className="toolbar">
        <input className="input" placeholder="Buscar por puesto o empresa" value={q} onChange={(e) => setQ(e.target.value)} aria-label="Buscar vacantes" />
        <select className="select" value={estado} onChange={(e) => { setEstado(e.target.value); setOffset(0); }} aria-label="Estado">
          <option value="">Todas</option><option value="activa">Activas</option><option value="cerrada">Cerradas o retiradas</option>
        </select>
      </div>
      {error && <ErrorBox error={error} onRetry={reload} />}
      <div className="card">
        {loading && !data ? <Loading /> : !data?.rows.length ? <Empty title="No hay vacantes con esos filtros" /> : (
          <>
            <div className="table-wrap"><table>
              <thead><tr><th>Puesto</th><th>Publicada por</th><th>Ubicación</th><th>Salario</th><th>Publicada</th><th className="r">Vistas</th><th className="r">Postul.</th><th className="r">Entrev.</th><th className="r">Contrat.</th><th>Estado</th>{can('vacantes_retirar') && <th />}</tr></thead>
              <tbody>{data.rows.map((j) => (
                <tr key={j.id}>
                  <td><b style={{ color: 'var(--ink)' }}>{j.titulo}</b>{j.modalidad && <div className="muted small">{j.modalidad}</div>}</td>
                  <td><button className="btn ghost sm" style={{ padding: 0 }} onClick={() => setEmpresa(j.empresa_id)}>{j.empresa ?? '—'}</button>{j.tipo_autor === 'headhunter' && <span className="badge ok" style={{ marginLeft: 6 }}>Headhunter</span>}</td>
                  <td className="muted">{j.ubicacion || '—'}</td>
                  <td className="muted">{sal(j)}</td>
                  <td className="muted">{fecha(j.creada)}</td>
                  <td className="r">{j.vistas}</td><td className="r">{j.postulaciones}</td><td className="r">{j.entrevistas}</td><td className="r">{j.contratados}</td>
                  <td>{j.activa ? <span className="badge ok"><span className="dot" />Activa</span> : <span className="badge">Cerrada</span>}</td>
                  {can('vacantes_retirar') && <td><button className={`btn sm ${j.activa ? 'danger' : ''}`} onClick={() => setAccion(j)}>{j.activa ? 'Retirar' : 'Reactivar'}</button></td>}
                </tr>
              ))}</tbody>
            </table></div>
            <Pager total={data.total} limit={50} offset={offset} onChange={setOffset} />
          </>
        )}
      </div>
      {accion && <ReasonDialog title={accion.activa ? `Retirar “${accion.titulo}”` : `Reactivar “${accion.titulo}”`} danger={accion.activa}
        confirm={accion.activa ? 'Retirar vacante' : 'Reactivar'}
        desc={accion.activa ? 'Deja de mostrarse a los candidatos. Las postulaciones existentes se conservan.' : undefined}
        onClose={() => setAccion(null)}
        onConfirm={async (r) => { await rpc('admin_set_job_active', { p_job_id: accion.id, p_activa: !accion.activa, p_reason: r }); toast(accion.activa ? 'Vacante retirada' : 'Vacante reactivada'); reload(); }} />}
      {empresa && <UserDrawer id={empresa} onClose={() => setEmpresa(null)} />}
    </>
  );
}
