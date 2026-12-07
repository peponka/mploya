'use client';
import { useState } from 'react';
import { ExternalLink, Lock } from 'lucide-react';
import { useRpc, PageHead, ErrorBox, Loading, Empty, Pager, TipoBadge } from '@/components/ui';
import { UserDrawer } from '@/components/UsersList';
import { fecha } from '@/lib/format';

type V = { user_id: string; tipo: string; autor: string; video_url: string | null; almacenamiento: string; puntaje_ia: number | null; analizado: string | null; denuncias: number; vistas_perfil: number };

export default function Videos() {
  const [offset, setOffset] = useState(0);
  const [sel, setSel] = useState<string | null>(null);
  const { data, error, loading, reload } = useRpc<{ total: number; rows: V[] }>('admin_videos', { p_limit: 50, p_offset: offset });
  return (
    <>
      <PageHead title="Videos de perfil" desc="Los video-pitch publicados. Para retirar uno, se hace desde Moderación (queda la denuncia como respaldo y se puede restaurar)." />
      {error && <ErrorBox error={error} onRetry={reload} />}
      <div className="card">
        {loading && !data ? <Loading /> : !data?.rows.length ? <Empty title="Todavía no hay videos" /> : (
          <>
            <div className="table-wrap"><table>
              <thead><tr><th>Autor</th><th>Tipo</th><th>Dónde está guardado</th><th className="r">Puntaje IA</th><th>Analizado</th><th className="r">Vistas del perfil</th><th className="r">Denuncias</th><th /></tr></thead>
              <tbody>{data.rows.map((v) => (
                <tr key={v.user_id} className="click" onClick={() => setSel(v.user_id)}>
                  <td><div className="person">{v.tipo === 'confidencial' && <Lock size={14} />}<span className="nm">{v.autor}</span></div></td>
                  <td><TipoBadge tipo={v.tipo} /></td>
                  <td><span className={`badge ${v.almacenamiento === 'Supabase' ? 'ok' : 'warn'}`}>{v.almacenamiento}</span></td>
                  <td className="r">{v.puntaje_ia ?? '—'}</td>
                  <td className="muted">{fecha(v.analizado)}</td>
                  <td className="r">{v.vistas_perfil}</td>
                  <td className="r" style={{ color: v.denuncias ? 'var(--bad)' : undefined }}>{v.denuncias}</td>
                  <td onClick={(e) => e.stopPropagation()}>{v.video_url && <a className="btn sm ghost" href={v.video_url} target="_blank" rel="noreferrer" aria-label="Abrir video"><ExternalLink /></a>}</td>
                </tr>
              ))}</tbody>
            </table></div>
            <Pager total={data.total} limit={50} offset={offset} onChange={setOffset} />
          </>
        )}
      </div>
      <p className="muted small" style={{ marginTop: 10 }}>Reproducciones, tiempo de visualización y errores de carga no se registran todavía: están en Próximos módulos.</p>
      {sel && <UserDrawer id={sel} onClose={() => setSel(null)} />}
    </>
  );
}
