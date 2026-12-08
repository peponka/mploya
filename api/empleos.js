// mploya.ai/empleos y mploya.ai/empleos/<id>: páginas públicas de vacantes,
// con el formato JobPosting que lee Google para empleos.
import { rpc, esc, pagina, lugar, salario, hace, iniciales, SITIO, APP, paisNombre } from './_comun.js';

const TIPO_EMPLEO = {
  completa: 'FULL_TIME', 'full_time': 'FULL_TIME', 'full-time': 'FULL_TIME', 'tiempo completo': 'FULL_TIME',
  media: 'PART_TIME', 'part_time': 'PART_TIME', 'part-time': 'PART_TIME', 'medio tiempo': 'PART_TIME',
  temporal: 'TEMPORARY', pasantia: 'INTERN', 'pasantía': 'INTERN', freelance: 'CONTRACTOR', contrato: 'CONTRACTOR',
};
const tipoGoogle = (t) => TIPO_EMPLEO[(t || '').toLowerCase().replace(/^jornada\s+/, '')] || 'FULL_TIME';
const tipoTexto = (t) => ({ FULL_TIME: 'Tiempo completo', PART_TIME: 'Medio tiempo', TEMPORARY: 'Temporal', INTERN: 'Pasantía', CONTRACTOR: 'Freelance / contrato' }[tipoGoogle(t)]);

function logoHtml(j, cls = 'logo') {
  return j.logo
    ? `<img class="${cls}" src="${esc(j.logo)}" alt="" loading="lazy" width="52" height="52">`
    : `<span class="${cls}" aria-hidden="true">${iniciales(j.empresa)}</span>`;
}

function jsonLd(j) {
  const ld = {
    '@context': 'https://schema.org/',
    '@type': 'JobPosting',
    title: j.titulo,
    description: `<p>${esc(j.descripcion || j.titulo).replace(/\n+/g, '</p><p>')}</p>`,
    datePosted: j.publicada,
    validThrough: j.vence,
    employmentType: tipoGoogle(j.tipo),
    hiringOrganization: { '@type': 'Organization', name: j.empresa, ...(j.logo ? { logo: j.logo } : {}) },
    identifier: { '@type': 'PropertyValue', name: 'Mploya', value: j.id },
    directApply: true,
    url: `${SITIO}/empleos/${j.id}`,
  };
  const pais = (j.pais || 'PY').toUpperCase();
  if (j.remoto) {
    ld.jobLocationType = 'TELECOMMUTE';
    ld.applicantLocationRequirements = { '@type': 'Country', name: paisNombre(pais) || pais };
  } else {
    ld.jobLocation = { '@type': 'Place', address: { '@type': 'PostalAddress', addressLocality: j.ubicacion || undefined, addressCountry: pais } };
  }
  if (j.salario_min || j.salario_max) {
    const unidad = { hour: 'HOUR', year: 'YEAR', yearly: 'YEAR', week: 'WEEK' }[(j.periodo || '').toLowerCase()] || 'MONTH';
    ld.baseSalary = {
      '@type': 'MonetaryAmount', currency: j.moneda || 'PYG',
      value: { '@type': 'QuantitativeValue', unitText: unidad,
        ...(j.salario_min ? { minValue: Number(j.salario_min) } : {}), ...(j.salario_max ? { maxValue: Number(j.salario_max) } : {}) },
    };
  }
  return ld;
}

function lista(jobs) {
  const items = jobs.map((j) => `
    <a class="item" href="/empleos/${esc(j.id)}">
      ${logoHtml(j)}
      <div style="min-width:0">
        <h2>${esc(j.titulo)}</h2>
        <p>${esc(j.empresa)}${j.verificada ? '<span class="verif">✓ Verificada</span>' : ''} · ${esc(lugar(j))}</p>
        <div class="chips">
          <span class="chip">${esc(tipoTexto(j.tipo))}</span>
          ${j.remoto ? '<span class="chip">Remoto</span>' : ''}
          ${salario(j) ? `<span class="chip ok">${esc(salario(j))}</span>` : ''}
          <span class="chip" style="background:#f2f4f7;color:#5C6B7A">${esc(hace(j.publicada))}</span>
        </div>
      </div>
    </a>`).join('');
  return pagina({
    titulo: 'Empleos en Paraguay — Mploya',
    descripcion: `${jobs.length} vacantes abiertas. Postulate con un video de un minuto y destacá frente a un CV.`,
    canonical: `${SITIO}/empleos`,
    cuerpo: `
      <h1>Empleos</h1>
      <p class="sub">Vacantes abiertas en Mploya. Postulate con un video de un minuto: las empresas te conocen antes de la entrevista.</p>
      <div class="lista">${items || '<div class="vacio">Todavía no hay vacantes abiertas. Volvé pronto.</div>'}</div>
      <section class="aside" aria-label="Para empresas">
        <div><h3>¿Buscás a alguien?</h3><p>Publicá tu vacante gratis y recibí candidatos con video.</p></div>
        <a class="btn" href="${APP}/">Publicar una vacante</a>
      </section>`,
  });
}

function detalle(j) {
  const sal = salario(j);
  const postular = `${APP}/?vacante=${encodeURIComponent(j.id)}`;
  const datos = [
    ['Ubicación', lugar(j)],
    ['Jornada', tipoTexto(j.tipo)],
    j.modalidad && !j.remoto ? ['Modalidad', j.modalidad.charAt(0).toUpperCase() + j.modalidad.slice(1)] : null,
    j.nivel ? ['Nivel', String(j.nivel).charAt(0).toUpperCase() + String(j.nivel).slice(1)] : null,
    sal ? ['Salario', sal] : null,
  ].filter(Boolean);
  const habilidades = Array.isArray(j.habilidades) && j.habilidades.length
    ? `<h2 class="desc-h">Habilidades</h2><div class="chips">${j.habilidades.slice(0, 20).map((h) => `<span class="chip">${esc(h)}</span>`).join('')}</div>` : '';
  return pagina({
    titulo: `${j.titulo} en ${j.empresa} — ${lugar(j)} | Mploya`,
    og: { titulo: `${j.titulo} · ${j.empresa}` },
    descripcion: `${j.empresa} busca ${j.titulo} (${lugar(j)}). ${String(j.descripcion || '').replace(/\s+/g, ' ').slice(0, 130)}`,
    canonical: `${SITIO}/empleos/${j.id}`,
    jsonld: j.activa ? jsonLd(j) : null,
    cuerpo: `
      <div class="crumbs"><a href="/empleos">Empleos</a> / ${esc(j.titulo)}</div>
      ${j.activa ? '' : '<div class="aviso">Esta vacante ya no recibe postulaciones. Mirá otras abiertas.</div>'}
      <article class="card">
        <div class="head">
          ${logoHtml(j)}
          <div>
            <h1>${esc(j.titulo)}</h1>
            <p class="sub" style="margin-top:6px"><span class="empresa">${esc(j.empresa)}</span>${j.verificada ? '<span class="verif">✓ Empresa verificada</span>' : ''}</p>
          </div>
        </div>
        <div class="datos">${datos.map(([k, v]) => `<div class="dato"><span>${esc(k)}</span><b>${esc(v)}</b></div>`).join('')}</div>
        ${j.activa ? `<a class="btn" href="${postular}">Postularme con mi video</a>` : `<a class="btn" href="/empleos">Ver vacantes abiertas</a>`}
        <p class="sub" style="font-size:.9rem;margin-top:10px">${esc(hace(j.publicada))}${j.postulantes ? ` · ${j.postulantes} ${j.postulantes === 1 ? 'postulación' : 'postulaciones'}` : ''}</p>
        ${j.descripcion ? `<h2 class="desc-h">Descripción</h2><div class="desc">${esc(j.descripcion)}</div>` : ''}
        ${habilidades}
      </article>
      <section class="aside" aria-label="Cómo funciona">
        <div><h3>En Mploya te postulás con video</h3><p>Grabás un minuto contando quién sos y la empresa te conoce antes de la entrevista.</p></div>
        <a class="btn" href="${postular}">${j.activa ? 'Postularme' : 'Crear mi perfil'}</a>
      </section>`,
  });
}

export default async function handler(req, res) {
  const id = (req.query?.id || '').toString();
  res.setHeader('Content-Type', 'text/html; charset=utf-8');
  try {
    if (id) {
      if (!/^[0-9a-f-]{36}$/i.test(id)) { res.status(404).send(noEncontrada()); return; }
      const j = await rpc('public_job', { p_id: id });
      if (!j) { res.status(404).send(noEncontrada()); return; }
      res.setHeader('Cache-Control', 'public, s-maxage=600, stale-while-revalidate=3600');
      res.status(200).send(detalle(j));
      return;
    }
    const jobs = await rpc('public_jobs', { p_limit: 200, p_offset: 0 });
    res.setHeader('Cache-Control', 'public, s-maxage=300, stale-while-revalidate=3600');
    res.status(200).send(lista(Array.isArray(jobs) ? jobs : []));
  } catch (e) {
    res.status(503).send(pagina({ titulo: 'Empleos — Mploya', descripcion: 'Vacantes en Mploya', canonical: `${SITIO}/empleos`,
      cuerpo: '<h1>Empleos</h1><div class="vacio" style="margin-top:24px">No pudimos cargar las vacantes en este momento. Probá de nuevo en un minuto.</div>' }));
  }
}

function noEncontrada() {
  return pagina({ titulo: 'Vacante no encontrada — Mploya', descripcion: 'Esta vacante no existe o fue retirada.', canonical: `${SITIO}/empleos`,
    cuerpo: '<h1>Vacante no encontrada</h1><p class="sub">Puede que la hayan cerrado o que el link esté mal.</p><p style="margin-top:22px"><a class="btn" href="/empleos">Ver vacantes abiertas</a></p>' });
}
