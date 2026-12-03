import { test } from 'node:test';
import assert from 'node:assert/strict';

import { handleEnviarMails, type Deps, type Pendiente } from './handler.ts';
import { armarMail, idiomaDePais } from './plantillas.ts';

const req = (key = 'svc', method = 'POST') =>
  new Request('http://x/enviar-mails', { method, headers: { Authorization: `Bearer ${key}` } });

function deps(lista: Pendiente[], over: Partial<Deps> = {}) {
  const enviados: { para: string; asunto: string }[] = [];
  const marcados: string[] = [];
  const d: Deps = {
    serviceKey: 'svc',
    smtpConfigurado: true,
    pendientes: async () => lista,
    enviar: async (m) => { enviados.push({ para: m.para, asunto: m.asunto }); },
    marcar: async (u, t) => { marcados.push(`${u}:${t}`); },
    ...over,
  };
  return { d, enviados, marcados };
}

const p = (o: Partial<Pendiente> = {}): Pendiente => ({
  user_id: 'u1', email: 'ana@test.com', nombre: 'ana pérez', rol: 'candidato',
  pais: 'PY', tipo: 'bienvenida', ...o,
});

test('rechaza sin la service key', async () => {
  const { d } = deps([p()]);
  assert.equal((await handleEnviarMails(req('otra'), d)).status, 401);
  assert.equal((await handleEnviarMails(req('svc', 'GET'), d)).status, 405);
});

test('acepta un JWT con rol service_role y rechaza uno de usuario', async () => {
  const jwt = (role: string) =>
    `x.${btoa(JSON.stringify({ role })).replace(/=+$/, '')}.y`;
  const { d } = deps([]);
  assert.equal((await handleEnviarMails(req(jwt('service_role')), d)).status, 200);
  assert.equal((await handleEnviarMails(req(jwt('authenticated')), d)).status, 401);
});

test('sin contraseña de Gmail no manda ni marca', async () => {
  const { d, enviados, marcados } = deps([p()], { smtpConfigurado: false });
  const r = await (await handleEnviarMails(req(), d)).json();
  assert.equal(r.motivo, 'smtp_no_configurado');
  assert.equal(enviados.length, 0);
  assert.equal(marcados.length, 0);
});

test('manda y marca cada pendiente', async () => {
  const { d, enviados, marcados } = deps([
    p(),
    p({ user_id: 'u2', email: 'bob@test.com', rol: 'empresa', tipo: 'recordatorio', pais: 'US' }),
    p({ user_id: 'u3', email: 'c@test.com', tipo: 'premio_99', premio: 'boost', pais: 'BR' }),
  ]);
  const r = await (await handleEnviarMails(req(), d)).json();
  assert.equal(r.enviados, 3);
  assert.deepEqual(marcados, ['u1:bienvenida', 'u2:recordatorio', 'u3:premio_99']);
  assert.equal(enviados[0].asunto, 'Te damos la bienvenida a Mploya');
  assert.equal(enviados[1].asunto, 'Your first job post is waiting');
  assert.match(enviados[2].asunto, /prêmio/);
});

test('mail inválido se marca sin enviar', async () => {
  const { d, enviados, marcados } = deps([p({ email: 'nada' })]);
  await handleEnviarMails(req(), d);
  assert.equal(enviados.length, 0);
  assert.deepEqual(marcados, ['u1:bienvenida']);
});

test('si falla el envío no se marca, y un error de login corta la corrida', async () => {
  let n = 0;
  const { d, marcados } = deps([p(), p({ user_id: 'u2' })], {
    enviar: async () => { n++; throw new Error('535 Username and Password not accepted'); },
  });
  const r = await (await handleEnviarMails(req(), d)).json();
  assert.equal(n, 1);
  assert.equal(marcados.length, 0);
  assert.equal(r.errores.length, 1);
});

test('idioma por país y saludo con el primer nombre', () => {
  assert.equal(idiomaDePais('US'), 'en');
  assert.equal(idiomaDePais('br'), 'pt');
  assert.equal(idiomaDePais(null), 'es');
  const m = armarMail({ tipo: 'bienvenida', rol: 'confidencial', nombre: 'martin gomez', pais: 'AR' });
  assert.match(m.html, /¡Hola, Martin!/);
  assert.match(m.texto, /Solo te ve quien te desbloquea/);
  const sinNombre = armarMail({ tipo: 'bienvenida', rol: 'empresa', nombre: 'x@y.com', pais: 'US' });
  assert.match(sinNombre.html, /Hi there!/);
});

test('escapa HTML en el nombre', () => {
  const m = armarMail({ tipo: 'bienvenida', rol: 'candidato', nombre: '<b>Eve', pais: 'PY' });
  assert.ok(!m.html.includes('<b>Eve'));
});
