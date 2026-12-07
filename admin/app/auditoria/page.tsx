'use client';
import { useState } from 'react';
import { useRpc, PageHead, ErrorBox, Loading, Empty, Pager, ExportBtn, Drawer } from '@/components/ui';
import { rolNombre } from '@/components/Shell';
import { fecha } from '@/lib/format';

type A = { id: number; fecha: string; admin: string | null; rol: string | null; accion: string; modulo: string; objetivo: string | null; objetivo_id: string | null;
  antes: unknown; despues: unknown; motivo: string | null; resultado: string };

const MODULOS = ['usuarios', 'confidenciales', 'vacantes', 'historias', 'moderacion', 'creditos', 'precios', 'administradores'];

export default function Auditoria() {
  const [modulo, setModulo] = useState('');
  const [offset, setOffset] = useState(0);
  const [sel, setSel] = useState<A | null>(null);
  const { data, error, loading, reload } = useRpc<{ total: number; rows: A[] }>('admin_audit', { p_modulo: modulo || null, p_limit: 100, p_offset: offset });

  return (
    <>
      <PageHead title="Auditoría" desc="Cada acción de un administrador, con quién, cuándo y por qué. Nadie puede editar ni borrar este registro, tampoco desde el panel.">
        <ExportBtn modulo="auditoria" filas={(data?.rows ?? []) as unknown as Record<string, unknown>[]} />
      </PageHead>
      <div className="toolbar">
        <select className="select" value={modulo} onChange={(e) => { setModulo(e.target.value); setOffset(0); }} aria-label="Módulo">
          <option value="">Todos los módulos</option>{MODULOS.map((m) => <option key={m} value={m}>{m}</option>)}<option value="exportar">exportaciones</option>
        </select>
      </div>
      {error && <ErrorBox error={error} onRetry={reload} />}
      <div className="card">
        {loading && !data ? <Loading /> : !data?.rows.length ? <Empty title="Todavía no hay acciones registradas" /> : (
          <>
            <div className="table-wrap"><table>
              <thead><tr><th>Fecha</th><th>Administrador</th><th>Acción</th><th>Módulo</th><th>Motivo</th></tr></thead>
              <tbody>{data.rows.map((a) => (
                <tr key={a.id} className="click" onClick={() => setSel(a)}>
                  <td className="muted" style={{ whiteSpace: 'nowrap' }}>{fecha(a.fecha, true)}</td>
                  <td><b style={{ color: 'var(--ink)' }}>{a.admin ?? '—'}</b>{a.rol && <div className="muted small">{rolNombre(a.rol)}</div>}</td>
                  <td><span className={`badge ${/suspender|retirar|revelar|ajustar|editar|cambiar/.test(a.accion) ? 'warn' : ''}`}>{a.accion.replace(/_/g, ' ')}</span></td>
                  <td className="muted">{a.modulo}</td>
                  <td className="muted" style={{ maxWidth: 380 }}>{a.motivo ?? '—'}</td>
                </tr>
              ))}</tbody>
            </table></div>
            <Pager total={data.total} limit={100} offset={offset} onChange={setOffset} />
          </>
        )}
      </div>
      {sel && (
        <Drawer title={`Acción #${sel.id}`} onClose={() => setSel(null)}>
          <dl className="kv">
            <dt>Fecha</dt><dd>{fecha(sel.fecha, true)}</dd><dt>Administrador</dt><dd>{sel.admin} ({sel.rol ? rolNombre(sel.rol) : '—'})</dd>
            <dt>Acción</dt><dd>{sel.accion}</dd><dt>Módulo</dt><dd>{sel.modulo}</dd>
            <dt>Registro</dt><dd>{sel.objetivo ?? '—'} {sel.objetivo_id && <code className="small">{sel.objetivo_id}</code>}</dd>
            <dt>Motivo</dt><dd>{sel.motivo ?? '—'}</dd><dt>Resultado</dt><dd>{sel.resultado}</dd>
          </dl>
          {sel.antes != null && <div><h3>Antes</h3><pre className="small" style={{ background: 'var(--surface-2)', padding: 12, borderRadius: 10, overflow: 'auto' }}>{JSON.stringify(sel.antes, null, 2)}</pre></div>}
          {sel.despues != null && <div><h3>Después</h3><pre className="small" style={{ background: 'var(--surface-2)', padding: 12, borderRadius: 10, overflow: 'auto' }}>{JSON.stringify(sel.despues, null, 2)}</pre></div>}
        </Drawer>
      )}
    </>
  );
}
