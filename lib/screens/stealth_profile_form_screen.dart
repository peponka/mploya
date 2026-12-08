import 'package:flutter/cupertino.dart';
import '../widgets/candidato/cand_pagina.dart';
// Material widgets (SliverAppBar, Colors, Icons) have no Cupertino equivalent
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../theme/app_theme.dart';
import '../widgets/spring_interaction.dart';
import '../screens/onboarding_pitch_screen.dart';
import '../services/my_profile_service.dart';
import '../l10n/tr.dart';

class StealthProfileFormScreen extends StatefulWidget {
  const StealthProfileFormScreen({super.key, this.editando = false});

  /// Abierto desde "Editar perfil": se precargan los datos actuales y, al
  /// guardar, se vuelve al perfil. Antes el formulario venía vacío y al
  /// guardar pisaba el nombre con "Talento Oculto" y mandaba a grabar el
  /// video de nuevo.
  final bool editando;

  @override
  State<StealthProfileFormScreen> createState() => _StealthProfileFormScreenState();
}

class _StealthProfileFormScreenState extends State<StealthProfileFormScreen> {
  final _seudonimoController = TextEditingController();
  final _titularController = TextEditingController();
  final _empresaController = TextEditingController();
  final _hashtagsController = TextEditingController();
  // ── Nuevos campos ──
  final _experienciaController = TextEditingController();
  final _salarioController = TextEditingController();
  final _disponibilidadController = TextEditingController();
  final _logrosController = TextEditingController();
  final _ubicacionController = TextEditingController();
  final _modalidadController = TextEditingController();
  final _idiomasController = TextEditingController();

  bool _isLoading = false;

  // Modalidad seleccionada
  int _modalidadIndex = 0;
  final _modalidades = ['Remoto', 'Híbrido', 'Presencial', 'Relocation OK'];

  @override
  void initState() {
    super.initState();
    if (widget.editando) _precargar();
  }

  Future<void> _precargar() async {
    try {
      final row = await loadMyProfile();
      if (row == null || !mounted) return;
      final nombre = row['name']?.toString() ?? '';
      if (nombre != 'Talento Oculto') _seudonimoController.text = nombre;
      final titular = row['headline']?.toString() ?? '';
      if (titular != 'Directivo Stealth') _titularController.text = titular;
      _empresaController.text = row['company']?.toString() ?? '';
      final tags = row['tags'];
      if (tags is List) _hashtagsController.text = tags.join(', ');
      // El "about" lo arma este mismo formulario, línea por línea.
      final lineas = (row['about']?.toString() ?? '').split('\n');
      var enLogros = false;
      final logros = <String>[];
      String despuesDe(String l, String marca) =>
          l.substring(l.indexOf(marca) + marca.length).trim();
      for (final l in lineas) {
        if (enLogros) {
          if (l.trim().isNotEmpty) logros.add(l);
          continue;
        }
        if (l.startsWith('📊')) {
          _experienciaController.text =
              l.replaceAll(RegExp(r'[^0-9]'), '');
        } else if (l.contains('Expectativa salarial:')) {
          _salarioController.text = despuesDe(l, 'Expectativa salarial:');
        } else if (l.contains('Modalidad:')) {
          final i = _modalidades.indexOf(despuesDe(l, 'Modalidad:'));
          if (i >= 0) _modalidadIndex = i;
        } else if (l.contains('Zona:')) {
          _ubicacionController.text = despuesDe(l, 'Zona:');
        } else if (l.contains('Idiomas:')) {
          _idiomasController.text = despuesDe(l, 'Idiomas:');
        } else if (l.contains('Logros destacados:')) {
          enLogros = true;
        }
      }
      _logrosController.text = logros.join('\n');
      setState(() {});
    } catch (e) {
      debugPrint('stealth precarga: $e');
    }
  }

  Future<void> _saveTrailer() async {
    setState(() => _isLoading = true);
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user != null) {
        final seudonimo = _seudonimoController.text.trim();
        final titular = _titularController.text.trim();
        final empresa = _empresaController.text.trim();
        final experiencia = _experienciaController.text.trim();
        final salario = _salarioController.text.trim();
        final logros = _logrosController.text.trim();
        final ubicacion = _ubicacionController.text.trim();
        final idiomas = _idiomasController.text.trim();
        
        final rawTags = _hashtagsController.text;
        final tagsList = rawTags
            .split(',')
            .map((e) => e.trim().replaceAll('#', '').toLowerCase())
            .where((e) => e.isNotEmpty)
            .toList();

        // Construir el "about" confidencial con toda la info extra
        final aboutParts = <String>[];
        if (experiencia.isNotEmpty) aboutParts.add('📊 $experiencia años de experiencia');
        if (salario.isNotEmpty) aboutParts.add('💰 Expectativa salarial: $salario');
        aboutParts.add('🏠 Modalidad: ${_modalidades[_modalidadIndex]}');
        if (ubicacion.isNotEmpty) aboutParts.add('📍 Zona: $ubicacion');
        if (idiomas.isNotEmpty) aboutParts.add('🌐 Idiomas: $idiomas');
        if (logros.isNotEmpty) aboutParts.add('\n🏆 Logros destacados:\n$logros');

        await updateMyConfidentialProfile(
          name: seudonimo.isEmpty ? 'Talento Oculto' : seudonimo,
          company: empresa,
          updateCompany: true,
          headline: titular.isEmpty ? 'Directivo Stealth' : titular,
          tags: tagsList.isNotEmpty ? tagsList : null,
          updateTags: true,
          about: aboutParts.join('\n'),
          completeOnboarding: true,
        );

        if (!mounted) return;
        if (widget.editando) {
          Navigator.of(context).pop();
          return;
        }
        Navigator.of(context).pushReplacement(
          CupertinoPageRoute(builder: (_) => const OnboardingPitchScreen(isCompany: false)),
        );
      }
    } catch (e) {
      debugPrint('Error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _seudonimoController.dispose();
    _titularController.dispose();
    _empresaController.dispose();
    _hashtagsController.dispose();
    _experienciaController.dispose();
    _salarioController.dispose();
    _disponibilidadController.dispose();
    _logrosController.dispose();
    _ubicacionController.dispose();
    _modalidadController.dispose();
    _idiomasController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Rediseño 27/11/2026 (boceto 69 · "Confidencial · Activar modo"): bloque
    // negro de identidad anónima, campos blancos y botón verde con sombra dura.
    // Los campos y lo que se guarda son los mismos de antes.
    const ink = Color(0xFF0B1220);
    return CupertinoPageScaffold(
      backgroundColor: cpFondo,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          cpBarraInterna(
            context,
            widget.editando ? tr('Editar perfil') : tr('Modo confidencial'),
          ),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: SafeArea(
                top: false,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                            decoration: BoxDecoration(
                              color: ink,
                              borderRadius: BorderRadius.circular(22),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('🕶️', style: TextStyle(fontSize: 22)),
                                const SizedBox(height: 10),
                                Text(
                                  tr('Identidad anónima'),
                                  style: const TextStyle(
                                    fontFamily: 'Titulos',
                                    fontSize: 26,
                                    height: 1.05,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  tr('Tu empleador actual no te ve. Elegís a quién mostrarte.'),
                                  style: TextStyle(
                                    fontSize: 14,
                                    height: 1.4,
                                    color: Colors.white.withValues(alpha: 0.78),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 22),
                          _seccion(tr('Cómo te ven')),
                          _buildField(
                            controller: _seudonimoController,
                            label: tr('Seudónimo o nombre real'),
                            placeholder: tr('Ej: Martín (o un alias creativo)'),
                          ),
                          _buildField(
                            controller: _titularController,
                            label: tr('Titular anónimo (tu puesto objetivo)'),
                            placeholder: tr('Ej: VP Engineering, CTO Fintech'),
                          ),
                          _buildField(
                            controller: _empresaController,
                            label: tr('Empresa de referencia (opcional)'),
                            placeholder: tr('Ej: Ex-Mercado Libre / Actual Globant'),
                          ),
                          _seccion(tr('Trayectoria')),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: _buildField(
                                  controller: _experienciaController,
                                  label: tr('Años de experiencia'),
                                  placeholder: tr('Ej: 12'),
                                  keyboardType: TextInputType.number,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _buildField(
                                  controller: _salarioController,
                                  label: tr('Expectativa (USD/año)'),
                                  placeholder: tr('Ej: 80K-120K'),
                                ),
                              ),
                            ],
                          ),
                          _buildField(
                            controller: _logrosController,
                            label: tr('Logros clave'),
                            placeholder: tr('Ej: Escalé equipo de 5 a 80 devs, Exit de USD 20M'),
                            maxLines: 3,
                          ),
                          _buildField(
                            controller: _idiomasController,
                            label: tr('Idiomas'),
                            placeholder: tr('Ej: Español nativo, inglés avanzado, portugués'),
                          ),
                          _seccion(tr('Preferencias laborales')),
                          Text(
                            tr('Modalidad preferida'),
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: ink,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (var i = 0; i < _modalidades.length; i++)
                                cpFiltro(
                                  tr(_modalidades[i]),
                                  _modalidadIndex == i,
                                  () => setState(() => _modalidadIndex = i),
                                ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          _buildField(
                            controller: _ubicacionController,
                            label: tr('Zona / Ciudad (para matches locales)'),
                            placeholder: tr('Ej: Buenos Aires, Miami, Remote LatAm'),
                          ),
                          _buildField(
                            controller: _hashtagsController,
                            label: tr('Habilidades y palabras clave (separadas por coma)'),
                            placeholder: tr('Ej: leadership, fintech, agile, python, aws'),
                          ),
                          const SizedBox(height: 14),
                          SpringInteraction(
                            onTap: () {
                              if (!_isLoading) _saveTrailer();
                            },
                            child: Container(
                              height: 56,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: const Color(0xFF7FE0B6),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: ink, width: 1.5),
                                boxShadow: const [
                                  BoxShadow(color: Color(0x1A0B1220), blurRadius: 16, offset: Offset(0, 6)),
                                ],
                              ),
                              child: _isLoading
                                  ? const CupertinoActivityIndicator(color: ink)
                                  : Text(
                                      widget.editando
                                          ? tr('Guardar cambios')
                                          : tr('Activar modo confidencial →'),
                                      style: const TextStyle(
                                        color: ink,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            tr('Tu nombre, tu foto y tu empresa actual quedan ocultos hasta que una empresa te desbloquea.'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 12.5,
                              height: 1.4,
                              color: MployaTheme.lightSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _seccion(String titulo) => Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 10),
        child: Text(
          titulo,
          style: const TextStyle(
            fontFamily: 'Titulos',
            fontSize: 19,
            fontWeight: FontWeight.w700,
            color: Color(0xFF0B1220),
          ),
        ),
      );

  Widget _buildField({
    required TextEditingController controller,
    required String label,
    required String placeholder,
    int maxLines = 1,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: Color(0xFF0B1220),
              fontWeight: FontWeight.w700,
              fontSize: 13.5,
            ),
          ),
          const SizedBox(height: 6),
          CupertinoTextField(
            controller: controller,
            placeholder: placeholder,
            placeholderStyle:
                const TextStyle(color: MployaTheme.lightTertiary, fontSize: 14),
            style: const TextStyle(color: Color(0xFF0B1220), fontSize: 15),
            maxLines: maxLines,
            keyboardType: keyboardType,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFDCE0E6)),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          ),
        ],
      ),
    );
  }
}
