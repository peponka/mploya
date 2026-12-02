// Cliente mínimo de dLocal Go (https://docs.dlocalgo.com).
// Las claves viven solo como secrets de Supabase:
//   DLOCALGO_API_KEY, DLOCALGO_SECRET_KEY, DLOCALGO_ENV (sandbox | production)

export interface DlocalGoPayment {
  id: string;
  status: string;
  amount: number;
  currency: string;
  order_id?: string | null;
  redirect_url?: string | null;
}

export interface DlocalGoConfig {
  apiKey: string;
  secretKey: string;
  env: string;
}

export function dlocalGoConfig(get: (k: string) => string | undefined): DlocalGoConfig | null {
  const apiKey = get('DLOCALGO_API_KEY')?.trim() ?? '';
  const secretKey = get('DLOCALGO_SECRET_KEY')?.trim() ?? '';
  if (!apiKey || !secretKey) return null;
  return { apiKey, secretKey, env: (get('DLOCALGO_ENV') ?? 'sandbox').trim().toLowerCase() };
}

function baseUrl(cfg: DlocalGoConfig): string {
  return cfg.env === 'production' ? 'https://api.dlocalgo.com' : 'https://api-sbx.dlocalgo.com';
}

async function call(cfg: DlocalGoConfig, path: string, init: RequestInit): Promise<DlocalGoPayment> {
  const res = await fetch(`${baseUrl(cfg)}${path}`, {
    ...init,
    headers: {
      Authorization: `Bearer ${cfg.apiKey}:${cfg.secretKey}`,
      'Content-Type': 'application/json',
      Accept: 'application/json',
    },
  });
  const text = await res.text();
  if (!res.ok) throw new Error(`dlocalgo ${res.status}: ${text.slice(0, 300)}`);
  const data = JSON.parse(text);
  return {
    id: String(data.id ?? ''),
    status: String(data.status ?? '').toUpperCase(),
    amount: Number(data.amount),
    currency: String(data.currency ?? '').toUpperCase(),
    order_id: data.order_id ?? null,
    redirect_url: data.redirect_url ?? null,
  };
}

export function createDlocalGoPayment(
  cfg: DlocalGoConfig,
  body: Record<string, unknown>,
): Promise<DlocalGoPayment> {
  return call(cfg, '/v1/payments', { method: 'POST', body: JSON.stringify(body) });
}

export function getDlocalGoPayment(cfg: DlocalGoConfig, id: string): Promise<DlocalGoPayment> {
  return call(cfg, `/v1/payments/${encodeURIComponent(id)}`, { method: 'GET' });
}
