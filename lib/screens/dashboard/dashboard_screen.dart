import 'package:crm_user/core/core.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../providers/call_log_provider.dart';
import '../../providers/lead_provider.dart';
import '../leads/lead_detail_screen.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key, required this.onOpenLeads});

  final void Function(LeadStatus? filter) onOpenLeads;

  @override
  Widget build(BuildContext context) {
    final agent = context.watch<AuthProvider>().agent;
    final leads = context.watch<LeadProvider>();
    final logs = context.watch<CallLogProvider>();
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final firstName = (agent?.name ?? '').split(' ').first;

    final loading = (leads.loading && leads.items.isEmpty) || (logs.loading && logs.items.isEmpty);
    final error = leads.error ?? logs.error;

    return Scaffold(
      appBar: AppBar(
        title: Text(firstName.isEmpty ? 'Dashboard' : 'Hi, $firstName'),
        actions: [
          IconButton(
            tooltip: 'Account',
            icon: InitialsAvatar(agent?.name ?? '', radius: 16),
            onPressed: agent == null ? null : () => _showAccount(context, agent),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Builder(builder: (context) {
        if (loading) return const LoadingView();
        if (error != null) {
          return ErrorView(
            message: error,
            onRetry: () {
              leads.retry();
              logs.retry();
            },
          );
        }

        final recent = logs.items.take(5).toList();

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            Text(DateFormat('EEEE, d MMMM').format(DateTime.now()), style: TextStyle(color: muted)),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _StatCard(
                    label: 'Calls made',
                    value: '${logs.totalCalls}',
                    footnote: '${logs.todayCalls} today · ${logs.connectedCalls} spoken',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _StatCard(
                    label: 'Talk time',
                    value: formatDuration(logs.talkTimeSec),
                    footnote: '${leads.items.length} leads assigned',
                  ),
                ),
              ],
            ),
            SectionLabel(
              'Lead status',
              trailing: TextButton(
                onPressed: () => onOpenLeads(null),
                child: const Text('View all'),
              ),
            ),
            Card(
              child: Column(
                children: [
                  for (final (i, status) in const [
                    LeadStatus.hot,
                    LeadStatus.followUp,
                    LeadStatus.fresh,
                    LeadStatus.converted,
                    LeadStatus.dropped,
                  ].indexed) ...[
                    if (i > 0) const Divider(indent: 16, endIndent: 16),
                    ListTile(
                      dense: true,
                      leading: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(color: status.color, shape: BoxShape.circle),
                      ),
                      minLeadingWidth: 10,
                      title: Text(status.label, style: const TextStyle(fontSize: 15)),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${leads.countFor(status)}',
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(width: 4),
                          Icon(Icons.chevron_right, color: muted),
                        ],
                      ),
                      onTap: () => onOpenLeads(status),
                    ),
                  ],
                ],
              ),
            ),
            const SectionLabel('Recent updates'),
            if (recent.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Text(
                  'Your call updates will show up here.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: muted),
                ),
              )
            else
              Card(
                child: Column(
                  children: [
                    for (final (i, call) in recent.indexed) ...[
                      if (i > 0) const Divider(indent: 16, endIndent: 16),
                      ListTile(
                        title: Row(
                          children: [
                            Flexible(
                              child: Text(call.leadName, maxLines: 1, overflow: TextOverflow.ellipsis),
                            ),
                            const SizedBox(width: 8),
                            StatusChip(call.status),
                          ],
                        ),
                        subtitle: Text(
                          '${formatWhen(call.calledAt)} · ${call.note}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: call.verified
                            ? const Icon(Icons.verified_outlined, size: 18, color: Color(0xFF15803D))
                            : null,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(builder: (_) => LeadDetailScreen(leadId: call.leadId)),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        );
      }),
    );
  }

  void _showAccount(BuildContext context, Agent agent) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  InitialsAvatar(agent.name, radius: 26),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(agent.name, style: Theme.of(sheetContext).textTheme.titleMedium),
                        Text(agent.role),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(agent.email),
              const SizedBox(height: 4),
              Text(displayPhone(agent.phone)),
              const SizedBox(height: 20),
              OutlinedButton.icon(
                icon: const Icon(Icons.logout),
                label: const Text('Sign out'),
                onPressed: () async {
                  final ok = await confirmDialog(
                    sheetContext,
                    title: 'Sign out?',
                    message: 'You will need your email and password to sign in again.',
                    confirmLabel: 'Sign out',
                  );
                  if (!ok || !sheetContext.mounted) return;
                  final auth = sheetContext.read<AuthProvider>();
                  Navigator.of(sheetContext).pop();
                  try {
                    await auth.signOut();
                  } catch (e) {
                    if (context.mounted) showSnack(context, describeError(e), error: true);
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value, required this.footnote});

  final String label;
  final String value;
  final String footnote;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(fontSize: 13, color: muted)),
            const SizedBox(height: 6),
            Text(value, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(footnote, style: TextStyle(fontSize: 12, color: muted)),
          ],
        ),
      ),
    );
  }
}
