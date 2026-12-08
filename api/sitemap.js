// mploya.ai/sitemap.xml — páginas fijas + cada vacante abierta.
import { rpc, SITIO } from './_comun.js';

export default async function handler(req, res) {
  let jobs = [];
  try { jobs = await rpc('public_jobs', { p_limit: 500, p_offset: 0 }); } catch { /* sitemap mínimo */ }
  const fijas = ['/', '/empleos', '/terms', '/privacy'];
  const url = (loc, lastmod, freq, pri) =>
    `<url><loc>${SITIO}${loc}</loc>${lastmod ? `<lastmod>${lastmod.slice(0, 10)}</lastmod>` : ''}<changefreq>${freq}</changefreq><priority>${pri}</priority></url>`;
  const xml = `<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
${fijas.map((p) => url(p, null, p === '/empleos' ? 'daily' : 'weekly', p === '/' ? '1.0' : '0.8')).join('\n')}
${(Array.isArray(jobs) ? jobs : []).map((j) => url(`/empleos/${j.id}`, j.actualizada, 'daily', '0.7')).join('\n')}
</urlset>`;
  res.setHeader('Content-Type', 'application/xml; charset=utf-8');
  res.setHeader('Cache-Control', 'public, s-maxage=1800');
  res.status(200).send(xml);
}
