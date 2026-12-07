'use client';
import { useState } from 'react';
import { Lock } from 'lucide-react';
import { useRpc, PageHead, ErrorBox, Loading, Empty, Pager, Seg, TipoBadge, ReasonDialog } from '@/components/ui';
import { useAdmin } from '@/components/AdminProvider';
import { UserDrawer } from '@/components/UsersList';
import { rpc } from '@/lib/supabase';
import { fecha } from '@/lib/format';

type R = { id: string; caso: string; fecha: string; motivo: string; detalle: string | null; tipo_contenido: string | null; estado: string; accion: string | null;
  denunciado_id: string; tipo_denunciado: string; denunciado: string; denunciante: string | null; suspendido: boolean; video_oculto: boolean; previas: number };

const ACC: Record<string, string> = { dismiss: 'Descartada', hide_video: 'Video retirado', suspend: 'Cuenta suspendida', restored: 'Video restaurado' };
type Act = { r: R; a: 'dismiss' | 'hide_video' | 'suspend' | 'restore_video' };

export default function Moderacion() {
  const { toast } = useAdmin();
  const [estado, setEstado] = useState<'pending' | 'resolved' | 'dismissed' | 'todas'>('pending');
  const [offset, setOffset] = useState(0);
  const [act, setAct] = useState<Act | null>(null);
  const [sel, setSel] = useState<string | null>(null);
  const { data, error, loading, reload } = useRpc<{ total: number; rows: R[] }>('admin_reports', { p_estado: estado === 'todas' ? null : estado, p_limit: 50, p_offset: offset });

  const titulos = { dismiss: 'Descartar denuncia', hide_video: 'Retirar el video', suspend: 'Retirar video y suspender cuenta', restore_video: 'Restaurar el video' };
  const descs = {
    dismiss: 'La denuncia no corresponde. No se toca la cuenta.',
    hide_video: 'Se quita el video del perfil. Queda guardado en la denuncia por si hay que restaurarlo. Las otras denuncias pendientes contra esta persona se cierran igual.',
    suspend: 'Se quita el video y la cuenta queda suspendida hasta que la reactives.',
    restore_video: 'Vuelve a poner el video, si la persona no subió uno nuevo.',
  };

  return (
    <>
      <PageHead title="Moderación y denuncias" desc="Denuncias de usuarios sobre perfiles, videos y mensajes. Cada decisión pide motivo y queda auditada.">
        <Seg value={estado} onChange={(v) => { setEstado(v); setOffset(0); }} options={[['pending', 'Pendientes'], ['resolved', 'Resueltas'], ['dismissed', 'Descartadas'], ['todas', 'Todas']]} />
      </PageHead>
      {error && <ErrorBox error={error} onRetry={reload} />}
      <div className="card">
        {loading && !data ? <Loading /> : !data?.rows.length ? <Empty title={estado === 'pending' ? 'No hay denuncias pendientes' : 'Sin denuncias'}>{estado === 'pending' ? 'Todo al día.' : undefined}</Empty> : (
          <>
            <div className="table-wrap"><table>
              <thead><tr><th>Caso</th><th>Denunciado</th><th>Motivo</th><th>Denunció</th><th>Fecha</th><th>Estado</th><th /></tr></thead>
              <tbody>{data.rows.map((r) => (
                <tr key={r.id}>
                  <td className="muted small" style={{ fontFamily: 'ui-monospace, monospace' }}>{r.caso}</td>
                  <td><button className="btn ghost sm" style={{ padding: 0 }} onClick={() => setSel(r.denunciado_id)}>{r.tipo_denunciado === 'confidencial' && <Lock size={13} />}{r.denunciado ?? '—'}</button>
                    <div style={{ display: 'flex', gap: 4, marginTop: 2 }}><TipoBadge tipo={r.tipo_denunciado} />{r.previas > 1 && <span className="badge bad">{r.previas} denuncias</span>}{r.suspendido && <span className="badge bad">Suspendido</span>}</div></td>
                  <td style={{ maxWidth: 280 }}><b style={{ color: 'var(--ink)' }}>{r.motivo}</b>{r.detalle && <div className="muted small">{r.detalle}</div>}{r.tipo_contenido && <div className="muted small">Sobre: {r.tipo_contenido}</div>}</td>
                  <td className="muted">{r.denunciante ?? '—'}</td>
                  <td className="muted">{fecha(r.fecha, true)}</td>
                  <td>{r.estado === 'pending' ? <span className="badge warn"><span className="dot" />Pendiente</span> : <span className="badge">{ACC[r.accion ?? ''] ?? r.estado}</span>}</td>
                  <td style={{ whiteSpace: 'nowrap' }}>
                    {r.estado === 'pending' ? (
                      <div style={{ display: 'flex', gap: 6 }}>
                        <button className="btn sm" onClick={() => setAct({ r, a: 'dismiss' })}>Descartar</button>
                        <button className="btn sm danger" onClick={() => setAct({ r, a: 'hide_video' })}>Retirar video</button>
                        <button className="btn sm danger" onClick={() => setAct({ r, a: 'suspend' })}>Suspender</button>
                      </div>
                    ) : r.video_oculto && r.accion !== 'restored' ? <button className="btn sm" onClick={() => setAct({ r, a: 'restore_video' })}>Restaurar video</button> : null}
                  </td>
                </tr>
              ))}</tbody>
            </table></div>
            <Pager total={data.total} limit={50} offset={offset} onChange={setOffset} />
          </>
        )}
      </div>
      {act && <ReasonDialog title={titulos[act.a]} desc={descs[act.a]} danger={act.a === 'hide_video' || act.a === 'suspend'} confirm={titulos[act.a]}
        onClose={() => setAct(null)} onConfirm={async (note) => { await rpc('admin_report_action', { p_report_id: act.r.id, p_action: act.a, p_note: note }); toast('Listo'); reload(); }} />}
      {sel && <UserDrawer id={sel} onClose={() => setSel(null)} onChanged={reload} />}
    </>
  );
}
