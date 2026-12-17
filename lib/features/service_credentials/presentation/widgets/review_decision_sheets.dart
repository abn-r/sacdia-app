import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/sac_colors.dart';
import '../../../../core/utils/icon_helper.dart';
import '../../../../core/utils/review_reason.dart';
import '../../../../core/widgets/sac_button.dart';
import '../../../../core/widgets/sac_sheet.dart';
import '../../../../core/widgets/sac_text_field.dart';
import '../../domain/entities/service_credential_review.dart';
import '../utils/service_credential_labels.dart';

/// Server bounds of the rejection reason (`POST .../reject`).
/// A reason is valid once trimmed text has 5 to 500 characters.
bool isValidRejectionReason(String raw) => isValidReviewReason(raw);

/// Asks the reviewer to confirm the approval. The validity is not chosen: the
/// server sets it to the end of the ecclesiastical year of the course
/// ([currentYear], the year in force). Returns `true` when approved, `null` when dismissed.
Future<bool?> showApproveCredentialSheet(
  BuildContext context, {
  required EcclesiasticalYearInForce? currentYear,
}) =>
    _show<bool>(context, _ApproveSheet(currentYear: currentYear));

/// Asks for the rejection reason (required, 5 to 500 characters). Returns the
/// trimmed reason, or `null` when dismissed.
Future<String?> showRejectCredentialSheet(BuildContext context) =>
    _show<String>(context, const _RejectSheet());

Future<T?> _show<T>(BuildContext context, Widget sheet) => showSacSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => sheet,
    );

class _SheetFrame extends StatelessWidget {
  const _SheetFrame({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppTheme.radiusLG),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SacSheetHeader(title: title, showClose: true),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                child: child,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ApproveSheet extends StatelessWidget {
  const _ApproveSheet({required this.currentYear});

  final EcclesiasticalYearInForce? currentYear;

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final year = currentYear;
    return _SheetFrame(
      title: 'service_credentials.review.approve_title'.tr(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'service_credentials.review.approve_body'.tr(),
            style: TextStyle(
              fontSize: SacFontSize.bodyMedium,
              color: c.textSecondary,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 16),
          _ValidityNote(currentYear: year),
          const SizedBox(height: 20),
          SacButton.primary(
            key: const ValueKey('approve-confirm'),
            text: 'service_credentials.review.approve'.tr(),
            icon: HugeIcons.strokeRoundedCheckmarkCircle02,
            onPressed:
                year == null ? null : () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
  }
}

/// One sentence about when the approved credential will expire.
class _ValidityNote extends StatelessWidget {
  const _ValidityNote({required this.currentYear});

  final EcclesiasticalYearInForce? currentYear;

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final year = currentYear;

    final String text;
    final Color background;
    final Color foreground;
    final HugeIconData icon;
    if (year == null) {
      text = 'service_credentials.review.validity_no_year'.tr();
      background = c.errorContainer;
      foreground = c.onErrorContainer;
      icon = HugeIcons.strokeRoundedAlert02;
    } else {
      text = 'service_credentials.review.validity_until'.tr(
        namedArgs: {
          'date': serviceCredentialDate(context, year.endsOn),
          'year': year.name,
        },
      );
      background = c.surfaceVariant;
      foreground = c.text;
      icon = HugeIcons.strokeRoundedCalendar03;
    }

    return Semantics(
      liveRegion: true,
      child: Container(
        key: const ValueKey('approve-validity'),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(AppTheme.radiusSM),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: HugeIcon(icon: icon, color: foreground, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  fontSize: SacFontSize.bodyMedium,
                  color: foreground,
                  height: 1.35,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RejectSheet extends StatefulWidget {
  const _RejectSheet();

  @override
  State<_RejectSheet> createState() => _RejectSheetState();
}

class _RejectSheetState extends State<_RejectSheet> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final valid = isValidRejectionReason(_controller.text);
    final hasText = _controller.text.trim().isNotEmpty;
    return _SheetFrame(
      title: 'service_credentials.review.reject_title'.tr(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'service_credentials.review.reject_body'.tr(),
            style: TextStyle(
              fontSize: SacFontSize.bodyMedium,
              color: c.textSecondary,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 16),
          SacTextField(
            key: const ValueKey('reject-reason-field'),
            controller: _controller,
            label: 'service_credentials.review.reason_label'.tr(),
            maxLength: kReviewReasonMax,
            maxLines: 4,
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {}),
          ),
          if (!valid) ...[
            const SizedBox(height: 4),
            Semantics(
              liveRegion: hasText,
              child: Text(
                'service_credentials.review.reason_required'.tr(),
                style: TextStyle(
                  fontSize: SacFontSize.bodySmall,
                  color: hasText ? c.error : c.textSecondary,
                ),
              ),
            ),
          ],
          const SizedBox(height: 20),
          SacButton.destructive(
            key: const ValueKey('reject-confirm'),
            text: 'service_credentials.review.reject'.tr(),
            icon: HugeIcons.strokeRoundedCancelCircle,
            onPressed: valid
                ? () => Navigator.of(context).pop(_controller.text.trim())
                : null,
          ),
          const SizedBox(height: 8),
          SacButton.ghost(
            key: const ValueKey('reject-cancel'),
            text: 'common.cancel'.tr(),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }
}
