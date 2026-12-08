'use client';
import { useState } from 'react';
import { FileText, Check, X, ShieldCheck } from 'lucide-react';
import { useRpc, PageHead, ErrorBox, Loading, Empty, Seg, ReasonDialog, TipoBadge, Card } from '@/components/ui';
import { useAdmin } from '@/components/AdminProvider';
import { UserDrawer } from '@/components/UsersList';
import { rpc, sb } from '@/lib/supabase';
import { fecha } from '@/lib/format';

type V = { id: string; empresa_id: string; empresa: string; tipo: string; email: string | null; ciudad: string | null; pais: string | null;
  nivel: string; estado: string; documentos: string[] | null; notas: string | null; nota_revision: string | null; revisado: string | null;
  fecha: string; vacantes: number; creada: string; verificada: boolean };

export default function Verificaciones() {
  const { toast } = useAdmin();
  const [estado, setEstado] = useState<'pending' | 'approved' | 'rejected' | 'todas'>('pending');
  const { data, error, loading, reload } = useRpc<V[]>('admin_verifications', { p_estado: estado === 'todas' ? null : estado });
  const [accion, setAccion] = useState<{ v: V; aprobar: boolean } | null>(null);
  const [sel, setSel] = useState<string | null>(null);

  const abrirDoc = async (path: string) => {
    if (/^https?:\/\//.test(path)) { window.open(path, '_blank', 'noopener'); return; }
    const { data: d, error: e } = await sb().storage.from('verificaciones').createSignedUrl(path, 300);
    if (e || !d) { toast('No se pudo abrir el documento'); return; }
    window.open(d.signedUrl, '_blank', 'noopener');
  };

  return (
    <>
      <PageHead title="Verificación de empresas" desc="Empresas y headhunters que mandaron su documentación. Al aprobar, sus vacantes y su perfil muestran la insignia de empresa verificada.">
        <Seg value={estado} onChange={setEstado} options={[['pending', 'Pendientes'], ['approved', 'Aprobadas'], ['rejected', 'Rechazadas'], ['todas', 'Todas']]} />
      </PageHead>
      {error && <ErrorBox error={error} onRetry={reload} />}
      {loading && !data ? <div className="card"><Loading /></div> : !data?.length ? (
        <div className="card"><Empty title={estado === 'pending' ? 'No hay solicitudes pendientes' : 'Sin solicitudes'}>{estado === 'pending' ? 'Cuando una empresa mande su documentación desde la app, aparece acá.' : undefined}</Empty></div>
      ) : (
        <div className="grid" style={{ gap: 12 }}>
          {data.map((v) => (
            <Card key={v.id}>
              <div style={{ display: 'flex', justifyContent: 'space-between', gap: 16, flexWrap: 'wrap', alignItems: 'flex-start' }}>
                <div style={{ display: 'grid', gap: 6, minWidth: 0 }}>
                  <div style={{ display: 'flex', gap: 8, alignItems: 'center', flexWrap: 'wrap' }}>
                    <button className="btn ghost" style={{ padding: 0, height: 'auto', fontSize: '1.02rem' }} onClick={() => setSel(v.empresa_id)}>{v.empresa}</button>
                    <TipoBadge tipo={v.tipo} />
                    {v.estado === 'pending' ? <span className="badge warn"><span className="dot" />En revisión</span>
                      : v.estado === 'approved' ? <span className="badge ok"><ShieldCheck size={12} /> Aprobada</span> : <span className="badge bad">Rechazada</span>}
                  </div>
                  <div className="muted small">{[v.email, [v.ciudad, v.pais].filter(Boolean).join(', ')].filter(Boolean).join(' · ')}</div>
                  <div className="muted small">Pedida {fecha(v.fecha, true)} · cuenta creada {fecha(v.creada)} · {v.vacantes} {v.vacantes === 1 ? 'vacante' : 'vacantes'}</div>
                  {v.notas && <p style={{ marginTop: 4 }}>“{v.notas}”</p>}
                  {v.nota_revision && <p className="muted small">Revisión: {v.nota_revision}{v.revisado ? ` (${fecha(v.revisado)})` : ''}</p>}
                  <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap', marginTop: 6 }}>
                    {(v.documentos ?? []).map((d, i) => (
                      <button key={d} className="btn sm" onClick={() => abrirDoc(d)}><FileText /> Documento {i + 1}</button>
                    ))}
                    {!(v.documentos ?? []).length && <span className="muted small">Sin documentos adjuntos.</span>}
                  </div>
                </div>
                {v.estado === 'pending' && (
                  <div style={{ display: 'flex', gap: 8 }}>
                    <button className="btn danger" onClick={() => setAccion({ v, aprobar: false })}><X /> Rechazar</button>
                    <button className="btn primary" onClick={() => setAccion({ v, aprobar: true })}><Check /> Aprobar</button>
                  </div>
                )}
              </div>
            </Card>
          ))}
        </div>
      )}
      <div className="section">
        <Card title="Qué revisar">
          <ul className="muted small" style={{ margin: 0, paddingLeft: 18, display: 'grid', gap: 6 }}>
            <li>Que el nombre del documento (RUC, constancia, contrato social) coincida con el nombre de la empresa en Mploya.</li>
            <li>Que el documento sea legible y vigente.</li>
            <li>Si algo no cierra, rechazá explicando qué falta: la empresa recibe el motivo en la app y puede volver a pedirla.</li>
          </ul>
        </Card>
      </div>
      {accion && (
        <ReasonDialog title={accion.aprobar ? `Aprobar a ${accion.v.empresa}` : `Rechazar a ${accion.v.empresa}`}
          confirm={accion.aprobar ? 'Aprobar' : 'Rechazar'} danger={!accion.aprobar}
          desc={accion.aprobar ? 'La empresa recibe un aviso y pasa a mostrar la insignia de verificada.' : 'La empresa recibe el motivo en la app. Escribilo claro, es lo que va a leer.'}
          onClose={() => setAccion(null)}
          onConfirm={async (r) => { await rpc('admin_review_verification', { p_id: accion.v.id, p_aprobar: accion.aprobar, p_nota: r }); toast(accion.aprobar ? 'Empresa verificada' : 'Solicitud rechazada'); reload(); }} />
      )}
      {sel && <UserDrawer id={sel} onClose={() => setSel(null)} />}
    </>
  );
}
