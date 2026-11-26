import 'package:flutter/cupertino.dart';
import '../widgets/candidato/cand_pagina.dart';
// Material widgets (SliverAppBar, Colors, Icons) have no Cupertino equivalent
import 'package:flutter/material.dart';
import '../services/profile_view_service.dart';
import '../theme/app_theme.dart';
import 'profile_screen.dart';
import '../models/models.dart';
import '../utils/time_utils.dart';
import '../l10n/tr.dart';

class ProfileViewersScreen extends StatefulWidget {
  const ProfileViewersScreen({super.key});

  @override
  State<ProfileViewersScreen> createState() => _ProfileViewersScreenState();
}

class _ProfileViewersScreenState extends State<ProfileViewersScreen> {
  late Future<List<Map<String, dynamic>>> _viewersFuture;

  @override
  void initState() {
    super.initState();
    _viewersFuture = ProfileViewService.instance.getMyViewers();
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(backgroundColor: cpFondo, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [cpBarraInterna(context, tr('Quién vio tu perfil')), Expanded(child: MediaQuery.removePadding(context: context, removeTop: true, child: FutureBuilder<List<Map<String))]),);
  }
}