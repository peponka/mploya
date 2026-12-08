// enviar-mails — manda los mails pendientes (bienvenida, recordatorio, premio).
//
// La llama la base cada 15 minutos (migración 073) con la service key. La
// lista de pendientes la arma la base (mails_pendientes) y cada mail enviado se
// marca (marcar_mail_enviado), así nunca sale dos veces.
//
// Lógica pura y testeable: el SMTP y Supabase llegan como dependencias.

import { armarMail, rolValido, type Tipo } from './plantillas.ts';

export interface Pendiente {
  user_id: string;
  email: string;
  nombre: string | null;
  rol: string | null;
  pais: string | null;
  tipo: string; // 'bienvenida' | 'recordatorio' | 'premio_<id>'
  premio?: string | null;
  datos?: Record<string, unknown> | null;
  baja_url?: string | null;
}

/** Acceso a la base con la llave que mandó quien llama. */
export interface Base {
  pendientes: (limite: number) => Promise<Pendiente[]>;
  marcar: (userId: string, tipo: string) => Promise<void>;
}

export interface Deps {
  /** false si falta la contraseña de aplicación de Gmail. */
  smtpConfigurado: boolean;
  /**
   * Abre la base con la llave del pedido. mails_pendientes solo la puede
   * ejecutar service_role: con cualquier otra llave falla y se responde 401.
   * Así sirve tanto la llave vieja (JWT) como la nueva (sb_secret_…).
   */
  base: (llave: string) => Base;
  enviar: (m: { para: string; asunto: string; html: string; texto: string }) => Promise<void>;
}

const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json' },
  });

function tipoBase(t: string): Tipo | null {
  if (t === 'bienvenida' || t === 'recordatorio' || t === 'recordatorio2') return t;
  if (t.startsWith('premio_')) return 'premio';
  if (t.startsWith('semanal_')) return 'semanal';
  if (t.startsWith('alertas_')) return 'alertas';
  return null;
}

const EMAIL_OK = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

export async function handleEnviarMails(req: Request, deps: Deps): Promise<Response> {
  if (req.method !== 'POST') return json(405, { error: 'method_not_allowed' });

  // Solo la base (con la service key) puede dispararla.
  const auth = req.headers.get('Authorization') ?? '';
  const token = auth.replace(/^Bearer\s+/i, '').trim();
  if (!token) return json(401, { error: 'unauthorized' });
  const db = deps.base(token);

  let lista: Pendiente[];
  try {
    // Gmail admite ~2000 por día por cuenta: 40 por corrida cada 15 min sobra.
    lista = await db.pendientes(40);
  } catch {
    return json(401, { error: 'unauthorized' });
  }

  if (!deps.smtpConfigurado) {
    return json(200, { enviados: 0, pendientes: lista.length, motivo: 'smtp_no_configurado' });
  }

  let enviados = 0;
  const errores: string[] = [];

  for (const p of lista) {
    const tipo = tipoBase(p.tipo);
    if (!tipo || !EMAIL_OK.test(p.email ?? '')) {
      // Datos inválidos: se marca para no reintentarlo para siempre.
      await db.marcar(p.user_id, p.tipo);
      continue;
    }
    const mail = armarMail({
      tipo,
      rol: rolValido(p.rol),
      nombre: p.nombre ?? '',
      pais: p.pais,
      premio: p.premio ?? null,
      datos: p.datos ?? null,
      bajaUrl: p.baja_url ?? null,
    });
    try {
      await deps.enviar({ para: p.email, ...mail });
      await db.marcar(p.user_id, p.tipo);
      enviados++;
    } catch (e) {
      // No se marca: se reintenta en la próxima corrida.
      errores.push(`${p.tipo}: ${e instanceof Error ? e.message : String(e)}`.slice(0, 200));
      // Si Gmail rechaza la sesión, no tiene sentido seguir con el resto.
      if (/auth|535|534|credentials/i.test(String(e))) break;
    }
  }

  return json(200, { enviados, pendientes: lista.length, errores });
}
