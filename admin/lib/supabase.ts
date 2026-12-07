import { createClient, SupabaseClient } from '@supabase/supabase-js';
import { SUPABASE_URL, SUPABASE_ANON_KEY } from './public-config';

let client: SupabaseClient | null = null;

/** Cliente propio del panel: sesión separada de la app de usuarios (otra clave de almacenamiento). */
export function sb(): SupabaseClient {
  if (!client) {
    client = createClient(SUPABASE_URL, SUPABASE_ANON_KEY, {
      auth: { storageKey: 'mploya-admin-auth', persistSession: true, autoRefreshToken: true, detectSessionInUrl: true, flowType: 'pkce' },
    });
  }
  return client;
}

const MENSAJES: [RegExp, string][] = [
  [/falta el doble factor/i, 'Tu sesión necesita el código de doble factor. Volvé a entrar.'],
  [/sin acceso/i, 'Esta cuenta no es administradora.'],
  [/tu rol no tiene permiso/i, 'Tu rol no tiene permiso para esto.'],
  [/JWT expired|PGRST303/i, 'La sesión venció. Volvé a entrar.'],
  [/Failed to fetch|NetworkError/i, 'No hay conexión con el servidor. Revisá internet y probá de nuevo.'],
];

export function mensajeError(e: unknown): string {
  const raw = (e as { message?: string })?.message ?? String(e);
  for (const [re, m] of MENSAJES) if (re.test(raw)) return m;
  return raw.replace(/^admin:\s*/i, '');
}

export async function rpc<T = any>(fn: string, params?: Record<string, unknown>): Promise<T> {
  const { data, error } = await sb().rpc(fn, params ?? {});
  if (error) throw new Error(mensajeError(error));
  return data as T;
}
