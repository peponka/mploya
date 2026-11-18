// Idiomas de mploya.ai: español, portugués e inglés.
// Automático según el navegador; si la persona elige uno, se recuerda.
// Cada página define window.MPLOYA_I18N = { en: {...}, pt: {...} } con el
// texto en español como clave. Si falta una clave se muestra el español.
(function () {
  var LANGS = ['es', 'pt', 'en'], KEY = 'mploya_lang';
  var dict = window.MPLOYA_I18N || {};
  function saved() { try { return localStorage.getItem(KEY); } catch (e) { return null; } }
  function detect() {
    var q = new URLSearchParams(location.search).get('lang');
    if (LANGS.indexOf(q) >= 0) { try { localStorage.setItem(KEY, q); } catch (e) {} return q; }
    var s = saved();
    if (LANGS.indexOf(s) >= 0) return s;
    var n = (navigator.language || 'en').slice(0, 2).toLowerCase();
    return LANGS.indexOf(n) >= 0 ? n : 'en';
  }
  var lang = detect();
  function t(es, vars) {
    var out = (dict[lang] && dict[lang][es]) || es;
    if (vars) for (var k in vars) out = out.replace('{' + k + '}', vars[k]);
    return out;
  }
  function apply() {
    document.documentElement.lang = lang;
    document.querySelectorAll('[data-i18n]').forEach(function (el) {
      if (el._es === undefined) el._es = el.innerHTML;
      el.innerHTML = t(el._es);
    });
    document.querySelectorAll('[data-lang]').forEach(function (el) {
      el.hidden = el.getAttribute('data-lang') !== lang;
    });
    var title = document.querySelector('title');
    if (title) { if (title._es === undefined) title._es = title.textContent; title.textContent = t(title._es); }
    var desc = document.querySelector('meta[name="description"]');
    if (desc) { if (desc._es === undefined) desc._es = desc.content; desc.content = t(desc._es); }
    document.querySelectorAll('.lang button').forEach(function (b) {
      b.setAttribute('aria-pressed', b.value === lang ? 'true' : 'false');
    });
    document.documentElement.classList.remove('i18n-wait');
    document.dispatchEvent(new CustomEvent('mploya:lang', { detail: lang }));
  }
  document.addEventListener('click', function (e) {
    var b = e.target.closest && e.target.closest('.lang button');
    if (!b || LANGS.indexOf(b.value) < 0) return;
    lang = b.value;
    try { localStorage.setItem(KEY, lang); } catch (err) {}
    apply();
  });
  window.Mploya = { t: t, lang: function () { return lang; } };
  apply();
})();
