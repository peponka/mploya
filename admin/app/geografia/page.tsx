'use client';
import { useRpc, PageHead, Card, ErrorBox, Loading, Bars } from '@/components/ui';
import { num } from '@/lib/format';

type G = { paises: { pais: string; total: number; empresas: number; candidatos: number; confidenciales: number; headhunters: number }[];
  ciudades: { ciudad: string; pais: string | null; n: number }[]; vacantes_por_ciudad: { ciudad: string; n: number }[] };

export default function Geografia() {
  const { data: g, error, loading, reload } = useRpc<G>('admin_geo');
  return (
    <>
      <PageHead title="Geografía" desc="Dónde está la gente, agregado por país y ciudad. Nunca se muestran ubicaciones exactas." />
      {error && <ErrorBox error={error} onRetry={reload} />}
      {loading && !g && <div className="card"><Loading /></div>}
      {g && (
        <>
          <Card title="Por país" pad={false}>
            <div className="table-wrap"><table>
              <thead><tr><th>País</th><th className="r">Total</th><th className="r">Candidatos</th><th className="r">Confidenciales</th><th className="r">Empresas</th><th className="r">Headhunters</th></tr></thead>
              <tbody>{g.paises.map((p) => (
                <tr key={p.pais}><td><b style={{ color: 'var(--ink)' }}>{p.pais === '—' ? 'Sin país cargado' : p.pais}</b></td><td className="r">{num(p.total)}</td><td className="r">{p.candidatos}</td><td className="r">{p.confidenciales}</td><td className="r">{p.empresas}</td><td className="r">{p.headhunters}</td></tr>
              ))}</tbody>
            </table></div>
          </Card>
          <div className="grid g2 section">
            <Card title="Ciudades con más usuarios"><Bars data={g.ciudades.map((c) => ({ label: c.pais ? `${c.ciudad} (${c.pais})` : c.ciudad, n: c.n }))} /></Card>
            <Card title="Vacantes activas por ubicación"><Bars data={g.vacantes_por_ciudad.map((c) => ({ label: c.ciudad, n: c.n }))} /></Card>
          </div>
          <p className="muted small" style={{ marginTop: 10 }}>El país se guarda desde la versión de la app que lo pide al registrarse; las cuentas anteriores figuran sin país. Las ciudades son texto libre, por eso pueden aparecer variantes del mismo nombre.</p>
        </>
      )}
    </>
  );
}
