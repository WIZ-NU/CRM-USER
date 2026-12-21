import 'package:crm_user/core/core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/call_provider.dart';
import 'call/call_update_screen.dart';
import 'dashboard/dashboard_screen.dart';
import 'leads/leads_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  final _leadFilter = ValueNotifier<LeadStatus?>(null);
  late final CallProvider _calls;

  @override
  void initState() {
    super.initState();
    _calls = context.read<CallProvider>();
    _calls.addListener(_onCallChanged);
  }

  @override
  void dispose() {
    _calls.removeListener(_onCallChanged);
    _leadFilter.dispose();
    super.dispose();
  }

  /// When a call ends, open the update form on top of whatever is showing.
  void _onCallChanged() {
    final finished = _calls.takeFinished();
    if (finished == null || !mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => CallUpdateScreen(call: finished),
      ),
    );
  }

  void _openLeads(LeadStatus? filter) {
    _leadFilter.value = filter;
    setState(() => _index = 1);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          DashboardScreen(onOpenLeads: _openLeads),
          LeadsScreen(filter: _leadFilter),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.space_dashboard_outlined),
            selectedIcon: Icon(Icons.space_dashboard),
            label: 'Dashboard',
          ),
          NavigationDestination(
            icon: Icon(Icons.contact_phone_outlined),
            selectedIcon: Icon(Icons.contact_phone),
            label: 'Leads',
          ),
        ],
      ),
    );
  }
}
