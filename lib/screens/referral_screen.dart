import 'package:flutter/cupertino.dart';
import '../widgets/candidato/cand_pagina.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../theme/app_theme.dart';
import '../services/referral_service.dart';
import '../l10n/tr.dart';

class ReferralScreen extends StatefulWidget {
  const ReferralScreen({super.key});
  @override
  State<ReferralScreen> createState() => _ReferralScreenState();
}

class _ReferralScreenState extends State<ReferralScreen> {
  String? _code;
  int _count = 0;
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    final code = await ReferralService.instance.getMyCode();
    final count = await ReferralService.instance.myReferralCount();
    if (mounted) setState(() { _code = code; _count = count; _loading = false; });
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(backgroundColor: cpFondo, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [cpBarraInterna(context, tr('Invitar amigos')), Expanded(child: MediaQuery.removePadding(context: context, removeTop: true, child: _loading ? const Center(child: CupertinoActivityIndicator(radius: 16))
          : SafeArea(child: Padding(padding: const EdgeInsets.all(20), child: Column(children: [
              // Header
              Container(padding: const EdgeInsets.all(24), decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFF1F5ED9), Color(0xFF185FA5)]),
                borderRadius: BorderRadius.circular(MployaTheme.radiusLG),
                boxShadow: [BoxShadow(color: MployaTheme.brandAccent.withValues(alpha: 0.3), blurRadius: 20, offset: const Offset(0, 8))]),
                child: Column(children: [
                  const Icon(CupertinoIcons.gift_fill, color: Colors.white, size: 48),
                  const SizedBox(height: 16),
                  Text(tr('Invitá y ganá'), style: TextStyle(
      fontFamily: 'Tinos',fontSize: 24, fontWeight: FontWeight.w400, color: Colors.white)),
                  const SizedBox(height: 4),
                  Text(tr('Cada amigo que se registre te da un boost de visibilidad'), style: TextStyle(fontSize: 14, color: Colors.white70), textAlign: TextAlign.center),
                  const SizedBox(height: 20),
                  Container(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10), decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(12)),
                    child: Text(tr('{1} invitaciones exitosas', {'1': _count}), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white))),
                ])),
              const SizedBox(height: 24),

              // Code card
              Container(padding: const EdgeInsets.all(20), decoration: BoxDecoration(color: CupertinoColors.white, borderRadius: BorderRadius.circular(14),
                boxShadow: const [BoxShadow(color: Color(0x08000000), blurRadius: 12, offset: Offset(0, 4))]),
                child: Column(children: [
                  Text(tr('Tu código de invitación'), style: TextStyle(fontSize: 13, color: Color(0xFF8E8E93))),
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: () { Clipboard.setData(ClipboardData(text: _code ?? '')); HapticFeedback.mediumImpact();
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Código copiado')), duration: Duration(seconds: 1))); },
                    child: Container(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12), decoration: BoxDecoration(
                      color: const Color(0xFFF2F2F7), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFE5E5EA))),
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Text(_code ?? '...', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Color(0xFF1C1C1E), letterSpacing: 2)),
                        const SizedBox(width: 12),
                        const Icon(CupertinoIcons.doc_on_doc, size: 18, color: Color(0xFF8E8E93)),
                      ]))),
                  const SizedBox(height: 16),
                  SizedBox(width: double.infinity, child: CupertinoButton(color: MployaTheme.brandAccent, borderRadius: BorderRadius.circular(14),
                    onPressed: () { final link = ReferralService.instance.getShareLink(_code ?? '');
                      Share.share(tr('Sumate a Mploya con mi código y ganá un perfil destacado.\n\n{1}\n\nCódigo: {2}', {'1': link, '2': _code})); },
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(CupertinoIcons.share, color: Colors.white, size: 18), SizedBox(width: 8),
                      Text(tr('Compartir invitación'), style: TextStyle(fontWeight: FontWeight.w700, color: Colors.white)),
                    ]))),
                ])),
              const Spacer(),
              // Rewards info
              Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: const Color(0xFFFFF8E1), borderRadius: BorderRadius.circular(14)),
                child: Row(children: [
                  Icon(CupertinoIcons.star_fill, color: Color(0xFFFFCC00), size: 20),
                  SizedBox(width: 10),
                  Expanded(child: Text(tr('Cada persona que se suma con tu código hace crecer la comunidad y te da más visibilidad en Mploya.'),
                    style: TextStyle(fontSize: 13, color: Color(0xFF6D4C00), height: 1.3))),
                ])),
            ])))))]),);
  }
}
