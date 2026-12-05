// r2-migrar — Copia a Cloudflare R2 los archivos que ya están en el bucket
// "videos" de Supabase, con la misma ruta (5/12/2026). Se puede correr
// muchas veces: lo que ya está en R2 se saltea. Corta a los ~100 s y la
// siguiente corrida sigue donde quedó.
//
// Cuando no queda nada por copiar y no hubo errores, cambia en la base las
// direcciones de Supabase por las de R2 (reescribir_urls_r2) y apaga su
// propio cron (terminar_migracion_r2). Lo dispara el cron
// 'mploya-migrar-r2' de la migración 074 con la clave de servicio del Vault.
//
// Secretos: R2_ACCESS_KEY_ID, R2_SECRET_ACCESS_KEY. Verify JWT: OFF (la
// autorización es que la clave que llega sea la de servicio).

import { createClient } from 'npm:@supabase/supabase-js@2';
import { AwsClient } from 'npm:aws4fetch@1.0.20';

const CUENTA = '56d434330dbd8ebf014c03bf579e6f7b';
const BUCKET = 'mploya-videos';
const ORIGEN = 'videos';
const LIMITE_MS = 100_000;

async function listarTodo(supabase: ReturnType<typeof createClient>, carpeta = ''): Promise<string[]> {
  const rutas: string[] = [];
  let offset = 0;
  while (true) {
    const { data, error } = await supabase.storage.from(ORIGEN).list(carpeta, { limit: 1000, offset });
    if (error) throw new Error(`listar ${carpeta}: ${error.message}`);
    if (!data || data.length === 0) break;
    for (const f of data) {
      const ruta = carpeta ? `${carpeta}/${f.name}` : f.name;
      if (f.id === null) {
        // Es una carpeta.
        rutas.push(...(await listarTodo(supabase, ruta)));
      } else if (f.name !== '.emptyFolderPlaceholder') {
        rutas.push(ruta);
      }
    }
    if (data.length < 1000) break;
    offset += 1000;
  }
  return rutas;
}

Deno.serve(async (req) => {
  const inicio = Date.now();
  const keyId = Deno.env.get('R2_ACCESS_KEY_ID');
  const secreto = Deno.env.get('R2_SECRET_ACCESS_KEY');
  if (!keyId || !secreto) return Response.json({ error: 'r2_no_configurado' }, { status: 500 });

  const llave = (req.headers.get('Authorization') ?? '').replace(/^Bearer\s+/i, '');
  const supabase = createClient(Deno.env.get('SUPABASE_URL')!, llave, {
    auth: { persistSession: false },
  });
  // Sólo la clave de servicio puede listar usuarios: así se autoriza.
  const prueba = await supabase.auth.admin.listUsers({ page: 1, perPage: 1 });
  if (prueba.error) return Response.json({ error: 'no_autorizado' }, { status: 401 });

  const aws = new AwsClient({ accessKeyId: keyId, secretAccessKey: secreto, service: 's3', region: 'auto' });
  const base = `https://${CUENTA}.r2.cloudflarestorage.com/${BUCKET}/`;

  const rutas = await listarTodo(supabase);
  let copiados = 0, yaEstaban = 0, errores = 0;
  const detalleErrores: string[] = [];
  let pendientes = 0;

  for (const ruta of rutas) {
    if (Date.now() - inicio > LIMITE_MS) {
      pendientes++;
      continue;
    }
    const destino = base + ruta.split('/').map(encodeURIComponent).join('/');
    try {
      const head = await aws.fetch(destino, { method: 'HEAD' });
      if (head.ok) {
        yaEstaban++;
        continue;
      }
      const { data, error } = await supabase.storage.from(ORIGEN).download(ruta);
      if (error || !data) throw new Error(error?.message ?? 'sin datos');
      const bytes = new Uint8Array(await data.arrayBuffer());
      const put = await aws.fetch(destino, {
        method: 'PUT',
        body: bytes,
        headers: {
          'Content-Type': data.type || 'application/octet-stream',
          'Cache-Control': 'public, max-age=31536000',
        },
      });
      if (!put.ok) throw new Error(`PUT ${put.status} ${await put.text()}`);
      copiados++;
    } catch (e) {
      errores++;
      if (detalleErrores.length < 10) detalleErrores.push(`${ruta}: ${(e as Error).message}`);
    }
  }

  let urlsCambiadas: unknown = null;
  let terminado = false;
  if (pendientes === 0 && errores === 0) {
    const r = await supabase.rpc('reescribir_urls_r2');
    if (r.error) {
      detalleErrores.push(`reescribir_urls_r2: ${r.error.message}`);
    } else {
      urlsCambiadas = r.data;
      const t = await supabase.rpc('terminar_migracion_r2');
      terminado = !t.error;
      if (t.error) detalleErrores.push(`terminar_migracion_r2: ${t.error.message}`);
    }
  }

  const resumen = {
    total: rutas.length, copiados, yaEstaban, pendientes, errores,
    urlsCambiadas, terminado, detalleErrores, segundos: Math.round((Date.now() - inicio) / 1000),
  };
  console.log(JSON.stringify(resumen));
  return Response.json(resumen);
});
