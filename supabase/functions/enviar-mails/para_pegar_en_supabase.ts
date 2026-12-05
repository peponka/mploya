// send-emails — TODO EN UN ARCHIVO para pegar en el editor de Supabase.
// Desplegar con "Verify JWT" APAGADO (la autorización la hace la base).
// Generado desde plantillas.ts + handler.ts + index.ts; si cambiás algo, cambialo allá.

import { createClient } from 'npm:@supabase/supabase-js@2';
import { SMTPClient } from 'https://deno.land/x/denomailer@1.6.0/mod.ts';

// ═══ plantillas.ts ═══
// Plantillas de los mails de Mploya (3/12/2026, Pedro). Salen desde
// team@mploya.ai. Idioma por país de la cuenta: US → inglés, BR → portugués,
// el resto → español rioplatense.
//
// HTML con tablas y estilos en línea: es lo único que respetan Gmail, Outlook
// y Apple Mail por igual.

export type Idioma = 'es' | 'en' | 'pt';
export type Rol = 'candidato' | 'confidencial' | 'empresa' | 'headhunter';
export type Tipo = 'bienvenida' | 'recordatorio' | 'premio';

export interface DatosMail {
  tipo: Tipo;
  rol: Rol;
  nombre: string;
  pais?: string | null;
  /** Para "premio": 'creditos' o 'boost'. */
  premio?: string | null;
}

export interface MailArmado {
  asunto: string;
  html: string;
  texto: string;
}

const APP = 'https://app.mploya.ai';

export function idiomaDePais(pais?: string | null): Idioma {
  const p = (pais ?? '').trim().toUpperCase();
  if (p === 'US' || p === 'CA' || p === 'GB') return 'en';
  if (p === 'BR' || p === 'PT') return 'pt';
  return 'es';
}

export function rolValido(r?: string | null): Rol {
  return r === 'confidencial' || r === 'empresa' || r === 'headhunter' ? r : 'candidato';
}

const esc = (s: string) =>
  s.replace(/[&<>"']/g, (c) =>
    ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]!));

function primerNombre(nombre: string, idioma: Idioma): string {
  const n = (nombre ?? '').trim().split(/\s+/)[0] ?? '';
  // Nombres vacíos o raros (mails, números): saludo genérico.
  if (!n || n.includes('@') || /\d/.test(n) || n.length > 24) {
    return idioma === 'en' ? 'there' : idioma === 'pt' ? '' : '';
  }
  return n.charAt(0).toUpperCase() + n.slice(1);
}

// ── Textos ──────────────────────────────────────────────────────────────────

interface Contenido {
  asunto: string;
  titulo: string;
  bajada: string;
  puntos: [string, string][]; // [emoji, texto]
  cta: string;
  posdata?: string;
}

function hola(idioma: Idioma, n: string): string {
  if (idioma === 'en') return `Hi ${n || 'there'}!`;
  if (idioma === 'pt') return n ? `Olá, ${n}!` : 'Olá!';
  return n ? `¡Hola, ${n}!` : '¡Hola!';
}

function contenido(d: DatosMail, idioma: Idioma): Contenido {
  const n = primerNombre(d.nombre, idioma);
  const T = (es: string, en: string, pt: string) =>
    idioma === 'en' ? en : idioma === 'pt' ? pt : es;

  if (d.tipo === 'bienvenida') {
    const porRol: Record<Rol, Omit<Contenido, 'asunto' | 'titulo' | 'cta'>> = {
      candidato: {
        bajada: T(
          'En Mploya las empresas te conocen por video, no por un PDF. Tu primer paso: grabar un video de un minuto contando quién sos.',
          'On Mploya, companies get to know you by video, not a PDF. Your first step: record a one-minute video about who you are.',
          'No Mploya, as empresas te conhecem por vídeo, não por um PDF. Seu primeiro passo: gravar um vídeo de um minuto contando quem você é.'),
        puntos: [
          ['🎥', T('Un video de un minuto dice más que un CV.', 'A one-minute video says more than a CV.', 'Um vídeo de um minuto diz mais que um currículo.')],
          ['✨', T('La IA analiza tu video y te dice qué mejorar.', 'AI reviews your video and tells you what to improve.', 'A IA analisa seu vídeo e diz o que melhorar.')],
          ['📍', T('Te mostramos primero las vacantes que tenés cerca.', 'We show you nearby jobs first.', 'Mostramos primeiro as vagas perto de você.')],
          ['💬', T('Las empresas te escriben directo.', 'Companies message you directly.', 'As empresas escrevem direto para você.')],
        ],
      },
      confidencial: {
        bajada: T(
          'Buscá trabajo sin que nadie sepa quién sos. Tu nombre, tu foto y tu empresa quedan ocultos hasta que vos decidas.',
          'Look for a job without anyone knowing who you are. Your name, photo and company stay hidden until you decide.',
          'Procure emprego sem que ninguém saiba quem você é. Seu nome, foto e empresa ficam ocultos até você decidir.'),
        puntos: [
          ['🔒', T('Solo te ve quien te desbloquea.', 'Only whoever unlocks you can see you.', 'Só quem te desbloqueia pode te ver.')],
          ['🆓', T('Para vos es gratis: paga la empresa.', "It's free for you: the company pays.", 'Para você é grátis: a empresa paga.')],
          ['✨', T('La IA analiza tu video y te dice qué mejorar.', 'AI reviews your video and tells you what to improve.', 'A IA analisa seu vídeo e diz o que melhorar.')],
        ],
      },
      empresa: {
        bajada: T(
          'Conocé a tus candidatos antes de la primera entrevista. Tu primer paso: publicar tu primera vacante, es gratis.',
          'Meet your candidates before the first interview. Your first step: post your first job, it\'s free.',
          'Conheça seus candidatos antes da primeira entrevista. Seu primeiro passo: publicar sua primeira vaga, é grátis.'),
        puntos: [
          ['🎥', T('Candidatos con video, no solo un CV.', 'Candidates with video, not just a CV.', 'Candidatos com vídeo, não só um currículo.')],
          ['✨', T('La IA redacta tus vacantes y te dice qué candidato encaja mejor.', 'AI writes your job posts and tells you which candidate fits best.', 'A IA escreve suas vagas e diz qual candidato combina melhor.')],
          ['📍', T('Primero el talento que tenés cerca.', 'Nearby talent comes first.', 'Primeiro os talentos perto de você.')],
        ],
      },
      headhunter: {
        bajada: T(
          'Tu cartera de talento, en video. Tu primer paso: cargar un cliente y abrir tu primera búsqueda.',
          'Your talent pool, on video. Your first step: add a client and open your first search.',
          'Sua carteira de talentos, em vídeo. Seu primeiro passo: cadastrar um cliente e abrir sua primeira busca.'),
        puntos: [
          ['🗂️', T('Clientes, búsquedas y pipeline en un solo lugar.', 'Clients, searches and pipeline in one place.', 'Clientes, buscas e pipeline em um só lugar.')],
          ['✨', T('Match con IA y entrevistas que la IA arma y resume.', 'AI matching and interviews that AI builds and summarizes.', 'Match com IA e entrevistas que a IA monta e resume.')],
          ['🔓', T('Accedé al talento confidencial.', 'Access confidential talent.', 'Acesse talentos confidenciais.')],
        ],
      },
    };
    return {
      asunto: T('Te damos la bienvenida a Mploya', 'Welcome to Mploya', 'Boas-vindas ao Mploya'),
      titulo: hola(idioma, n),
      cta: T('Abrir Mploya', 'Open Mploya', 'Abrir o Mploya'),
      posdata: T(
        'Si tenés una duda, respondé este mail: lo leemos nosotros.',
        'Got a question? Just reply to this email, a real person reads it.',
        'Tem alguma dúvida? Responda este e-mail, uma pessoa de verdade lê.'),
      ...porRol[d.rol],
    };
  }

  if (d.tipo === 'recordatorio') {
    const empresa = d.rol === 'empresa';
    const hh = d.rol === 'headhunter';
    return {
      asunto: empresa
        ? T('Tu primera vacante te está esperando', 'Your first job post is waiting', 'Sua primeira vaga está esperando')
        : hh
          ? T('Abrí tu primera búsqueda en Mploya', 'Open your first search on Mploya', 'Abra sua primeira busca no Mploya')
          : T('Te falta un paso: tu video', 'One step left: your video', 'Falta um passo: seu vídeo'),
      titulo: hola(idioma, n),
      bajada: empresa
        ? T('Publicar una vacante tarda dos minutos y es gratis. Apenas la publiques, empezás a recibir candidatos con video.',
            'Posting a job takes two minutes and it\'s free. As soon as you post it, you start getting candidates with video.',
            'Publicar uma vaga leva dois minutos e é grátis. Assim que publicar, você começa a receber candidatos com vídeo.')
        : hh
          ? T('Cargá un cliente, abrí una búsqueda y sumá candidatos con video a tu pipeline.',
              'Add a client, open a search and add candidates with video to your pipeline.',
              'Cadastre um cliente, abra uma busca e adicione candidatos com vídeo ao seu pipeline.')
          : T('Los perfiles con video reciben muchos más mensajes. Grabarlo tarda un minuto y lo podés repetir las veces que quieras.',
              'Profiles with a video get many more messages. Recording it takes a minute and you can redo it as many times as you want.',
              'Perfis com vídeo recebem muito mais mensagens. Gravar leva um minuto e você pode refazer quantas vezes quiser.'),
      puntos: [],
      cta: empresa
        ? T('Publicar mi vacante', 'Post my job', 'Publicar minha vaga')
        : hh
          ? T('Abrir mi búsqueda', 'Open my search', 'Abrir minha busca')
          : T('Grabar mi video', 'Record my video', 'Gravar meu vídeo'),
    };
  }

  // premio
  const creditos = d.premio === 'creditos';
  return {
    asunto: T('Ganaste un premio en Mploya 🎁', 'You earned a reward on Mploya 🎁', 'Você ganhou um prêmio no Mploya 🎁'),
    titulo: hola(idioma, n),
    bajada: creditos
      ? T('Por una invitación ganaste 5 créditos: alcanzan para desbloquear un perfil. Ya los tenés en tu cuenta.',
          'Thanks to an invitation you earned 5 credits: enough to unlock one profile. They\'re already in your account.',
          'Por um convite você ganhou 5 créditos: dá para desbloquear um perfil. Já estão na sua conta.')
      : T('Por una invitación ganaste 7 días de Boost: durante una semana salís primero en el feed. Ya está activo.',
          'Thanks to an invitation you earned 7 days of Boost: for a week you show up first in the feed. It\'s already on.',
          'Por um convite você ganhou 7 dias de Boost: durante uma semana você aparece primeiro no feed. Já está ativo.'),
    puntos: [
      ['🎁', T('Seguí invitando: cada persona que dé su primer paso les da premio a los dos.',
               'Keep inviting: everyone who takes their first step earns you both a reward.',
               'Continue convidando: cada pessoa que der o primeiro passo dá prêmio para os dois.')],
    ],
    cta: T('Ver en Mploya', 'See it on Mploya', 'Ver no Mploya'),
  };
}

// ── Armado ──────────────────────────────────────────────────────────────────


export function armarMail(d: DatosMail): MailArmado {
  const idioma = idiomaDePais(d.pais);
  const c = contenido(d, idioma);
  const T = (es: string, en: string, pt: string) =>
    idioma === 'en' ? en : idioma === 'pt' ? pt : es;
  const pie = T(
    'Recibís este mail porque tenés una cuenta en Mploya. Si no querés recibir más, respondé con la palabra BAJA.',
    'You\'re getting this email because you have a Mploya account. To stop receiving them, reply with the word STOP.',
    'Você recebe este e-mail porque tem uma conta no Mploya. Para não receber mais, responda com a palavra SAIR.');

  const LOGO = 'https://app.mploya.ai/icons/Icon-192.png';
  const AZUL = '#1F5ED9';
  const TINTA = '#0B1220';
  const FUENTE = "'Helvetica Neue',Helvetica,Arial,sans-serif";

  const puntosHtml = c.puntos
    .map(([emo, t]) => `
          <tr>
            <td width="52" valign="middle" style="padding:7px 0">
              <div style="width:40px;height:40px;border-radius:12px;background:#EAF1FD;text-align:center;line-height:40px;font-size:19px">${emo}</div>
            </td>
            <td valign="middle" style="padding:7px 0;font-family:${FUENTE};font-size:15px;line-height:22px;color:#2B3343">${esc(t)}</td>
          </tr>`)
    .join('');

  // Diseño 5/12/2026: logo grande arriba, franja celeste de marca con el
  // saludo, puntos con íconos en cuadraditos celestes y botón celeste.
  const html = `<!DOCTYPE html>
<html lang="${idioma}">
<head>
<meta charset="utf-8"/>
<meta name="viewport" content="width=device-width,initial-scale=1"/>
<meta name="color-scheme" content="light"/>
<meta name="supported-color-schemes" content="light"/>
<title>${esc(c.asunto)}</title>
</head>
<body style="margin:0;padding:0;background:#EEF2F8">
<span style="display:none;max-height:0;overflow:hidden;opacity:0">${esc(c.bajada.slice(0, 110))}</span>
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:#EEF2F8">
  <tr><td align="center" style="padding:36px 14px 40px">
    <table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:540px">
      <tr><td align="center" style="padding:0 0 22px">
        <table role="presentation" cellpadding="0" cellspacing="0"><tr>
          <td valign="middle"><img src="${LOGO}" width="48" height="48" alt="Mploya" style="display:block;border:0;border-radius:12px;width:48px;height:48px;background:${AZUL};color:#FFFFFF;font-family:${FUENTE};font-size:12px"></td>
          <td valign="middle" style="padding-left:12px;font-family:${FUENTE};font-size:28px;line-height:32px;font-weight:800;letter-spacing:-0.5px;color:${TINTA}">mploya</td>
        </tr></table>
      </td></tr>
      <tr><td style="background:#FFFFFF;border-radius:24px;overflow:hidden;border:1px solid #E1E7F0">
        <table role="presentation" width="100%" cellpadding="0" cellspacing="0">
          <tr><td style="background:${AZUL};background-image:linear-gradient(135deg,#2A6AE6 0%,#1748B3 100%);border-radius:24px 24px 0 0;padding:38px 34px 34px">
            <div style="font-family:Georgia,'Times New Roman',serif;font-size:36px;line-height:40px;color:#FFFFFF">${esc(c.titulo)}</div>
            <div style="padding-top:14px;font-family:${FUENTE};font-size:16px;line-height:25px;color:#DCE7FB">${esc(c.bajada)}</div>
          </td></tr>
          ${c.puntos.length ? `<tr><td style="padding:26px 34px 6px">
            <table role="presentation" width="100%" cellpadding="0" cellspacing="0">${puntosHtml}
            </table>
          </td></tr>` : ''}
          <tr><td style="padding:22px 34px 8px">
            <a href="${APP}" style="display:inline-block;background:${AZUL};color:#FFFFFF;text-decoration:none;font-family:${FUENTE};font-weight:700;font-size:16px;line-height:20px;padding:15px 32px;border-radius:999px">${esc(c.cta)}</a>
          </td></tr>
          ${c.posdata ? `<tr><td style="padding:18px 34px 0;font-family:${FUENTE};font-size:14px;line-height:21px;color:#5A6475">${esc(c.posdata)}</td></tr>` : ''}
          <tr><td style="padding:30px 34px 0"><div style="border-top:1px solid #E7ECF3;font-size:0;line-height:0">&nbsp;</div></td></tr>
          <tr><td style="padding:18px 34px 30px;font-family:${FUENTE};font-size:14px;line-height:21px;color:#5A6475">
            ${esc(T('Un abrazo,', 'Cheers,', 'Um abraço,'))}<br/><strong style="color:${TINTA}">${esc(T('El equipo de Mploya', 'The Mploya team', 'A equipe Mploya'))}</strong>
          </td></tr>
        </table>
      </td></tr>
      <tr><td align="center" style="padding:24px 28px 0;font-family:${FUENTE};font-size:12px;line-height:18px;color:#8A93A3">
        ${esc(pie)}<br/>Mploya · Asunción, Paraguay
      </td></tr>
    </table>
  </td></tr>
</table>
</body>
</html>`;

  const texto = [
    c.titulo,
    '',
    c.bajada,
    ...(c.puntos.length ? ['', ...c.puntos.map(([, t]) => `• ${t}`)] : []),
    '',
    `${c.cta}: ${APP}`,
    ...(c.posdata ? ['', c.posdata] : []),
    '',
    '—',
    pie,
    'Mploya · Asunción, Paraguay',
  ].join('\n');

  return { asunto: c.asunto, html, texto };
}

// ═══ handler.ts ═══
// enviar-mails — manda los mails pendientes (bienvenida, recordatorio, premio).
//
// La llama la base cada 15 minutos (migración 073) con la service key. La
// lista de pendientes la arma la base (mails_pendientes) y cada mail enviado se
// marca (marcar_mail_enviado), así nunca sale dos veces.
//
// Lógica pura y testeable: el SMTP y Supabase llegan como dependencias.


export interface Pendiente {
  user_id: string;
  email: string;
  nombre: string | null;
  rol: string | null;
  pais: string | null;
  tipo: string; // 'bienvenida' | 'recordatorio' | 'premio_<id>'
  premio?: string | null;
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
  if (t === 'bienvenida' || t === 'recordatorio') return t;
  if (t.startsWith('premio_')) return 'premio';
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

// ═══ index.ts ═══


// Secretos (los carga Pedro en Supabase → Edge Functions → Secrets):
//   GMAIL_USER          team@mploya.ai
//   GMAIL_APP_PASSWORD  contraseña de aplicación de Google (16 letras)
const url = Deno.env.get('SUPABASE_URL') ?? '';
const gmailUser = (Deno.env.get('GMAIL_USER') ?? 'team@mploya.ai').trim();
const gmailPass = (Deno.env.get('GMAIL_APP_PASSWORD') ?? '').replace(/\s+/g, '');

// Se despliega con "Verify JWT" APAGADO: la autorización la hace la propia
// base (mails_pendientes solo responde a service_role).
Deno.serve((req) =>
  handleEnviarMails(req, {
    smtpConfigurado: gmailPass.length >= 16,
    base: (llave) => {
      const db = createClient(url, llave, { auth: { persistSession: false } });
      return {
        pendientes: async (limite) => {
          const { data, error } = await db.rpc('mails_pendientes', { p_limit: limite });
          if (error) throw new Error(error.message);
          return (Array.isArray(data) ? data : []) as Pendiente[];
        },
        marcar: async (userId, tipo) => {
          const { error } = await db.rpc('marcar_mail_enviado', { p_user: userId, p_tipo: tipo });
          if (error) throw new Error(error.message);
        },
      };
    },
    enviar: async ({ para, asunto, html, texto }) => {
      // Puerto 465 (SSL): el 25 y el 587 suelen estar cerrados en la nube.
      const smtp = new SMTPClient({
        connection: {
          hostname: 'smtp.gmail.com',
          port: 465,
          tls: true,
          auth: { username: gmailUser, password: gmailPass },
        },
      });
      try {
        await smtp.send({
          from: `Mploya <${gmailUser}>`,
          to: para,
          subject: asunto,
          content: texto,
          html,
        });
      } finally {
        await smtp.close();
      }
    },
  })
);
