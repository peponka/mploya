export const usd = (n: number | null | undefined) =>
  n == null ? '—' : new Intl.NumberFormat('es-PY', { style: 'currency', currency: 'USD', maximumFractionDigits: n % 1 ? 2 : 0 }).format(n);

export const num = (n: number | null | undefined) => (n == null ? '—' : new Intl.NumberFormat('es-PY').format(n));

export const fecha = (s?: string | null, conHora = false) => {
  if (!s) return '—';
  const d = new Date(s);
  return d.toLocaleDateString('es-PY', { day: 'numeric', month: 'short', year: d.getFullYear() !== new Date().getFullYear() ? 'numeric' : undefined, ...(conHora ? { hour: '2-digit', minute: '2-digit' } : {}) });
};

export const hace = (s?: string | null) => {
  if (!s) return 'nunca';
  const m = Math.round((Date.now() - new Date(s).getTime()) / 60000);
  if (m < 1) return 'recién';
  if (m < 60) return `hace ${m} min`;
  const h = Math.round(m / 60);
  if (h < 24) return `hace ${h} h`;
  const d = Math.round(h / 24);
  if (d < 7) return `hace ${d} d`;
  return fecha(s);
};

export const pct = (a: number, b: number) => (b ? Math.round(((a - b) / b) * 100) : null);

export const TIPOS: Record<string, string> = {
  candidato: 'Candidato', confidencial: 'Confidencial', empresa: 'Empresa', headhunter: 'Headhunter', sin_rol: 'Sin rol',
};

export const ESTADOS_PAGO: Record<string, string> = {
  created: 'Creado', pending: 'Pendiente', review: 'En revisión', paid: 'Aprobado', rejected: 'Rechazado', cancelled: 'Cancelado', expired: 'Vencido',
};

export function descargarCSV(nombre: string, filas: Record<string, unknown>[]) {
  if (!filas.length) return;
  const cols = Object.keys(filas[0]);
  const esc = (v: unknown) => {
    const s = v == null ? '' : typeof v === 'object' ? JSON.stringify(v) : String(v);
    return /[",\n;]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
  };
  const csv = '﻿' + [cols.join(','), ...filas.map((f) => cols.map((c) => esc(f[c])).join(','))].join('\n');
  const a = document.createElement('a');
  a.href = URL.createObjectURL(new Blob([csv], { type: 'text/csv;charset=utf-8' }));
  a.download = `${nombre}-${new Date().toISOString().slice(0, 10)}.csv`;
  a.click();
  URL.revokeObjectURL(a.href);
}
