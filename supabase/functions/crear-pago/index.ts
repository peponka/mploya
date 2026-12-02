import { createClient } from 'npm:@supabase/supabase-js@2';

import { createDlocalGoPayment, dlocalGoConfig } from '../_shared/dlocalgo.ts';
import { handleCrearPago } from './handler.ts';

const url = Deno.env.get('SUPABASE_URL') ?? '';
const admin = createClient(url, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '', {
  auth: { persistSession: false },
});
const cfg = dlocalGoConfig((k) => Deno.env.get(k));

Deno.serve((req) =>
  handleCrearPago(req, {
    authenticate: async (jwt) => {
      const { data, error } = await admin.auth.getUser(jwt);
      return error ? null : data.user?.id ?? null;
    },
    pagosConfigurados: cfg !== null,
    appUrl: Deno.env.get('APP_URL') ?? 'https://app.mploya.ai',
    notificationUrl: `${url}/functions/v1/pago-aviso`,
    getProducto: async (key) => {
      const { data } = await admin
        .from('payment_products')
        .select('product_key, name, amount_usd, roles, active')
        .eq('product_key', key)
        .maybeSingle();
      return data ?? null;
    },
    getRol: async (uid) => {
      const { data } = await admin.rpc('_pago_rol', { p_uid: uid });
      return typeof data === 'string' ? data : null;
    },
    crearOrden: async (o) => {
      const { data, error } = await admin.from('payment_orders').insert(o).select('id').single();
      if (error) throw error;
      return data.id as string;
    },
    guardarProveedor: async (orderId, providerId) => {
      const { error } = await admin
        .from('payment_orders')
        .update({ provider_payment_id: providerId, status: 'pending', updated_at: new Date().toISOString() })
        .eq('id', orderId);
      if (error) throw error;
    },
    crearCheckout: (body) => createDlocalGoPayment(cfg!, body),
  })
);
