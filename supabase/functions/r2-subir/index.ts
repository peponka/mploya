// r2-subir — Da un permiso de subida (URL firmada, 15 min) para guardar un
// video o una imagen en Cloudflare R2 en vez de Supabase Storage (5/12/2026).
// Motivo: el tráfico de videos desde Supabase pasaba el límite gratis
// ("Cached Egress"); desde R2 la salida es gratis.
//
// La app manda { carpeta, ext, extra? } con el JWT del usuario. La ruta la
// arma el servidor con el uid del que pide, así nadie puede pisar archivos
// de otro. Devuelve { url, headers, publicUrl }: la app hace PUT de los bytes
// a `url` con esos `headers` y guarda `publicUrl` en su perfil.
//
// Secretos (Supabase → Edge Functions → Secrets): R2_ACCESS_KEY_ID,
// R2_SECRET_ACCESS_KEY. Verify JWT: ON.

import { createClient } from 'npm:@supabase/supabase-js@2';
import { AwsClient } from 'npm:aws4fetch@1.0.20';

const CUENTA = '56d434330dbd8ebf014c03bf579e6f7b';
const BUCKET = 'mploya-videos';
const PUBLICO = 'https://pub-73dda3b36e464aaab6f7f27fe72c5d58.r2.dev';

const CARPETAS = new Set(['pitches', 'nexus', 'avatars', 'stories', 'culture', 'interviews']);
const TIPOS: Record<string, string> = {
  mp4: 'video/mp4',
  webm: 'video/webm',
  mov: 'video/quicktime',
  jpg: 'image/jpeg',
  jpeg: 'image/jpeg',
  png: 'image/png',
  webp: 'image/webp',
};

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Content-Type': 'application/json',
};

function json(cuerpo: unknown, status = 200): Response {
  return new Response(JSON.stringify(cuerpo), { status, headers: cors });
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  if (req.method !== 'POST') return json({ error: 'metodo' }, 405);

  const keyId = Deno.env.get('R2_ACCESS_KEY_ID');
  const secreto = Deno.env.get('R2_SECRET_ACCESS_KEY');
  if (!keyId || !secreto) return json({ error: 'r2_no_configurado' }, 500);

  const auth = req.headers.get('Authorization') ?? '';
  const supabase = createClient(
    Deno.env.get('SUPABASE_URL')!,
    Deno.env.get('SUPABASE_ANON_KEY')!,
    { global: { headers: { Authorization: auth } } },
  );
  const { data: u, error: errU } = await supabase.auth.getUser(auth.replace(/^Bearer\s+/i, ''));
  if (errU || !u?.user) return json({ error: 'no_autorizado' }, 401);
  const uid = u.user.id;

  let body: { carpeta?: string; ext?: string; extra?: string };
  try {
    body = await req.json();
  } catch {
    return json({ error: 'body' }, 400);
  }
  const carpeta = String(body.carpeta ?? '');
  const ext = String(body.ext ?? '').toLowerCase();
  if (!CARPETAS.has(carpeta)) return json({ error: 'carpeta' }, 400);
  const tipo = TIPOS[ext];
  if (!tipo) return json({ error: 'tipo' }, 400);
  const extra = String(body.extra ?? '').replace(/[^a-zA-Z0-9_-]/g, '').slice(0, 80);

  const azar = crypto.randomUUID().slice(0, 8);
  const clave = `${carpeta}/${uid}_${extra ? extra + '_' : ''}${Date.now()}_${azar}.${ext}`;

  const headers = {
    'Content-Type': tipo,
    // Cada archivo tiene nombre único y nunca cambia: se puede guardar un año.
    'Cache-Control': 'public, max-age=31536000, immutable',
  };

  const aws = new AwsClient({ accessKeyId: keyId, secretAccessKey: secreto, service: 's3', region: 'auto' });
  const destino = new URL(`https://${CUENTA}.r2.cloudflarestorage.com/${BUCKET}/${clave}`);
  destino.searchParams.set('X-Amz-Expires', '900');
  const firmado = await aws.sign(new Request(destino, { method: 'PUT', headers }), {
    aws: { signQuery: true, allHeaders: true },
  });

  return json({ url: firmado.url, headers, publicUrl: `${PUBLICO}/${clave}`, clave });
});
