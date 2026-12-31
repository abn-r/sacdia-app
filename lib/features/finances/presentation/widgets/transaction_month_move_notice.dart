import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../../core/widgets/sac_notice.dart';

/// True when [selected] falls in another calendar month than [original].
bool transactionMonthChanged(DateTime original, DateTime selected) =>
    original.year != selected.year || original.month != selected.month;

/// Warns, before saving an edit, that moving the date to another month moves
/// the movement into that month. Draws nothing while the month is unchanged.
class TransactionMonthMoveNotice extends StatelessWidget {
  const TransactionMonthMoveNotice({
    super.key,
    required this.original,
    required this.selected,
  });

  final DateTime original;
  final DateTime selected;

  @override
  Widget build(BuildContext context) {
    if (!transactionMonthChanged(original, selected)) {
      return const SizedBox.shrink();
    }
    final locale = context.locale.toString();
    final from = DateFormat.MMMM(locale).format(original);
    final to = DateFormat.MMMM(locale).format(selected);
    final text = original.year == selected.year
        ? 'finances.add_transaction.month_move_notice'.tr(
            namedArgs: {'from': from, 'to': to, 'year': '${selected.year}'},
          )
        : 'finances.add_transaction.month_move_notice_years'.tr(
            namedArgs: {
              'from': from,
              'fromYear': '${original.year}',
              'to': to,
              'toYear': '${selected.year}',
            },
          );
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: SacNotice(
        key: const Key('transaction-month-move-notice'),
        text: text,
        tone: SacNoticeTone.warning,
        liveRegion: true,
      ),
    );
  }
}
