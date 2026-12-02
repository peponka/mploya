// Se despliega con verify_jwt desactivado: quien llama es dLocal Go, no un
// usuario. La seguridad está en consultar el pago a la API (ver handler.ts).
import { createClient } from 'npm:@supabase/supabase-js@2';

import { dlocalGoConfig, getDlocalGoPayment } from '../_shared/dlocalgo.ts';
import { handlePagoAviso } from './handler.ts';

const admin = createClient(
  Deno.env.get('SUPABASE_URL') ?? '',
  Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '',
  { auth: { persistSession: false } },
);
const cfg = dlocalGoConfig((k) => Deno.env.get(k));

Deno.serve((req) =>
  handlePagoAviso(req, {
    pagosConfigurados: cfg !== null,
    consultarPago: (id) => getDlocalGoPayment(cfg!, id),
    getOrden: async (id) => {
      const { data } = await admin
        .from('payment_orders')
        .select('id, provider_payment_id, applied_at')
        .eq('id', id)
        .maybeSingle();
      return data ?? null;
    },
    marcarOrden: async (id, status, providerStatus) => {
      await admin
        .from('payment_orders')
        .update({ status, provider_status: providerStatus, updated_at: new Date().toISOString() })
        .eq('id', id)
        .is('applied_at', null);
    },
    acreditar: async (orderId, providerId, amount, currency) => {
      const { data, error } = await admin.rpc('apply_payment_order', {
        p_order_id: orderId,
        p_provider_payment_id: providerId,
        p_amount: amount,
        p_currency: currency,
      });
      if (error) throw error;
      return (data ?? {}) as Record<string, unknown>;
    },
  })
);
