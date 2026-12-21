import 'package:crm_user/core/core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/call_log_provider.dart';
import '../../providers/lead_provider.dart';
import '../../widgets/call_actions.dart';

class LeadDetailScreen extends StatelessWidget {
  const LeadDetailScreen({super.key, required this.leadId});

  final String leadId;

  @override
  Widget build(BuildContext context) {
    final lead = context.select<LeadProvider, Lead?>((p) => p.byId(leadId));
    final calls = context.select<CallLogProvider, List<CallLog>>((p) => p.forLead(leadId));

    if (lead == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyView(
          icon: Icons.search_off,
          title: 'Lead not available',
          message: 'It may have been reassigned or removed by your admin.',
        ),
      );
    }

    final muted = Theme.of(context).colorScheme.onSurfaceVariant;

    return Scaffold(
      appBar: AppBar(title: const Text('Lead')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(lead.name, style: Theme.of(context).textTheme.titleLarge)),
                      StatusChip(lead.status),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(displayPhone(lead.phone), style: TextStyle(color: muted)),
                  const SizedBox(height: 14),
                  Text('Requirement', style: TextStyle(fontSize: 12, color: muted)),
                  const SizedBox(height: 2),
                  Text(lead.requirement),
                  const SizedBox(height: 12),
                  Text(
                    lead.addedByAdmin
                        ? 'Assigned by admin · ${formatDate(lead.createdAt)}'
                        : 'Added by you · ${formatDate(lead.createdAt)}',
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          CallButton(lead: lead, expanded: true),
          SectionLabel('Call history', trailing: Text('${calls.length}')),
          if (calls.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Text(
                'No calls yet. After each call you\'ll be asked to update this lead.',
                textAlign: TextAlign.center,
                style: TextStyle(color: muted),
              ),
            )
          else
            for (final call in calls)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _CallEntry(call: call),
              ),
        ],
      ),
    );
  }
}

class _CallEntry extends StatelessWidget {
  const _CallEntry({required this.call});

  final CallLog call;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                StatusChip(call.status),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${formatWhen(call.calledAt)} · ${formatDuration(call.durationSec)}',
                    style: TextStyle(fontSize: 13, color: muted),
                  ),
                ),
                if (call.verified)
                  const Icon(Icons.verified_outlined, size: 18, color: Color(0xFF15803D)),
              ],
            ),
            const SizedBox(height: 8),
            Text(call.note),
            if (call.hasRecording) ...[
              const SizedBox(height: 10),
              RecordingPlayer.lazy(
                sourceKey: call.id,
                resolve: () => RecordingStore().download(call),
              ),
            ],
            if (call.adminRemark != null && call.adminRemark!.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text('Admin: ${call.adminRemark}', style: TextStyle(fontSize: 13, color: muted)),
            ],
          ],
        ),
      ),
    );
  }
}
