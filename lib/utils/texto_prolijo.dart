/// Ordena un texto escrito por el usuario sólo para mostrarlo (6/12/2026).
/// No cambia lo guardado en la base.
///
/// - Saca espacios de más y el espacio antes de una coma o punto
///   ("san jose ,usa" → "san jose, usa").
/// - Pone en mayúscula la primera letra ("ing lever senior" → "Ing lever senior").
/// - Con [cadaPalabra], también la primera letra de cada palabra (para
///   lugares: "san jose, usa" → "San Jose, Usa"; las siglas cortas como
///   "usa" o "caba" quedan en mayúscula: "USA", "CABA").
String prolijo(String? texto, {bool cadaPalabra = false}) {
  var t = (texto ?? '').trim();
  if (t.isEmpty) return t;
  t = t.replaceAll(RegExp(r'[ \t]+'), ' ');
  t = t.replaceAllMapped(RegExp(r' +([,.;:])'), (m) => m[1]!);
  t = t.replaceAllMapped(RegExp(r'([,;])(?=[^\s\d])'), (m) => '${m[1]} ');
  if (cadaPalabra) {
    t = t.split(' ').map(_palabraLugar).join(' ');
  } else {
    t = t[0].toUpperCase() + t.substring(1);
  }
  // Siglas de puestos y herramientas (8/12/2026): "cfo" → "CFO", no "Cfo".
  t = t.replaceAllMapped(RegExp(r'[A-Za-z0-9ÁÉÍÓÚáéíóúÑñ.]+'), (m) {
    final w = m[0]!;
    final clave = w.replaceAll('.', '').toLowerCase();
    if (clave == 'ios') return 'iOS';
    if (_siglasPuesto.contains(clave) && (w == w.toLowerCase() ||
        w == w[0].toUpperCase() + w.substring(1).toLowerCase())) {
      return w.toUpperCase();
    }
    return w;
  });
  return t;
}

/// Siglas que la gente escribe en minúscula en el puesto. Sin palabras
/// comunes del castellano (por eso no está "ti").
const _siglasPuesto = {
  'ceo', 'cfo', 'cto', 'coo', 'cmo', 'cio', 'cpo', 'cso', 'chro', 'vp',
  'rrhh', 'hr', 'qa', 'ux', 'ui', 'it', 'seo', 'sem', 'sap', 'erp', 'crm',
  'bi', 'pm', 'pmo', 'sql', 'aws', 'api', 'saas', 'kpi', 'hse', 'sst', 'b2b',
  'b2c', 'php', 'css', 'html', 'ai', 'ia', 'ml', 'nlp', 'gcp', 'sre', 'dba',
};

const _siglas = {'usa', 'eeuu', 'caba', 'uk', 'ee.uu.', 'gba'};

String _palabraLugar(String p) {
  if (p.isEmpty) return p;
  final limpia = p.replaceAll(RegExp(r'[,.;:]'), '').toLowerCase();
  if (_siglas.contains(limpia)) {
    return p.toUpperCase();
  }
  // Sólo se toca si estaba todo en minúscula: "La Plata" o "McAllen" quedan igual.
  if (p != p.toLowerCase()) return p;
  const chicas = {'de', 'del', 'la', 'las', 'los', 'y', 'el'};
  if (chicas.contains(limpia)) return p;
  return p[0].toUpperCase() + p.substring(1);
}
