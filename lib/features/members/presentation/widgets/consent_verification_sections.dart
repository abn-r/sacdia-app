import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../../core/consent/consent_error_messages.dart';
import '../../../../core/consent/consent_evidence.dart';
import '../../../../core/consent/consent_evidence_viewer.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/sac_accent.dart';
import '../../../../core/theme/sac_colors.dart';
import '../../../../core/widgets/sac_button.dart';
import '../../../../core/widgets/sac_list_row.dart';
import '../../../../core/widgets/sac_loading.dart';
import '../../../../core/widgets/sac_member_avatar.dart';
import '../../../../core/widgets/status_progress/status_progress.dart';
import '../../domain/entities/join_request.dart';
import '../providers/members_providers.dart';
import '../utils/join_request_labels.dart';

// Pieces of the «Verificar consentimiento» screen. They only draw: every flag
// and action comes from the view.

String _formatUploadedAt(BuildContext context, DateTime at) =>
    DateFormat.yMMMd(context.locale.toString()).add_jm().format(at.toLocal());

// ── Identity ──────────────────────────────────────────────────────────────

/// Avatar, name and «Menor sin cuenta · solicitó el …». The state goes in
/// [ConsentStatePanel], once.
class ConsentHeader extends StatelessWidget {
  const ConsentHeader({super.key, required this.request});

  final JoinRequest request;

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final date = joinRequestAbsoluteDate(request.requestedAt);
    final subtitle = request.consentOnly
        ? 'members.requests.member_consent_only'.tr()
        : date == null
            ? 'members.requests.minor_no_account'.tr()
            : tr('members.requests.minor_requested', namedArgs: {'date': date});

    return Row(
      children: [
        SacMemberAvatar(
          imageUrl: request.avatar,
          name: joinRequestAvatarName(request),
          semanticLabel: joinRequestDisplayName(request),
          size: 48,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                joinRequestDisplayName(request),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: SacFontSize.titleLarge,
                  fontWeight: FontWeight.w700,
                  color: c.text,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: SacFontSize.bodyMedium,
                  color: c.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ── State ─────────────────────────────────────────────────────────────────

/// Where the consent stands, as the screen sees it.
enum ConsentScreenState {
  /// No signed form yet (or a chosen file not uploaded).
  missing,

  /// The form is there and this person can review it.
  toReview,

  /// Four eyes: someone else must verify it.
  blocked,

  /// The consent is verified; approving the request is what is left.
  verified,
}

/// Steps of the consent path: form uploaded, consent verified, request
/// approved. Who is already a member has no request, so no third step.
const int kConsentStepCount = 3;

/// Where the consent stands, in the shared state panel: the state, what comes
/// next and «Paso N de 3». Tapping it opens every state in a sheet. It is the
/// same panel the guardian sees in Mi familia.
class ConsentStatePanel extends StatelessWidget {
  const ConsentStatePanel({
    super.key,
    required this.state,
    required this.verifyOnly,
    required this.name,
    this.blockedReason,
    this.alreadyMember = false,
  });

  final ConsentScreenState state;
  final bool verifyOnly;

  /// Only the form is pending: there is no request to approve.
  final bool alreadyMember;

  int get _stepCount =>
      alreadyMember ? kConsentStepCount - 1 : kConsentStepCount;

  /// Name of the minor, the subtitle of the states sheet.
  final String name;

  /// Four-eyes reason, shown when [state] is [ConsentScreenState.blocked].
  final String? blockedReason;

  int get _step => switch (state) {
        ConsentScreenState.missing => 1,
        ConsentScreenState.toReview || ConsentScreenState.blocked => 2,
        ConsentScreenState.verified => 3,
      };

  @override
  Widget build(BuildContext context) {
    final String title;
    final String message;
    final SacStatusStyle style;
    switch (state) {
      case ConsentScreenState.missing:
        title = 'members.consent.panel_missing_title'.tr();
        message = verifyOnly
            ? 'members.consent.panel_missing_msg_verify_only'.tr()
            : 'members.consent.panel_missing_msg'.tr();
        style = SacStatusStyle.of(
          context,
          SacStatusKind.pending,
          label: title,
          icon: HugeIcons.strokeRoundedFile01,
        );
      case ConsentScreenState.toReview:
        title = 'members.consent.panel_review_title'.tr();
        message = verifyOnly
            ? 'members.consent.header_hint_verify_only'.tr()
            : 'members.consent.header_hint'.tr();
        style = SacStatusStyle.of(
          context,
          SacStatusKind.review,
          label: title,
          icon: HugeIcons.strokeRoundedView,
        );
      case ConsentScreenState.blocked:
        title = 'members.consent.panel_blocked_title'.tr();
        message = blockedReason ?? 'members.consent.another_person'.tr();
        style = SacStatusStyle.of(
          context,
          SacStatusKind.rejected,
          label: title,
          icon: HugeIcons.strokeRoundedSquareLock02,
        );
      case ConsentScreenState.verified:
        title = 'members.consent.panel_verified_title'.tr();
        message = 'members.consent.panel_verified_msg'.tr();
        style = SacStatusStyle.of(
          context,
          SacStatusKind.validated,
          label: title,
        );
    }

    return SacStatePanel(
      key: const ValueKey('consent-state-panel'),
      style: style,
      title: title,
      message: message,
      stepLabel: 'members.consent.step'.tr(namedArgs: {
        'current': '$_step',
        'total': '$_stepCount',
      }),
      stateKey: state.name,
      semanticsHint: 'members.consent.states_hint'.tr(),
      onTap: () => _showStates(context),
    );
  }

  Future<void> _showStates(BuildContext context) {
    final current = _step - 1;
    SacStateKind kindOf(int index) {
      if (index < current) return SacStateKind.done;
      if (index == current) return SacStateKind.current;
      return SacStateKind.pending;
    }

    final String? verifiedDetail;
    if (kindOf(1) == SacStateKind.done) {
      verifiedDetail = null;
    } else if (state == ConsentScreenState.blocked) {
      verifiedDetail = 'members.consent.sheet_verified_blocked'.tr();
    } else {
      verifiedDetail = 'members.consent.sheet_verified_next'.tr();
    }

    return showSacStatesSheet(
      context,
      title: 'members.consent.sheet_title'.tr(),
      subtitle: name,
      steps: [
        SacStateStep(
          kind: kindOf(0),
          title: 'members.consent.sheet_uploaded'.tr(),
          detail: kindOf(0) == SacStateKind.current
              ? 'members.consent.sheet_uploaded_next'.tr()
              : null,
        ),
        SacStateStep(
          kind: kindOf(1),
          title: 'members.consent.sheet_verified'.tr(),
          detail: verifiedDetail,
        ),
        if (!alreadyMember)
          SacStateStep(
            kind: kindOf(2),
            title: 'members.consent.sheet_approved'.tr(),
            detail: state == ConsentScreenState.verified
                ? 'members.consent.panel_verified_msg'.tr()
                : verifyOnly
                    ? 'members.consent.sheet_approved_verify_only'.tr()
                    : 'members.consent.sheet_approved_next'.tr(),
          ),
      ],
      kindLabels: SacStateKindLabels(
        done: 'members.consent.kind_done'.tr(),
        current: 'members.consent.kind_current'.tr(),
        rejected: 'members.consent.kind_rejected'.tr(),
        pending: 'members.consent.kind_pending'.tr(),
      ),
    );
  }
}

// ── Review row ────────────────────────────────────────────────────────────

/// «Verifiqué la ficha firmada»: the one checkbox, a row of the form group.
class ConsentReviewRow extends StatelessWidget {
  const ConsentReviewRow({
    super.key,
    required this.reviewed,
    required this.enabled,
    required this.onToggle,
  });

  final bool reviewed;

  /// The form is uploaded and nothing is in flight.
  final bool enabled;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: SacListRow(
        key: const ValueKey('consent-review-row'),
        leading: _ReviewCheckbox(
          value: reviewed,
          enabled: enabled,
          onChanged: onToggle,
        ),
        title: 'members.consent.reviewed'.tr(),
        subtitle: 'members.consent.step_review_hint'.tr(),
        showChevron: false,
        enabled: enabled,
        onTap: enabled ? onToggle : null,
      ),
    );
  }
}

class _ReviewCheckbox extends StatelessWidget {
  const _ReviewCheckbox({
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final bool value;
  final bool enabled;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final accent = SacAccent.of(context);
    return SizedBox(
      width: 36,
      height: 36,
      child: Checkbox(
        value: value,
        onChanged: enabled ? (_) => onChanged() : null,
        activeColor: accent.color,
        checkColor: accent.onColor,
        side: WidgetStateBorderSide.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return BorderSide.none;
          return BorderSide(
            color: states.contains(WidgetState.disabled)
                ? c.borderLight
                : c.textTertiary,
            width: 1.5,
          );
        }),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radius2XS + 2),
        ),
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }
}

// ── Guardians ─────────────────────────────────────────────────────────────

/// «Tutores»: one key/value row per guardian, «Custodia del club» and, when
/// given, the custody hand-off row. Draws nothing when there is no row.
class ConsentGuardiansSection extends StatelessWidget {
  const ConsentGuardiansSection(
      {super.key, required this.consent, this.handoff});

  final JoinRequestConsent? consent;

  /// The «Entregar a la familia» row (`ClaimCodeSection`).
  final Widget? handoff;

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final consent = this.consent;
    final rows = <Widget>[
      for (final guardian in consent?.guardians ?? const <ConsentGuardianRef>[])
        ConsentKeyValueRow(
          label: guardian.isPrimary
              ? 'members.requests.guardian_primary'.tr()
              : 'members.requests.guardian'.tr(),
          value: guardian.relationshipTypeName == null ||
                  guardian.relationshipTypeName!.trim().isEmpty
              ? guardian.displayName
              : '${guardian.displayName} (${guardian.relationshipTypeName})',
        ),
      if (consent?.isCustody ?? false)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'members.requests.custody'.tr(),
              style: TextStyle(
                fontSize: SacFontSize.bodyMedium,
                color: c.textSecondary,
              ),
            ),
          ),
        ),
      if (handoff != null) handoff!,
    ];
    if (rows.isEmpty) return const SizedBox.shrink();

    return SacGroupedSection(
      label: 'members.consent.guardians'.tr(),
      count: consent?.guardians.length ?? 0,
      dividerIndent: 14,
      children: rows,
    );
  }
}

class ConsentKeyValueRow extends StatelessWidget {
  const ConsentKeyValueRow(
      {super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: SacFontSize.bodyMedium,
                color: c.textSecondary,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: TextStyle(
                  fontSize: SacFontSize.bodyMedium,
                  fontWeight: FontWeight.w600,
                  color: c.text,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Evidence ──────────────────────────────────────────────────────────────

/// Current signed form with its signed URL. The URL is requested when the
/// screen opens and is never cached. [onRequestGone] fires on a 404
/// `MR_NOT_FOUND` for someone who only verifies.
class ConsentCurrentEvidence extends ConsumerWidget {
  const ConsentCurrentEvidence({
    super.key,
    required this.assignmentId,
    required this.title,
    this.onRequestGone,
  });

  final String assignmentId;
  final String title;
  final VoidCallback? onRequestGone;

  String _uploadedLabel(BuildContext context, ConsentEvidenceAccess access) {
    final at = access.uploadedAt;
    if (at == null) return '';
    final date = _formatUploadedAt(context, at);
    final by = access.uploadedByDisplayName;
    return by == null
        ? 'members.consent.evidence_uploaded_on'.tr(namedArgs: {'date': date})
        : 'members.consent.evidence_uploaded_by'
            .tr(namedArgs: {'name': by, 'date': date});
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.sac;
    final evidence =
        ref.watch(joinRequestConsentEvidenceProvider(assignmentId));
    ref.listen(joinRequestConsentEvidenceProvider(assignmentId), (_, next) {
      if (next.hasError && isRequestNotFound(next.error)) onRequestGone?.call();
    });

    // A row of the «Ficha firmada» group: the group draws the card.
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 64),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: evidence.when(
          loading: () => Row(
            children: [
              const SacLoadingSmall(),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'members.consent.evidence_loading'.tr(),
                  style: TextStyle(
                    fontSize: SacFontSize.bodyMedium,
                    color: c.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          error: (error, _) => Row(
            children: [
              Expanded(
                child: Text(
                  isConsentEvidenceUnavailable(error)
                      ? consentErrorMessage(error)
                      : 'members.consent.evidence_load_error'.tr(),
                  style: TextStyle(
                    fontSize: SacFontSize.bodyMedium,
                    color: c.onErrorContainer,
                  ),
                ),
              ),
              if (!isConsentEvidenceUnavailable(error))
                SacButton.text(
                  text: 'core.consent.retry'.tr(),
                  onPressed: () => ref.invalidate(
                    joinRequestConsentEvidenceProvider(assignmentId),
                  ),
                ),
            ],
          ),
          data: (access) {
            final uploaded = _uploadedLabel(context, access);
            return Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: c.surfaceVariant,
                    borderRadius: BorderRadius.circular(AppTheme.radiusXS + 2),
                  ),
                  child: HugeIcon(
                    icon: access.isPdf
                        ? HugeIcons.strokeRoundedPdf01
                        : HugeIcons.strokeRoundedImage01,
                    size: 20,
                    color: c.textSecondary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: SacFontSize.titleSmall,
                          fontWeight: FontWeight.w600,
                          color: c.text,
                          height: 1.2,
                        ),
                      ),
                      if (uploaded.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          uploaded,
                          style: TextStyle(
                            fontSize: SacFontSize.bodySmall,
                            color: c.textSecondary,
                            height: 1.2,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                SacButton(
                  text: 'members.consent.evidence_view_short'.tr(),
                  variant: SacButtonVariant.outline,
                  size: SacButtonSize.small,
                  borderRadius: AppTheme.radiusFull,
                  onPressed: () =>
                      openConsentEvidence(context, access, title: title),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// «No form yet», as a row of the «Ficha firmada» group. The actions (upload
/// or a note) go under it, inside the same row.
class ConsentEmptyEvidence extends StatelessWidget {
  const ConsentEmptyEvidence({super.key, this.child});

  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ExcludeSemantics(
                child: Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: c.surfaceVariant,
                    borderRadius: BorderRadius.circular(AppTheme.radiusXS + 2),
                  ),
                  child: HugeIcon(
                    icon: HugeIcons.strokeRoundedFile01,
                    size: 20,
                    color: c.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'members.consent.evidence_empty_title'.tr(),
                      style: TextStyle(
                        fontSize: SacFontSize.titleSmall,
                        fontWeight: FontWeight.w600,
                        color: c.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'members.consent.evidence_empty_hint'.tr(),
                      style: TextStyle(
                        fontSize: SacFontSize.bodySmall,
                        color: c.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (child != null) ...[const SizedBox(height: 12), child!],
        ],
      ),
    );
  }
}

/// Small secondary note under the evidence («solo verificas», «ya verificada»).
class ConsentNote extends StatelessWidget {
  const ConsentNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: SacFontSize.bodySmall,
        color: context.sac.textSecondary,
      ),
    );
  }
}

// ── Bottom bar ────────────────────────────────────────────────────────────

/// Pinned bar with the primary action. Normal mode: helper, error and the
/// confirm pill (the four-eyes reason lives in the state panel). When the consent is verified but the approval
/// failed ([approvalFailedReason] set): the reason and the retry pill.
class ConsentBottomBar extends StatelessWidget {
  const ConsentBottomBar({
    super.key,
    required this.label,
    required this.busy,
    required this.onPressed,
    this.helper,
    this.error,
    this.approvalFailedReason,
    this.retryLabel,
    this.onReturn,
  });

  /// Sends the form back to the guardian with a reason; `null` hides it.
  final VoidCallback? onReturn;

  /// Confirm label (normal mode).
  final String label;
  final bool busy;

  /// `null` disables the pill.
  final VoidCallback? onPressed;
  final String? helper;
  final Object? error;
  final String? approvalFailedReason;
  final String? retryLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final accent = SacAccent.of(context);
    final failedReason = approvalFailedReason;
    final bodySmall = TextStyle(
      fontSize: SacFontSize.bodySmall,
      color: c.textSecondary,
    );
    final errorStyle = TextStyle(
      fontSize: SacFontSize.bodyMedium,
      color: c.onErrorContainer,
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.background,
        border: Border(top: BorderSide(color: c.borderLight)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (failedReason != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    'members.consent.verified_not_approved'
                        .tr(namedArgs: {'reason': failedReason}),
                    style: errorStyle,
                  ),
                ),
              if (failedReason == null && helper != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(helper!, style: bodySmall),
                ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(consentErrorMessage(error), style: errorStyle),
                ),
              SacButton.primary(
                text: failedReason != null ? (retryLabel ?? label) : label,
                icon: failedReason != null
                    ? HugeIcons.strokeRoundedRefresh
                    : HugeIcons.strokeRoundedCheckmarkCircle01,
                isLoading: busy,
                borderRadius: AppTheme.radiusFull,
                backgroundColor: accent.color,
                textColor: accent.onColor,
                onPressed: busy ? null : onPressed,
              ),
              if (onReturn != null) ...[
                const SizedBox(height: 4),
                SacButton.text(
                  key: const ValueKey('consent-return'),
                  text: 'members.consent.return_action'.tr(),
                  color: c.error,
                  onPressed: busy ? null : onReturn,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
