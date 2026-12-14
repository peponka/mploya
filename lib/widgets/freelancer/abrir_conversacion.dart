import 'package:flutter/cupertino.dart' hide showCupertinoModalPopup;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../config/features.dart';
import '../../l10n/tr.dart';
import '../../services/freelancer_service.dart';
import '../../services/my_profile_service.dart';
import '../candidato/cand_pagina.dart';
import '../ds/adaptive_sheet.dart';
import '../pagos/comprar_creditos.dart';
import 'freelancer_ui.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Abrir una conversación con un freelancer (14/12/2026, Pedro).
//
// Una empresa o un headhunter usa créditos la primera vez que le escribe a un
// freelancer (2 créditos, configurables en la base). Después siguen hablando
// sin volver a pagar. Si el freelancer escribió primero, no se cobra.
//
// La base lo hace cumplir igual (migración 083: el mensaje se rechaza si no
// hay conversación abierta). Esto es la parte visible: el aviso de créditos
// antes de mandar.
// ─────────────────────────────────────────────────────────────────────────────

final Set<String> _abiertas = <String>{};
String? _uidCache;

bool _esQuienPaga(String? tipo) {
  final t = (tipo ?? '').trim().toLowerCase();
  return t == 'empresa' || t == 'company' || t == 'headhunter';
}

/// Devuelve true si ya se le puede escribir. Si hace falta abrir la
/// conversación, muestra el aviso de créditos y devuelve si se abrió.
///
/// A cualquiera que no sea empresa o headhunter, o si el otro no es
/// freelancer, nunca lo frena.
Future<bool> puedeEscribirleAFreelancer(
  BuildContext context, {
  required String otroId,
  required String? otroTipo,
  String? otroNombre,
  String? servicioId,
}) async {
  if (!esFreelancer(otroTipo)) return true;
  final db = Supabase.instance.client;
  final uid = db.auth.currentUser?.id;
  if (uid == null) return false;
  if (_uidCache != uid) {
    _abiertas.clear();
    _uidCache = uid;
  }
  if (_abiertas.contains(otroId)) return true;

  final yo = perfilPropioEnMemoria() ?? await loadMyProfile();
  if (!_esQuienPaga(yo?['account_type']?.toString())) return true;

  if (await FreelancerService.instance.conversacionAbierta(otroId) ||
      await _elFreelancerEscribioPrimero(otroId, uid)) {
    _abiertas.add(otroId);
    return true;
  }
  if (!context.mounted) return false;

  final abierta = await mostrarAbrirConversacion(
    context,
    freelancerId: otroId,
    nombre: otroNombre,
    servicioId: servicioId,
  );
  if (abierta) _abiertas.add(otroId);
  return abierta;
}

final Map<String, String> _tipos = <String, String>{};

/// Igual que [puedeEscribirleAFreelancer], para pantallas que no siempre
/// saben el tipo de cuenta del otro (Mensajes, respuestas en video). Si
/// quien escribe paga (empresa o headhunter) y el tipo que llega no es
/// freelancer, lo confirma en la base una vez por persona.
Future<bool> puedeEscribirA(
  BuildContext context, {
  required String otroId,
  String? otroTipo,
  String? otroNombre,
}) async {
  var tipo = otroTipo;
  if (!esFreelancer(tipo)) {
    final yo = perfilPropioEnMemoria() ?? await loadMyProfile();
    if (!_esQuienPaga(yo?['account_type']?.toString())) return true;
    tipo = _tipos[otroId];
    if (tipo == null) {
      try {
        final r = await Supabase.instance.client
            .from('accessible_user_profiles')
            .select('account_type')
            .eq('id', otroId)
            .maybeSingle();
        tipo = r?['account_type']?.toString() ?? '';
        _tipos[otroId] = tipo;
      } catch (e) {
        debugPrint('abrir conversación · tipo del otro: $e');
        return true;
      }
    }
  }
  if (!context.mounted) return false;
  return puedeEscribirleAFreelancer(
    context,
    otroId: otroId,
    otroTipo: tipo,
    otroNombre: otroNombre,
  );
}

Future<bool> _elFreelancerEscribioPrimero(String otroId, String uid) async {
  try {
    final filas = await Supabase.instance.client
        .from('messages')
        .select('id')
        .eq('sender_id', otroId)
        .eq('receiver_id', uid)
        .limit(1);
    return (filas as List).isNotEmpty;
  } catch (e) {
    debugPrint('abrir conversación · mensajes previos: $e');
    return false;
  }
}

Future<int?> _miSaldo() async {
  final db = Supabase.instance.client;
  final uid = db.auth.currentUser?.id;
  if (uid == null) return null;
  try {
    final fila = await db
        .from('company_wallets')
        .select('credits_balance')
        .eq('company_id', uid)
        .maybeSingle();
    return (fila?['credits_balance'] as num?)?.toInt() ?? 0;
  } catch (e) {
    debugPrint('abrir conversación · saldo: $e');
    return null;
  }
}

/// El aviso de créditos. Devuelve true si la conversación quedó abierta.
Future<bool> mostrarAbrirConversacion(
  BuildContext context, {
  required String freelancerId,
  String? nombre,
  String? servicioId,
}) async {
  final r = await showCupertinoModalPopup<bool>(
    context: context,
    builder: (_) => _AbrirConversacionSheet(
      freelancerId: freelancerId,
      nombre: nombre,
      servicioId: servicioId,
    ),
  );
  return r == true;
}

class _AbrirConversacionSheet extends StatefulWidget {
  const _AbrirConversacionSheet({
    required this.freelancerId,
    this.nombre,
    this.servicioId,
  });

  final String freelancerId;
  final String? nombre;
  final String? servicioId;

  @override
  State<_AbrirConversacionSheet> createState() =>
      _AbrirConversacionSheetState();
}

class _AbrirConversacionSheetState extends State<_AbrirConversacionSheet> {
  PrecioContactoFreelancer? _precio;
  int? _saldo;
  bool _cargando = true;
  bool _abriendo = false;
  String? _error;
  bool _sinCreditos = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    final precio = await FreelancerService.instance.precioContacto();
    final saldo = await _miSaldo();
    if (!mounted) return;
    setState(() {
      _precio = precio;
      _saldo = saldo;
      _cargando = false;
    });
  }

  Future<void> _abrir() async {
    setState(() {
      _abriendo = true;
      _error = null;
    });
    final r = await FreelancerService.instance.abrirConversacion(
      widget.freelancerId,
      servicioId: widget.servicioId,
    );
    if (!mounted) return;
    setState(() => _abriendo = false);
    switch (r.resultado) {
      case ResultadoContacto.abierta:
      case ResultadoContacto.yaAbierta:
        Navigator.of(context).pop(true);
      case ResultadoContacto.sinCreditos:
        setState(() {
          _sinCreditos = true;
          _saldo = r.saldo ?? _saldo;
          _error = tr('No te alcanzan los créditos: tenés {1} y hacen falta {2}.',
              {'1': r.saldo ?? 0, '2': r.creditos ?? _precio?.creditos ?? 0});
        });
      case ResultadoContacto.noPermitido:
        setState(() => _error =
            tr('Desde tu cuenta no se puede abrir una conversación con freelancers.'));
      case ResultadoContacto.noDisponible:
        setState(() => _error = tr('Este freelancer ya no está disponible.'));
      case ResultadoContacto.error:
        setState(() => _error = tr(
            'No pudimos abrir la conversación. No se descontó ningún crédito. Probá de nuevo en un momento.'));
    }
  }

  String _creditos(int? n) {
    if (n == null) return '—';
    return n == 1 ? tr('1 crédito') : tr('{1} créditos', {'1': n});
  }

  @override
  Widget build(BuildContext context) {
    final nombre = (widget.nombre ?? '').trim().split(RegExp(r'\s+')).first;
    final cobrando = _precio?.cobrando ?? false;
    final abajo = MediaQuery.paddingOf(context).bottom;

    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Container(
          padding: EdgeInsets.fromLTRB(22, 12, 22, 18 + abajo),
          decoration: const BoxDecoration(
            color: Color(0xFFFFFFFF),
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: DefaultTextStyle(
            style: const TextStyle(
              color: cpInk,
              fontSize: 15,
              height: 1.45,
              decoration: TextDecoration.none,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 5,
                    decoration: BoxDecoration(
                      color: const Color(0xFFD6DAE1),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Align(
                  alignment: Alignment.centerLeft,
                  child: cpIcono('💬', fondo: flVioletaClaro),
                ),
                const SizedBox(height: 14),
                Text(
                  nombre.isEmpty
                      ? tr('Abrir una conversación')
                      : tr('Abrir una conversación con {1}', {'1': nombre}),
                  style: const TextStyle(
                    fontFamily: 'Titulos',
                    fontSize: 23,
                    height: 1.15,
                    color: cpInk,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  tr('Escribirle a un freelancer por primera vez usa créditos. Después pueden seguir hablando sin volver a pagar.'),
                  style: const TextStyle(fontSize: 14, color: cpTexto2),
                ),
                const SizedBox(height: 16),
                if (_cargando)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: CupertinoActivityIndicator(),
                  )
                else ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 4),
                    decoration: BoxDecoration(
                      color: cpFondo,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      children: [
                        _fila(tr('Abrir la conversación'),
                            _creditos(_precio?.creditos),
                            fuerte: true),
                        Container(height: 1, color: flLinea),
                        _fila(tr('Tu saldo'), _creditos(_saldo)),
                      ],
                    ),
                  ),
                  if (!cobrando) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF4D6),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        tr('Los cobros todavía no están activos. Por ahora abrís la conversación sin gastar créditos.'),
                        style: const TextStyle(
                            fontSize: 13, color: Color(0xFF7A4B00)),
                      ),
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      style: const TextStyle(
                          fontSize: 13.5, color: Color(0xFFB42318)),
                    ),
                  ],
                  const SizedBox(height: 18),
                  cpPildora(
                    tr('Abrir conversación'),
                    _sinCreditos ? null : _abrir,
                    lleno: true,
                    cargando: _abriendo,
                  ),
                  if (cobrando && kPagosActivos) ...[
                    const SizedBox(height: 10),
                    cpPildora(tr('Comprar créditos'), () async {
                      await mostrarComprarCreditos(context);
                      if (!mounted) return;
                      setState(() {
                        _sinCreditos = false;
                        _error = null;
                      });
                      await _cargar();
                    }),
                  ],
                  const SizedBox(height: 6),
                  CupertinoButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    child: Text(
                      tr('Ahora no'),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: cpTexto2,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _fila(String a, String b, {bool fuerte = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Text(a,
                  style: const TextStyle(fontSize: 14.5, color: cpTexto2)),
            ),
            Text(
              b,
              style: TextStyle(
                fontSize: fuerte ? 16 : 14.5,
                fontWeight: fuerte ? FontWeight.w800 : FontWeight.w600,
                color: cpInk,
              ),
            ),
          ],
        ),
      );
}
