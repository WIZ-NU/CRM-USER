import 'package:crm_user/core/core.dart';
import 'package:flutter/material.dart';

import 'call_actions.dart';

class LeadTile extends StatelessWidget {
  const LeadTile({super.key, required this.lead, required this.onTap});

  final Lead lead;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            lead.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                          ),
                        ),
                        const SizedBox(width: 8),
                        StatusChip(lead.status),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(displayPhone(lead.phone), style: TextStyle(color: muted)),
                    const SizedBox(height: 6),
                    Text(
                      lead.lastNote?.isNotEmpty == true ? lead.lastNote! : lead.requirement,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      lead.lastCalledAt == null
                          ? (lead.addedByAdmin ? 'Assigned ${formatWhen(lead.createdAt)}' : 'Added ${formatWhen(lead.createdAt)}')
                          : 'Last call ${formatWhen(lead.lastCalledAt)}',
                      style: TextStyle(fontSize: 12, color: muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              CallButton(lead: lead),
            ],
          ),
        ),
      ),
    );
  }
}
