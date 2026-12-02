import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../../core/utils/date_formatter.dart';
import '../../../../core/widgets/status_progress/status_progress.dart';
import '../../domain/entities/user_honor.dart';

/// Stage of a member's honor on its four-step path.
enum HonorWorkStep { enrolled, working, inReview, validated }

/// Number of steps of the honor path.
const int kHonorStepCount = 4;

/// The path step for [userHonor]: IN_PROGRESS and REJECTED are still
/// "working", PENDING_REVIEW is in review, APPROVED is validated.
HonorWorkStep honorWorkStepFor(UserHonor userHonor) {
  if (userHonor.isCompleted) return HonorWorkStep.validated;
  if (userHonor.isUnderReview) return HonorWorkStep.inReview;
  return HonorWorkStep.working;
}

bool _isReturned(UserHonor userHonor) =>
    userHonor.validationStatus.toUpperCase() == 'REJECTED';

String? _date(DateTime? date) =>
    date == null ? null : SacDateFormatter.dateShort(date);

/// Where a member's honor stands, in the shared state panel: the current
/// step, what comes next and "Step N of 4". Tapping it opens every state of
/// the honor in a sheet ([showHonorStatesSheet]).
///
/// It sits on the bottom edge of the colored band (see `HonorBandScaffold`):
/// the band keeps the identity of the honor and this panel says where it is,
/// one state at a time.
class HonorStatePanel extends StatelessWidget {
  const HonorStatePanel({
    super.key,
    required this.userHonor,
    required this.honorName,
    this.step,
    this.percent,
    this.workingMessage,
    this.enrolledMessage,
  });

  final UserHonor userHonor;

  /// Subtitle of the states sheet.
  final String honorName;

  /// Overrides the step taken from [userHonor] (the mode choice screen shows
  /// an IN_PROGRESS honor with no mode yet as "enrolled").
  final HonorWorkStep? step;

  /// 0..100 of the work done, shown next to "Working". Null when unknown.
  final int? percent;

  /// What comes next while working (the screen knows: requirements or the
  /// completed form). Falls back to a generic line.
  final String? workingMessage;

  /// What comes next right after enrolling.
  final String? enrolledMessage;

  /// The step shown: [step] when set, else the one of [userHonor].
  HonorWorkStep get currentStep => step ?? honorWorkStepFor(userHonor);

  @override
  Widget build(BuildContext context) {
    final current = currentStep;
    final returned = current == HonorWorkStep.working && _isReturned(userHonor);
    final value = percent;

    final String title;
    final String message;
    final SacStatusStyle style;
    switch (current) {
      case HonorWorkStep.enrolled:
        title = 'honors.detail.status_enrolled'.tr();
        message = enrolledMessage ?? 'honors.state.msg_enrolled'.tr();
        style = SacStatusStyle.of(
          context,
          SacStatusKind.pending,
          label: title,
          icon: HugeIcons.strokeRoundedUserAdd01,
        );
      case HonorWorkStep.working:
        title = value == null
            ? 'honors.requirements.step_working'.tr()
            : 'honors.state.working_percent'
                .tr(namedArgs: {'percent': '$value'});
        message = returned
            ? 'honors.state.msg_returned'.tr()
            : (workingMessage ?? 'honors.state.msg_working'.tr());
        style = SacStatusStyle.of(
          context,
          returned ? SacStatusKind.rejected : SacStatusKind.pending,
          label: title,
          icon: returned
              ? HugeIcons.strokeRoundedAlertCircle
              : HugeIcons.strokeRoundedEdit02,
        );
      case HonorWorkStep.inReview:
        title = 'honors.detail.status_sent'.tr();
        final sent = _date(userHonor.submittedAt);
        message = sent == null
            ? 'honors.state.msg_review_nodate'.tr()
            : 'honors.state.msg_review'.tr(namedArgs: {'date': sent});
        style = SacStatusStyle.of(context, SacStatusKind.review, label: title);
      case HonorWorkStep.validated:
        title = 'honors.detail.status_validated'.tr();
        final validated = _date(userHonor.validatedAt);
        message = validated == null
            ? 'honors.state.msg_validated_nodate'.tr()
            : 'honors.state.msg_validated'.tr(namedArgs: {'date': validated});
        style =
            SacStatusStyle.of(context, SacStatusKind.validated, label: title);
    }

    final stepLabel = 'honors.state.step'.tr(namedArgs: {
      'current': '${current.index + 1}',
      'total': '$kHonorStepCount',
    });

    return SacStatePanel(
      key: const ValueKey('honor-state-panel'),
      style: style,
      title: title,
      message: message,
      stepLabel: stepLabel,
      // The percent changes while working; only a change of step animates.
      stateKey: '${current.name}|$returned',
      semanticsHint: 'honors.state.hint'.tr(),
      onTap: () => showHonorStatesSheet(
        context,
        userHonor: userHonor,
        honorName: honorName,
        step: current,
        percent: value,
      ),
    );
  }
}

/// Opens every state of the honor in order (enrolled, working, in review,
/// validated) and, apart, "Returned" when a reviewer sent it back.
Future<void> showHonorStatesSheet(
  BuildContext context, {
  required UserHonor userHonor,
  required String honorName,
  required HonorWorkStep step,
  int? percent,
}) {
  final current = step.index;
  final returned = step == HonorWorkStep.working && _isReturned(userHonor);

  SacStateKind kindOf(int index) {
    if (index < current) return SacStateKind.done;
    if (index == current) return SacStateKind.current;
    return SacStateKind.pending;
  }

  // A calendar date (no time): formatted as is, never shifted to local time.
  final enrolled =
      SacDateFormatter.formatCalendar(userHonor.date, 'd MMM yyyy');
  final sent = _date(userHonor.submittedAt);
  final validated = _date(userHonor.validatedAt);

  final steps = <SacStateStep>[
    SacStateStep(
      kind: kindOf(0),
      title: 'honors.detail.status_enrolled'.tr(),
      detail: 'honors.state.sheet_enrolled'.tr(namedArgs: {'date': enrolled}),
    ),
    SacStateStep(
      kind: kindOf(1),
      title: 'honors.requirements.step_working'.tr(),
      detail: switch (kindOf(1)) {
        SacStateKind.done => 'honors.state.sheet_working_done'.tr(),
        SacStateKind.current => percent == null
            ? 'honors.state.sheet_working_current_nopercent'.tr()
            : 'honors.state.sheet_working_current'
                .tr(namedArgs: {'percent': '$percent'}),
        _ => 'honors.state.sheet_working_next'.tr(),
      },
    ),
    SacStateStep(
      kind: kindOf(2),
      title: 'honors.detail.status_sent'.tr(),
      detail: switch (kindOf(2)) {
        SacStateKind.done || SacStateKind.current => sent == null
            ? null
            : 'honors.state.sheet_sent'.tr(namedArgs: {'date': sent}),
        _ => 'honors.state.sheet_sent_next'.tr(),
      },
    ),
    SacStateStep(
      kind: kindOf(3),
      title: 'honors.detail.status_validated'.tr(),
      detail: kindOf(3) == SacStateKind.current
          ? (validated == null
              ? null
              : 'honors.state.sheet_validated'
                  .tr(namedArgs: {'date': validated}))
          : 'honors.state.sheet_validated_next'.tr(),
    ),
  ];

  return showSacStatesSheet(
    context,
    title: 'honors.state.sheet_title'.tr(),
    subtitle: honorName,
    steps: steps,
    detour: SacStateStep(
      kind: returned ? SacStateKind.rejected : SacStateKind.pending,
      title: 'honors.state.returned'.tr(),
      detail: returned
          ? 'honors.state.msg_returned'.tr()
          : 'honors.state.sheet_returned_hint'.tr(),
    ),
    kindLabels: SacStateKindLabels(
      done: 'honors.state.kind_done'.tr(),
      current: 'honors.state.kind_current'.tr(),
      rejected: 'honors.state.kind_rejected'.tr(),
      pending: 'honors.state.kind_pending'.tr(),
    ),
  );
}
