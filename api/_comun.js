// Piezas compartidas de las páginas públicas de vacantes (mploya.ai/empleos).
// La anon key es pública por diseño: estas páginas solo leen public_jobs /
// public_job, que devuelven datos de vacantes activas y nada personal.

export const SUPABASE_URL = 'https://qclipzefqndcefwwixdy.supabase.co';
export const ANON = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InFjbGlwemVmcW5kY2Vmd3dpeGR5Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzQ2MzQ1MjYsImV4cCI6MjA5MDIxMDUyNn0.Pl6xdBAHP0yuSq91Dpv1SamSFkn4lTVsLOcu2EKdwkM';
export const SITIO = 'https://mploya.ai';
export const APP = 'https://app.mploya.ai';

export async function rpc(fn, body) {
  const r = await fetch(`${SUPABASE_URL}/rest/v1/rpc/${fn}`, {
    method: 'POST',
    headers: { apikey: ANON, Authorization: `Bearer ${ANON}`, 'Content-Type': 'application/json' },
    body: JSON.stringify(body ?? {}),
  });
  if (!r.ok) throw new Error(`rpc ${fn}: ${r.status}`);
  return r.json();
}

export const esc = (s) =>
  String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));

const PAISES = { PY: 'Paraguay', AR: 'Argentina', UY: 'Uruguay', BR: 'Brasil', CL: 'Chile', BO: 'Bolivia', US: 'Estados Unidos', ES: 'España', MX: 'México', CO: 'Colombia', PE: 'Perú' };
export const paisNombre = (c) => PAISES[(c || '').toUpperCase()] || null;

export function lugar(j) {
  if (j.remoto) return 'Remoto';
  return [j.ubicacion, paisNombre(j.pais)].filter(Boolean).join(', ') || 'Paraguay';
}

export function salario(j) {
  if (!j.salario_min && !j.salario_max) return null;
  const f = (n) => new Intl.NumberFormat('es-PY').format(Number(n));
  const rango = [j.salario_min, j.salario_max].filter(Boolean).map(f).join(' – ');
  const per = { month: 'por mes', monthly: 'por mes', mes: 'por mes', hour: 'por hora', year: 'por año', yearly: 'por año' }[(j.periodo || '').toLowerCase()] || '';
  return `${j.moneda || ''} ${rango} ${per}`.replace(/\s+/g, ' ').trim();
}

export function hace(iso) {
  const d = Math.floor((Date.now() - new Date(iso).getTime()) / 86400000);
  if (d <= 0) return 'Publicada hoy';
  if (d === 1) return 'Publicada ayer';
  if (d < 30) return `Publicada hace ${d} días`;
  return `Publicada el ${new Date(iso).toLocaleDateString('es-PY', { day: 'numeric', month: 'long' })}`;
}

export const LOGO_SVG = `<svg width="30" height="30" viewBox="0 0 32 32" aria-hidden="true"><defs><linearGradient id="lg" x1="0" y1="0" x2="32" y2="32" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#1F5ED9"/><stop offset="1" stop-color="#65CDF3"/></linearGradient></defs><rect width="32" height="32" rx="8" fill="url(#lg)"/><path fill="#fff" d="M20.68,7.2c-1.82,0-3.48,0.74-4.68,1.95c-1.2-1.2-2.86-1.95-4.68-1.95c-3.65,0-6.62,2.97-6.62,6.62v10.56c0,0.24,0.19,0.43,0.43,0.43h3c0.24,0,0.43-0.19,0.43-0.43V13.81c0-1.630,1.44-2.94,3.11-2.72c1.38,0.18,2.38,1.42,2.38,2.82v6.33c0,0.24,0.19,0.43,0.43,0.43h3c0.24,0,0.43-0.19,0.43-0.43v-6.42c0-1.63,1.43-2.94,3.11-2.72c1.39,0.18,2.39,1.42,2.39,2.82v2.55c0,0.16,0.08,0.3,0.22,0.38l3,1.74c0.29,0.17,0.65-0.04,0.65-0.38v-4.38C27.3,10.16,24.34,7.2,20.68,7.2z"/><path fill="#fff" d="M27.07,21.04l-4.6-2.65c-0.32-0.18-0.71,0.05-0.71,0.41v5.31c0,0.37,0.4,0.59,0.71,0.41l4.6-2.65C27.38,21.68,27.38,21.22,27.07,21.04z"/></svg>`;

export function pagina({ titulo, descripcion, canonical, jsonld, cuerpo, og }) {
  return `<!doctype html>
<html lang="es">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>${esc(titulo)}</title>
<meta name="description" content="${esc(descripcion)}">
<link rel="canonical" href="${esc(canonical)}">
<meta name="theme-color" content="#1F5ED9">
<meta property="og:type" content="website">
<meta property="og:site_name" content="Mploya">
<meta property="og:title" content="${esc(og?.titulo || titulo)}">
<meta property="og:description" content="${esc(descripcion)}">
<meta property="og:url" content="${esc(canonical)}">
<meta property="og:image" content="${SITIO}/img/vacante-video.jpg">
<meta name="twitter:card" content="summary_large_image">
<link rel="icon" href="/favicon.svg" type="image/svg+xml">
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link href="https://fonts.googleapis.com/css2?family=DM+Sans:opsz,wght@9..40,400;9..40,500;9..40,600;9..40,700;9..40,800&display=swap" rel="stylesheet">
${jsonld ? `<script type="application/ld+json">${JSON.stringify(jsonld).replace(/</g, '\\u003c')}</script>` : ''}
<style>
:root{--blue:#1F5ED9;--blue2:#184db6;--sky:#65CDF3;--ink:#0D1A32;--text:#122032;--soft:#5C6B7A;--line:#E1E8EE;--wash:#EFF6FE;--paper:#FAFCFE;--ok:#0f9d6b}
*{box-sizing:border-box}
body{margin:0;font-family:"DM Sans",system-ui,sans-serif;color:var(--text);background:var(--paper);line-height:1.6;-webkit-font-smoothing:antialiased}
a{color:var(--blue)}
:focus-visible{outline:3px solid var(--sky);outline-offset:3px;border-radius:6px}
.top{border-bottom:1px solid var(--line);background:#fff;position:sticky;top:0;z-index:5}
.top .in{max-width:880px;margin:0 auto;padding:0 22px;height:62px;display:flex;align-items:center;justify-content:space-between;gap:12px}
.brand{display:flex;align-items:center;gap:10px;text-decoration:none;color:var(--ink);font-weight:800;font-size:1.2rem;letter-spacing:-.03em}
.brand span{color:var(--blue)}
.top nav{display:flex;align-items:center;gap:16px;font-size:.95rem}
.top nav a{text-decoration:none;color:var(--soft);font-weight:600}
.top nav a.cta{color:#fff;background:var(--blue);padding:9px 16px;border-radius:999px}
main{max-width:880px;margin:0 auto;padding:40px 22px 90px}
h1{margin:0;color:var(--ink);font-size:clamp(1.8rem,4vw,2.5rem);line-height:1.12;letter-spacing:-.02em}
.sub{margin:10px 0 0;color:var(--soft);font-size:1.05rem}
.lista{display:grid;gap:12px;margin-top:28px}
.item{display:flex;gap:16px;align-items:flex-start;background:#fff;border:1px solid var(--line);border-radius:18px;padding:18px 20px;text-decoration:none;color:inherit;transition:border-color .15s,box-shadow .15s}
.item:hover{border-color:var(--blue);box-shadow:0 6px 22px rgba(31,94,217,.10)}
.logo{width:52px;height:52px;border-radius:14px;background:var(--wash);flex:none;object-fit:cover;display:grid;place-items:center;font-weight:800;color:var(--blue);font-size:1.1rem}
.item h2{margin:0;font-size:1.1rem;color:var(--ink);line-height:1.3}
.item p{margin:3px 0 0;color:var(--soft);font-size:.95rem}
.chips{display:flex;flex-wrap:wrap;gap:6px;margin-top:10px}
.chip{font-size:.8rem;font-weight:600;padding:3px 10px;border-radius:999px;background:var(--wash);color:var(--blue2)}
.chip.ok{background:#e6f6ef;color:var(--ok)}
.card{background:#fff;border:1px solid var(--line);border-radius:22px;padding:28px}
.head{display:flex;gap:18px;align-items:center}
.head .logo{width:68px;height:68px;border-radius:18px;font-size:1.4rem}
.empresa{font-weight:700;color:var(--ink)}
.verif{display:inline-flex;align-items:center;gap:4px;color:var(--ok);font-size:.85rem;font-weight:700;margin-left:6px}
.datos{display:grid;grid-template-columns:repeat(auto-fit,minmax(170px,1fr));gap:12px;margin:24px 0}
.dato{background:var(--paper);border:1px solid var(--line);border-radius:14px;padding:12px 14px}
.dato b{display:block;color:var(--ink);font-size:.98rem}
.dato span{color:var(--soft);font-size:.82rem}
.desc{white-space:pre-line;font-size:1.02rem;color:var(--text)}
.desc-h{margin:26px 0 8px;color:var(--ink);font-size:1.15rem}
.btn{display:inline-flex;align-items:center;justify-content:center;gap:8px;background:var(--blue);color:#fff;text-decoration:none;font-weight:700;padding:15px 26px;border-radius:999px;font-size:1.02rem}
.btn:hover{background:var(--blue2)}
.btn.sec{background:#fff;color:var(--blue);border:1.5px solid var(--blue)}
.aside{margin-top:22px;background:linear-gradient(135deg,#1F5ED9,#3c86ea);color:#fff;border-radius:22px;padding:26px 28px;display:flex;gap:18px;align-items:center;justify-content:space-between;flex-wrap:wrap}
.aside h3{margin:0 0 4px;font-size:1.2rem}
.aside p{margin:0;opacity:.88}
.aside .btn{background:#fff;color:var(--blue)}
.vacio{background:#fff;border:1px dashed var(--line);border-radius:18px;padding:40px 24px;text-align:center;color:var(--soft)}
.crumbs{font-size:.9rem;color:var(--soft);margin-bottom:18px}
.crumbs a{color:var(--soft);text-decoration:none}
.aviso{background:#fdf4e3;color:#8a5a0a;border-radius:14px;padding:12px 16px;margin-bottom:18px;font-weight:600}
footer{border-top:1px solid var(--line);color:var(--soft);font-size:.9rem}
footer .in{max-width:880px;margin:0 auto;padding:24px 22px 40px;display:flex;flex-wrap:wrap;gap:10px 22px;justify-content:space-between}
footer nav{display:flex;gap:18px}
footer a{text-decoration:none;color:var(--soft)}
@media (max-width:560px){.top nav a:not(.cta){display:none}.card{padding:20px}.item{padding:16px}.head .logo{width:56px;height:56px}}
</style>
</head>
<body>
<header class="top"><div class="in">
  <a class="brand" href="/" aria-label="Mploya, inicio">${LOGO_SVG}<b>mploya<span>.ai</span></b></a>
  <nav aria-label="Principal"><a href="/empleos">Empleos</a><a href="/">Para empresas</a><a class="cta" href="${APP}/">Entrar</a></nav>
</div></header>
<main>${cuerpo}</main>
<footer><div class="in">
  <span>© ${new Date().getFullYear()} Mploya. Asunción, Paraguay.</span>
  <nav aria-label="Pie"><a href="/empleos">Empleos</a><a href="/terms">Términos</a><a href="/privacy">Privacidad</a></nav>
</div></footer>
</body>
</html>`;
}

export function iniciales(s) {
  return esc(String(s || 'M').trim().split(/\s+/).map((w) => w[0]).slice(0, 2).join('').toUpperCase());
}
