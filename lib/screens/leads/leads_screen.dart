import 'package:crm_user/core/core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/lead_provider.dart';
import '../../widgets/lead_tile.dart';
import 'add_lead_screen.dart';
import 'lead_detail_screen.dart';

class LeadsScreen extends StatefulWidget {
  const LeadsScreen({super.key, required this.filter});

  /// Shared with the dashboard so tapping a status there opens this list
  /// already filtered.
  final ValueNotifier<LeadStatus?> filter;

  @override
  State<LeadsScreen> createState() => _LeadsScreenState();
}

class _LeadsScreenState extends State<LeadsScreen> {
  String _query = '';

  List<Lead> _visible(List<Lead> all, LeadStatus? status) {
    final q = _query.trim().toLowerCase();
    return all.where((l) {
      if (status != null && l.status != status) return false;
      if (q.isEmpty) return true;
      return l.name.toLowerCase().contains(q) || l.phone.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<LeadProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('My leads')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const AddLeadScreen()),
        ),
        icon: const Icon(Icons.add),
        label: const Text('New lead'),
      ),
      body: ValueListenableBuilder<LeadStatus?>(
        valueListenable: widget.filter,
        builder: (context, status, _) {
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: TextField(
                  onChanged: (v) => setState(() => _query = v),
                  decoration: const InputDecoration(
                    hintText: 'Search by name or number',
                    prefixIcon: Icon(Icons.search, size: 20),
                    isDense: true,
                  ),
                ),
              ),
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    _chip('All', null, provider.items.length, status),
                    for (final s in LeadStatus.values) _chip(s.label, s, provider.countFor(s), status),
                  ],
                ),
              ),
              Expanded(child: _buildList(provider, status)),
            ],
          );
        },
      ),
    );
  }

  Widget _chip(String label, LeadStatus? value, int count, LeadStatus? selected) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: ChoiceChip(
        label: Text('$label  $count'),
        selected: value == selected,
        showCheckmark: false,
        onSelected: (_) => widget.filter.value = value,
      ),
    );
  }

  Widget _buildList(LeadProvider provider, LeadStatus? status) {
    if (provider.loading && provider.items.isEmpty) return const LoadingView();
    if (provider.error != null) {
      return ErrorView(message: provider.error!, onRetry: provider.retry);
    }

    final leads = _visible(provider.items, status);
    if (leads.isEmpty) {
      return EmptyView(
        icon: Icons.contact_phone_outlined,
        title: provider.items.isEmpty ? 'No leads yet' : 'Nothing matches',
        message: provider.items.isEmpty
            ? 'Leads assigned by your admin appear here. You can also add your own.'
            : 'Try another status or search.',
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      itemCount: leads.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final lead = leads[i];
        return LeadTile(
          key: ValueKey(lead.id),
          lead: lead,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => LeadDetailScreen(leadId: lead.id)),
          ),
        );
      },
    );
  }
}
