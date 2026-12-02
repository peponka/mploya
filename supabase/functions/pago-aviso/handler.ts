// pago-aviso — dLocal Go avisa acá cuando cambia el estado de un pago.
//
// El aviso solo trae `payment_id` y no viene firmado, así que no se le cree:
// se consulta el pago a la API de dLocal Go con nuestra clave secreta y se
// acredita solo si está PAID, es nuestro (order_id) y el monto coincide.
// Es idempotente: si llega dos veces, la segunda no acredita de nuevo.

export interface PagoProveedor {
  id: string;
  status: string;
  amount: number;
  currency: string;
  order_id?: string | null;
}

export interface Orden {
  id: string;
  provider_payment_id: string | null;
  applied_at: string | null;
}

export interface PagoAvisoDeps {
  pagosConfigurados: boolean;
  consultarPago(id: string): Promise<PagoProveedor>;
  getOrden(id: string): Promise<Orden | null>;
  marcarOrden(id: string, status: string, providerStatus: string): Promise<void>;
  acreditar(orderId: string, providerId: string, amount: number, currency: string): Promise<Record<string, unknown>>;
}

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

const ESTADOS: Record<string, string> = {
  PENDING: 'pending',
  REJECTED: 'rejected',
  CANCELLED: 'cancelled',
  EXPIRED: 'expired',
};

function json(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'Cache-Control': 'no-store', 'Content-Type': 'application/json' },
  });
}

async function leerPaymentId(req: Request): Promise<string> {
  const tipo = req.headers.get('Content-Type') ?? '';
  const texto = await req.text();
  try {
    if (tipo.includes('application/x-www-form-urlencoded')) {
      return new URLSearchParams(texto).get('payment_id') ?? '';
    }
    const data = JSON.parse(texto);
    return String(data.payment_id ?? data.paymentId ?? data.id ?? '');
  } catch {
    return new URLSearchParams(texto).get('payment_id') ?? '';
  }
}

export async function handlePagoAviso(req: Request, deps: PagoAvisoDeps): Promise<Response> {
  if (req.method !== 'POST') return json(405, { error: 'method_not_allowed' });
  if (!deps.pagosConfigurados) return json(503, { error: 'payments_unavailable' });

  const paymentId = (await leerPaymentId(req)).trim();
  if (!paymentId || paymentId.length > 120) return json(400, { error: 'missing_payment_id' });

  let pago: PagoProveedor;
  try {
    pago = await deps.consultarPago(paymentId);
  } catch (e) {
    console.error('pago-aviso consultar', e);
    // 5xx: dLocal Go reintenta el aviso más tarde.
    return json(502, { error: 'provider_unavailable' });
  }

  const orderId = String(pago.order_id ?? '');
  if (!UUID.test(orderId) || pago.id !== paymentId) return json(200, { ignored: 'not_ours' });

  const orden = await deps.getOrden(orderId);
  if (!orden) return json(200, { ignored: 'order_not_found' });
  if (orden.provider_payment_id && orden.provider_payment_id !== pago.id) {
    return json(200, { ignored: 'payment_mismatch' });
  }
  if (orden.applied_at) return json(200, { status: 'already_applied' });

  if (pago.status === 'PAID') {
    const r = await deps.acreditar(orden.id, pago.id, pago.amount, pago.currency);
    return json(200, r);
  }

  const estado = ESTADOS[pago.status];
  if (estado) await deps.marcarOrden(orden.id, estado, pago.status);
  return json(200, { status: estado ?? 'unknown' });
}
