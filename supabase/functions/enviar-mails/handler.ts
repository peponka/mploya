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
}

export interface Deps {
  serviceKey: string;
  /** false si falta la contraseña de aplicación de Gmail. */
  smtpConfigurado: boolean;
  pendientes: (limite: number) => Promise<Pendiente[]>;
  enviar: (m: { para: string; asunto: string; html: string; texto: string }) => Promise<void>;
  marcar: (userId: string, tipo: string) => Promise<void>;
}

const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json' },
  });

function tipoBase(t: string): Tipo | null {
  if (t === 'bienvenida' || t === 'recordatorio') return t;
  if (t.startsWith('premio_')) return 'premio';
  return null;
}

/** Rol de un JWT (la firma ya la valida Supabase: se despliega con verify_jwt). */
export function rolDelJwt(token: string): string | null {
  try {
    const parte = token.split('.')[1];
    if (!parte) return null;
    const b64 = parte.replace(/-/g, '+').replace(/_/g, '/');
    const json = JSON.parse(atob(b64 + '='.repeat((4 - (b64.length % 4)) % 4)));
    return typeof json.role === 'string' ? json.role : null;
  } catch {
    return null;
  }
}

const EMAIL_OK = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

export async function handleEnviarMails(req: Request, deps: Deps): Promise<Response> {
  if (req.method !== 'POST') return json(405, { error: 'method_not_allowed' });

  // Solo la base (con la service key) puede dispararla.
  const auth = req.headers.get('Authorization') ?? '';
  const token = auth.replace(/^Bearer\s+/i, '').trim();
  if (!token || (token !== deps.serviceKey && rolDelJwt(token) !== 'service_role')) {
    return json(401, { error: 'unauthorized' });
  }

  if (!deps.smtpConfigurado) {
    return json(200, { enviados: 0, motivo: 'smtp_no_configurado' });
  }

  // Gmail admite ~2000 por día por cuenta: 40 por corrida cada 15 min sobra.
  const lista = await deps.pendientes(40);
  let enviados = 0;
  const errores: string[] = [];

  for (const p of lista) {
    const tipo = tipoBase(p.tipo);
    if (!tipo || !EMAIL_OK.test(p.email ?? '')) {
      // Datos inválidos: se marca para no reintentarlo para siempre.
      await deps.marcar(p.user_id, p.tipo);
      continue;
    }
    const mail = armarMail({
      tipo,
      rol: rolValido(p.rol),
      nombre: p.nombre ?? '',
      pais: p.pais,
      premio: p.premio ?? null,
    });
    try {
      await deps.enviar({ para: p.email, ...mail });
      await deps.marcar(p.user_id, p.tipo);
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
