'use client';
import { useState } from 'react';
import { ExternalLink, Lock } from 'lucide-react';
import { useRpc, PageHead, ErrorBox, Loading, Empty, Pager, Seg, TipoBadge, ReasonDialog, Card } from '@/components/ui';
import { useAdmin } from '@/components/AdminProvider';
import { rpc } from '@/lib/supabase';
import { fecha, hace } from '@/lib/format';

type S = { id: string; autor_id: string; tipo: string; autor: string; video_url: string | null; caption: string | null; creada: string; vence: string | null; vigente: boolean; vistas: number; reacciones: number };

export default function Historias() {
  const { can, toast } = useAdmin();
  const [estado, setEstado] = useState<'activas' | 'vencidas' | 'todas'>('activas');
  const [offset, setOffset] = useState(0);
  const [retirar, setRetirar] = useState<S | null>(null);
  const { data, error, loading, reload } = useRpc<{ total: number; rows: S[] }>('admin_stories', { p_estado: estado === 'todas' ? null : estado, p_limit: 50, p_offset: offset });

  return (
    <>
      <PageHead title="Historias" desc="Duran 24 horas. Candidatos ven historias de empresas; empresas y headhunters ven las de candidatos. Las de confidenciales no se muestran a nadie.">
        <Seg value={estado} onChange={(v) => { setEstado(v); setOffset(0); }} options={[['activas', 'Activas'], ['vencidas', 'Vencidas o retiradas'], ['todas', 'Todas']]} />
      </PageHead>
      <div style={{ marginBottom: 14 }}>
        <Card title="Reglas que aplica la base">
          <ul className="muted small" style={{ margin: 0, paddingLeft: 18, display: 'grid', gap: 4 }}>
            <li>Quién ve qué lo decide <code>puede_ver_historia()</code> en el servidor, no la app.</li>
            <li>Las vistas solo las ve el dueño de la historia.</li>
            <li>Reacciones y respuestas llegan como mensaje privado al autor.</li>
          </ul>
        </Card>
      </div>
      {error && <ErrorBox error={error} onRetry={reload} />}
      <div className="card">
        {loading && !data ? <Loading /> : !data?.rows.length ? <Empty title={estado === 'activas' ? 'No hay historias activas ahora' : 'Sin historias'} /> : (
          <>
            <div className="table-wrap"><table>
              <thead><tr><th>Autor</th><th>Tipo</th><th>Texto</th><th>Publicada</th><th>Vence</th><th className="r">Vistas</th><th className="r">Reacciones</th><th>Estado</th><th /></tr></thead>
              <tbody>{data.rows.map((s) => (
                <tr key={s.id}>
                  <td><div className="person">{s.tipo === 'confidencial' && <Lock size={14} />}<span className="nm">{s.autor}</span></div></td>
                  <td><TipoBadge tipo={s.tipo} /></td>
                  <td className="muted" style={{ maxWidth: 260 }}>{s.caption || '—'}</td>
                  <td className="muted">{hace(s.creada)}</td>
                  <td className="muted">{fecha(s.vence, true)}</td>
                  <td className="r">{s.vistas}</td><td className="r">{s.reacciones}</td>
                  <td>{s.vigente ? <span className="badge ok"><span className="dot" />Activa</span> : <span className="badge">Vencida</span>}</td>
                  <td style={{ whiteSpace: 'nowrap' }}>
                    {s.video_url && <a className="btn sm ghost" href={s.video_url} target="_blank" rel="noreferrer" aria-label="Ver video"><ExternalLink /></a>}
                    {s.vigente && can('contenido_retirar') && <button className="btn sm danger" onClick={() => setRetirar(s)}>Retirar</button>}
                  </td>
                </tr>
              ))}</tbody>
            </table></div>
            <Pager total={data.total} limit={50} offset={offset} onChange={setOffset} />
          </>
        )}
      </div>
      {retirar && <ReasonDialog title="Retirar historia" danger confirm="Retirar" desc="Deja de mostrarse en el momento."
        onClose={() => setRetirar(null)} onConfirm={async (r) => { await rpc('admin_hide_story', { p_story_id: retirar.id, p_reason: r }); toast('Historia retirada'); reload(); }} />}
    </>
  );
}
