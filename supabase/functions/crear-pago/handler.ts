// crear-pago — arma el checkout de dLocal Go para un producto del catálogo.
//
// El navegador solo manda `product_key` (y opcionalmente el país). El precio,
// la moneda y a quién se le acredita salen siempre de la base y de la sesión.

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

// Países donde dLocal Go cobra con medios locales; si no viene, el checkout
// deja elegir.
const PAISES = new Set([
  'AR', 'BO', 'BR', 'CL', 'CO', 'CR', 'EC', 'GT', 'MX', 'PA', 'PE', 'PY', 'UY',
]);

export interface Producto {
  product_key: string;
  name: string;
  amount_usd: number;
  roles: string[];
  active: boolean;
}

export interface CrearPagoDeps {
  authenticate(jwt: string): Promise<string | null>;
  pagosConfigurados: boolean;
  appUrl: string;
  notificationUrl: string;
  getProducto(key: string): Promise<Producto | null>;
  getRol(uid: string): Promise<string | null>;
  crearOrden(o: { user_id: string; product_key: string; amount_usd: number }): Promise<string>;
  guardarProveedor(orderId: string, providerId: string): Promise<void>;
  crearCheckout(body: Record<string, unknown>): Promise<{ id: string; redirect_url?: string | null }>;
}

function json(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, 'Cache-Control': 'no-store', 'Content-Type': 'application/json' },
  });
}

function bearer(req: Request): string | null {
  const match = req.headers.get('Authorization')?.match(/^Bearer\s+(\S+)\s*$/i);
  return match?.[1] ?? null;
}

export async function handleCrearPago(req: Request, deps: CrearPagoDeps): Promise<Response> {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  if (req.method !== 'POST') return json(405, { error: 'method_not_allowed' });

  const jwt = bearer(req);
  if (!jwt) return json(401, { error: 'not_authenticated' });
  let uid: string | null = null;
  try {
    uid = await deps.authenticate(jwt);
  } catch {
    uid = null;
  }
  if (!uid) return json(401, { error: 'not_authenticated' });

  if (!deps.pagosConfigurados) {
    return json(503, { error: 'payments_unavailable', message: 'Los pagos todavía no están activos.' });
  }

  let body: Record<string, unknown> = {};
  try {
    body = await req.json();
  } catch {
    return json(400, { error: 'invalid_body' });
  }
  const key = typeof body.product_key === 'string' ? body.product_key.trim() : '';
  if (!/^[a-z0-9_]{3,40}$/.test(key)) return json(400, { error: 'invalid_product' });

  const producto = await deps.getProducto(key);
  if (!producto || !producto.active) return json(404, { error: 'product_not_found' });

  const rol = await deps.getRol(uid);
  if (!rol || !producto.roles.includes(rol)) return json(403, { error: 'not_allowed' });

  const pais = typeof body.country === 'string' ? body.country.trim().toUpperCase() : '';

  const orderId = await deps.crearOrden({
    user_id: uid,
    product_key: producto.product_key,
    amount_usd: Number(producto.amount_usd),
  });

  const app = deps.appUrl.replace(/\/+$/, '');
  const checkout: Record<string, unknown> = {
    currency: 'USD',
    amount: Number(producto.amount_usd),
    order_id: orderId,
    description: `Mploya · ${producto.name}`,
    success_url: `${app}/?pago=ok&orden=${orderId}`,
    back_url: `${app}/?pago=volver&orden=${orderId}`,
    notification_url: deps.notificationUrl,
  };
  if (PAISES.has(pais)) checkout.country = pais;

  try {
    const pago = await deps.crearCheckout(checkout);
    if (!pago.id || !pago.redirect_url) throw new Error('respuesta sin redirect_url');
    await deps.guardarProveedor(orderId, pago.id);
    return json(200, { order_id: orderId, redirect_url: pago.redirect_url });
  } catch (e) {
    console.error('crear-pago', e);
    return json(502, { error: 'checkout_failed', message: 'No pudimos abrir el pago. Probá de nuevo.' });
  }
}
