/// Datos de contacto en textos del freelancer (14/12/2026, Pedro).
///
/// La base ya los tapa al guardar (migración 083, `_ocultar_contacto`). Esto
/// hace lo mismo en el celular para avisar ANTES de mandar, y tiene que
/// coincidir con la función SQL: si cambia una, cambiar la otra y el test
/// `test/ocultar_contacto_test.dart`.
library;

const kTapaMail = '•••••@•••••';
const kTapaTelefono = '•••• ••• •••';
const kTapaEnlace = '••••';

final _mail = RegExp(r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}');
final _enlace = RegExp(
  r'(https?://)?(www\.)?(wa\.me|api\.whatsapp\.com|chat\.whatsapp\.com|whatsapp\.com|t\.me|telegram\.me|instagram\.com|facebook\.com|fb\.com|m\.me|linkedin\.com|tiktok\.com|twitter\.com|x\.com)(/\S*)?',
  caseSensitive: false,
);
final _usuario = RegExp(r'(^|[^A-Za-z0-9.•])@[A-Za-z0-9_.]{3,}');
final _telefono = RegExp(r'\+?\(?\d[\d .()-]{6,}\d');
final _miles = RegExp(r'^\d{1,3}([.,]\d{3})+$');

/// Devuelve el texto con mails, enlaces a redes, @usuarios y teléfonos
/// (8 dígitos o más) tapados. No toca precios con puntos de miles.
String ocultarContacto(String texto) {
  if (texto.isEmpty) return texto;
  var v = texto.replaceAll(_mail, kTapaMail);
  v = v.replaceAll(_enlace, kTapaEnlace);
  v = v.replaceAllMapped(_usuario, (m) => '${m[1]}@•••••');
  v = v.replaceAllMapped(_telefono, (m) {
    final cand = m[0]!;
    final digitos = cand.replaceAll(RegExp(r'\D'), '').length;
    if (digitos < 8 || _miles.hasMatch(cand)) return cand;
    return kTapaTelefono;
  });
  return v;
}

/// Si el texto tiene algo que se va a tapar.
bool tieneDatosDeContacto(String texto) => ocultarContacto(texto) != texto;
