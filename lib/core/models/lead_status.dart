import 'package:flutter/material.dart';

enum LeadStatus {
  fresh('new', 'New', Color(0xFF5B6B7A)),
  hot('hot', 'Hot', Color(0xFFC2410C)),
  followUp('follow_up', 'Follow-up', Color(0xFF1D4ED8)),
  converted('converted', 'Converted', Color(0xFF15803D)),
  dropped('drop', 'Drop', Color(0xFF6B7280));

  const LeadStatus(this.value, this.label, this.color);

  final String value;
  final String label;
  final Color color;

  /// Statuses an agent can pick after a call. "New" is only the starting state.
  static const afterCall = [hot, followUp, converted, dropped];

  static LeadStatus parse(Object? raw) {
    return LeadStatus.values.firstWhere(
      (s) => s.value == raw,
      orElse: () => LeadStatus.fresh,
    );
  }
}
