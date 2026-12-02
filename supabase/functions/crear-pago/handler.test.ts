import test from 'node:test';
import assert from 'node:assert/strict';

import { handleCrearPago, type CrearPagoDeps } from './handler.ts';

const OWN = '11111111-1111-4111-8111-111111111111';

function deps(over: Partial<CrearPagoDeps> = {}): CrearPagoDeps & { checkouts: Record<string, unknown>[] } {
  const checkouts: Record<string, unknown>[] = [];
  return {
    checkouts,
    authenticate: async () => OWN,
    pagosConfigurados: true,
    appUrl: 'https://app.mploya.ai/',
    notificationUrl: 'https://x.supabase.co/functions/v1/pago-aviso',
    getProducto: async (key) =>
      key === 'creditos_10'
        ? { product_key: 'creditos_10', name: '10 créditos', amount_usd: 9, roles: ['empresa', 'headhunter'], active: true }
        : null,
    getRol: async () => 'empresa',
    crearOrden: async () => '22222222-2222-4222-8222-222222222222',
    guardarProveedor: async () => {},
    crearCheckout: async (b) => {
      checkouts.push(b);
      return { id: 'DP-1', redirect_url: 'https://checkout-sbx.dlocalgo.com/x' };
    },
    ...over,
  };
}

function req(body: unknown, token = 'tok'): Request {
  return new Request('https://e.test/crear-pago', {
    method: 'POST',
    headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  });
}

test('sin sesión: 401', async () => {
  const r = await handleCrearPago(new Request('https://e.test', { method: 'POST' }), deps());
  assert.equal(r.status, 401);
});

test('sin claves de dLocal: 503', async () => {
  const r = await handleCrearPago(req({ product_key: 'creditos_10' }), deps({ pagosConfigurados: false }));
  assert.equal(r.status, 503);
});

test('el precio sale del catálogo, no del navegador', async () => {
  const d = deps();
  const r = await handleCrearPago(req({ product_key: 'creditos_10', amount: 0.01, currency: 'ARS' }), d);
  assert.equal(r.status, 200);
  assert.equal(d.checkouts[0].amount, 9);
  assert.equal(d.checkouts[0].currency, 'USD');
  assert.equal((await r.json()).redirect_url, 'https://checkout-sbx.dlocalgo.com/x');
  assert.match(String(d.checkouts[0].success_url), /^https:\/\/app\.mploya\.ai\/\?pago=ok/);
});

test('un rol que no corresponde no puede comprar', async () => {
  const r = await handleCrearPago(req({ product_key: 'creditos_10' }), deps({ getRol: async () => 'candidato' }));
  assert.equal(r.status, 403);
});

test('producto inexistente: 404', async () => {
  const r = await handleCrearPago(req({ product_key: 'gratis_todo' }), deps());
  assert.equal(r.status, 404);
});

test('país solo si es uno soportado', async () => {
  const d = deps();
  await handleCrearPago(req({ product_key: 'creditos_10', country: 'py' }), d);
  await handleCrearPago(req({ product_key: 'creditos_10', country: 'XX' }), d);
  assert.equal(d.checkouts[0].country, 'PY');
  assert.equal('country' in d.checkouts[1], false);
});
