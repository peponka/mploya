import test from 'node:test';
import assert from 'node:assert/strict';

import { handlePagoAviso, type PagoAvisoDeps } from './handler.ts';

const ORDEN = '22222222-2222-4222-8222-222222222222';

function deps(over: Partial<PagoAvisoDeps> = {}) {
  const acreditados: unknown[] = [];
  const marcados: unknown[] = [];
  const d: PagoAvisoDeps = {
    pagosConfigurados: true,
    consultarPago: async (id) => ({ id, status: 'PAID', amount: 9, currency: 'USD', order_id: ORDEN }),
    getOrden: async () => ({ id: ORDEN, provider_payment_id: 'DP-1', applied_at: null }),
    marcarOrden: async (...a) => { marcados.push(a); },
    acreditar: async (...a) => { acreditados.push(a); return { status: 'success' }; },
    ...over,
  };
  return { d, acreditados, marcados };
}

function aviso(body: string, type = 'application/json'): Request {
  return new Request('https://e.test/pago-aviso', { method: 'POST', headers: { 'Content-Type': type }, body });
}

test('pago confirmado por la API: acredita', async () => {
  const { d, acreditados } = deps();
  const r = await handlePagoAviso(aviso('{"payment_id":"DP-1"}'), d);
  assert.equal(r.status, 200);
  assert.deepEqual(acreditados[0], [ORDEN, 'DP-1', 9, 'USD']);
});

test('acepta el aviso como formulario', async () => {
  const { d, acreditados } = deps();
  await handlePagoAviso(aviso('payment_id=DP-1', 'application/x-www-form-urlencoded'), d);
  assert.equal(acreditados.length, 1);
});

test('no cree el estado del aviso: si la API dice PENDING no acredita', async () => {
  const { d, acreditados, marcados } = deps({
    consultarPago: async (id) => ({ id, status: 'PENDING', amount: 9, currency: 'USD', order_id: ORDEN }),
  });
  await handlePagoAviso(aviso('{"payment_id":"DP-1","status":"PAID"}'), d);
  assert.equal(acreditados.length, 0);
  assert.deepEqual(marcados[0], [ORDEN, 'pending', 'PENDING']);
});

test('un pago de otra orden no se mezcla', async () => {
  const { d, acreditados } = deps({
    getOrden: async () => ({ id: ORDEN, provider_payment_id: 'DP-OTRO', applied_at: null }),
  });
  await handlePagoAviso(aviso('{"payment_id":"DP-1"}'), d);
  assert.equal(acreditados.length, 0);
});

test('aviso repetido no acredita dos veces', async () => {
  const { d, acreditados } = deps({
    getOrden: async () => ({ id: ORDEN, provider_payment_id: 'DP-1', applied_at: '2026-12-02T00:00:00Z' }),
  });
  await handlePagoAviso(aviso('{"payment_id":"DP-1"}'), d);
  assert.equal(acreditados.length, 0);
});

test('si la API de dLocal falla devuelve 502 para que reintente', async () => {
  const { d } = deps({ consultarPago: async () => { throw new Error('down'); } });
  const r = await handlePagoAviso(aviso('{"payment_id":"DP-1"}'), d);
  assert.equal(r.status, 502);
});
