'use client';
import { useState } from 'react';
import { Lock } from 'lucide-react';
import { useRpc, PageHead, Card, ErrorBox, Loading, Empty, Kpi, TipoBadge, Seg } from '@/components/ui';
import { UserDrawer } from '@/components/UsersList';
import { fecha, num, usd } from '@/lib/format';

type B = { activos: number; vencidos: number; vendidos: number; ingresos: number;
  lista: { user_id: string; tipo: string; nombre: string; boost: string | null; ciudad: string | null; pais: string | null; desde: string | null; hasta: string; activo: boolean; vistas_perfil_durante: number }[] };

const TIPO_BOOST: Record<string, string> = { local: 'Local', remote: 'Remoto', passport: 'Passport', nacional: 'Nacional' };

export default function Boosts() {
  const { data: b, error, loading, reload } = useRpc<B>('admin_boosts');
  const [f, setF] = useState<'activos' | 'todos'>('activos');
  const [sel, setSel] = useState<string | null>(null);
  const lista = b?.lista.filter((x) => f === 'todos' || x.activo) ?? [];
  return (
    <>
      <PageHead title="Destacate" desc="Perfiles y empresas que pagaron para aparecer primero. Es voluntario: no garantiza contratación ni saca a nadie del feed." />
      {error && <ErrorBox error={error} onRetry={reload} />}
      {loading && !b && <div className="card"><Loading /></div>}
      {b && (
        <>
          <div className="grid g4">
            <Kpi label="Activos ahora" value={num(b.activos)} />
            <Kpi label="Vencidos" value={num(b.vencidos)} />
            <Kpi label="Vendidos" value={num(b.vendidos)} />
            <Kpi label="Ingresos por Destacate" value={usd(b.ingresos)} />
          </div>
          {b.activos + b.vencidos > b.vendidos && <p className="muted small" style={{ marginTop: 10 }}>Hay más destacados que ventas: incluye los regalados por referidos y los de cuentas de prueba.</p>}
          <div className="section">
            <Card title="Quiénes están destacados" action={<Seg value={f} onChange={setF} options={[['activos', 'Activos'], ['todos', 'Historial']]} />} pad={false}>
              {!lista.length ? <Empty title={f === 'activos' ? 'Nadie destacado ahora' : 'Sin historial'} /> : (
                <div className="table-wrap"><table>
                  <thead><tr><th>Cuenta</th><th>Tipo</th><th>Alcance</th><th>Ciudad / país</th><th>Desde</th><th>Hasta</th><th className="r">Vistas del perfil en el período</th></tr></thead>
                  <tbody>{lista.map((x) => (
                    <tr key={x.user_id} className="click" onClick={() => setSel(x.user_id)}>
                      <td><div className="person">{x.tipo === 'confidencial' && <Lock size={13} />}<span className="nm">{x.nombre ?? '—'}</span></div></td>
                      <td><TipoBadge tipo={x.tipo} /></td>
                      <td>{x.boost ? <span className="badge blue">{TIPO_BOOST[x.boost] ?? x.boost}</span> : '—'}</td>
                      <td className="muted">{[x.ciudad, x.pais].filter(Boolean).join(', ') || '—'}</td>
                      <td className="muted">{fecha(x.desde)}</td>
                      <td className="muted">{fecha(x.hasta)} {x.activo && <span className="badge ok">Activo</span>}</td>
                      <td className="r">{x.vistas_perfil_durante}</td>
                    </tr>
                  ))}</tbody>
                </table></div>
              )}
            </Card>
          </div>
          <p className="muted small" style={{ marginTop: 10 }}>Impresiones en el feed y reproducciones durante el destacado no se registran todavía (ver Próximos módulos). Precio y duración se editan en Precios y planes.</p>
        </>
      )}
      {sel && <UserDrawer id={sel} onClose={() => setSel(null)} />}
    </>
  );
}
