import { createClient } from 'npm:@supabase/supabase-js@2';
import { SMTPClient } from 'https://deno.land/x/denomailer@1.6.0/mod.ts';

import { handleEnviarMails, type Pendiente } from './handler.ts';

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
