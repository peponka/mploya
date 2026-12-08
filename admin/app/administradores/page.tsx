'use client';
import { useState } from 'react';
import { UserPlus } from 'lucide-react';
import { useRpc, PageHead, Card, ErrorBox, Loading, ReasonDialog } from '@/components/ui';
import { useAdmin } from '@/components/AdminProvider';
import { rolNombre } from '@/components/Shell';
import { rpc } from '@/lib/supabase';
import { fecha } from '@/lib/format';

type A = { user_id: string; nombre: string | null; email: string | null; rol: string; activo: boolean; motivo: string; desde: string; mfa: boolean };

const ROLES: [string, string][] = [
  ['super_admin', 'Acceso total. Ver identidad de confidenciales con motivo.'],
  ['operaciones', 'Usuarios, empresas, vacantes, contenido, analytics y verificaciones. Puede suspender.'],
  ['finanzas', 'Pagos, créditos, precios y planes.'],
  ['moderador', 'Denuncias, contenido, verificaciones y suspensiones.'],
  ['soporte', 'Consulta de usuarios y vacantes, sin acciones.'],
  ['marketing', 'Dashboard, analytics y geografía.'],
  ['tecnico', 'Dashboard, analytics y auditoría.'],
  ['analista', 'Solo lectura de indicadores, analytics y finanzas agregadas.'],
];

export default function Administradores() {
  const { toast } = useAdmin();
  const { data, error, loading, reload } = useRpc<A[]>('admin_list_admins');
  const [form, setForm] = useState<null | { email: string; rol: string; activo: boolean; nuevo: boolean }>(null);

  return (
    <>
      <PageHead title="Administradores y permisos" desc="Quién puede entrar al panel y qué puede hacer. Todos entran con doble factor; los permisos se validan en el servidor.">
        <button className="btn primary" onClick={() => setForm({ email: '', rol: 'soporte', activo: true, nuevo: true })}><UserPlus /> Agregar administrador</button>
      </PageHead>
      {error && <ErrorBox error={error} onRetry={reload} />}
      <Card pad={false}>
        {loading && !data ? <Loading /> : (
          <div className="table-wrap"><table>
            <thead><tr><th>Persona</th><th>Rol</th><th>Doble factor</th><th>Desde</th><th>Estado</th><th /></tr></thead>
            <tbody>{data?.map((a) => (
              <tr key={a.user_id}>
                <td><b style={{ color: 'var(--ink)' }}>{a.nombre ?? '—'}</b><div className="muted small">{a.email}</div></td>
                <td><span className="badge blue">{rolNombre(a.rol)}</span></td>
                <td>{a.mfa ? <span className="badge ok">Configurado</span> : <span className="badge warn">Pendiente (lo configura al entrar)</span>}</td>
                <td className="muted">{fecha(a.desde)}</td>
                <td>{a.activo ? <span className="badge ok"><span className="dot" />Activo</span> : <span className="badge">Sin acceso</span>}</td>
                <td><button className="btn sm" onClick={() => setForm({ email: a.email ?? '', rol: a.rol, activo: a.activo, nuevo: false })}>Cambiar</button></td>
              </tr>
            ))}</tbody>
          </table></div>
        )}
      </Card>
      <div className="section">
        <Card title="Qué puede hacer cada rol">
          <div className="stat-list">{ROLES.map(([r, d]) => <div key={r} className="stat-row"><b>{rolNombre(r)}</b><span className="muted" style={{ textAlign: 'right' }}>{d}</span></div>)}</div>
        </Card>
      </div>
      {form && (
        <ReasonDialog title={form.nuevo ? 'Agregar administrador' : `Cambiar acceso de ${form.email}`} confirm="Guardar" onClose={() => setForm(null)}
          desc="La persona tiene que tener una cuenta de Mploya creada con ese email. No podés cambiar tu propio rol."
          extra={
            <div style={{ display: 'grid', gap: 10 }}>
              {form.nuevo && <input className="input" style={{ width: '100%' }} type="email" placeholder="email@empresa.com" value={form.email} onChange={(e) => setForm({ ...form, email: e.target.value })} aria-label="Email" />}
              <select className="select" value={form.rol} onChange={(e) => setForm({ ...form, rol: e.target.value })} aria-label="Rol">{ROLES.map(([r]) => <option key={r} value={r}>{rolNombre(r)}</option>)}</select>
              <label style={{ display: 'flex', gap: 8, alignItems: 'center' }}><input type="checkbox" checked={form.activo} onChange={(e) => setForm({ ...form, activo: e.target.checked })} /> Con acceso al panel</label>
            </div>
          }
          onConfirm={async (r) => { await rpc('admin_set_admin', { p_email: form.email, p_role: form.rol, p_active: form.activo, p_reason: r }); toast('Guardado'); reload(); }} />
      )}
    </>
  );
}
