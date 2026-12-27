import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Transición de estado que llegó desde la notificación de maestrías.
enum MasterHonorChangeTransition {
  awarded,
  recovered,
  notCurrent,
}

@immutable
class MasterHonorModalEvent {
  final MasterHonorChangeTransition transition;
  final List<String> masterHonorIds;
  final List<String> masterHonorNames;

  const MasterHonorModalEvent({
    required this.transition,
    required this.masterHonorIds,
    required this.masterHonorNames,
  });

  bool get isPlural => masterHonorNames.length > 1;

  String get _copyKey => switch (transition) {
        MasterHonorChangeTransition.awarded => 'awarded',
        MasterHonorChangeTransition.recovered => 'recovered',
        MasterHonorChangeTransition.notCurrent => 'not_current',
      };

  String get title => tr(
      'master_honors.change.${_copyKey}_title_${isPlural ? 'other' : 'one'}');

  String get body => isPlural
      ? tr('master_honors.change.${_copyKey}_body_other')
      : tr(
          'master_honors.change.${_copyKey}_body_one',
          namedArgs: {'name': masterHonorNames.first},
        );
}

@immutable
class MasterHonorModalQueueState {
  final List<MasterHonorModalEvent> queue;
  final bool isShowingModal;

  const MasterHonorModalQueueState({
    this.queue = const <MasterHonorModalEvent>[],
    this.isShowingModal = false,
  });

  int get length => queue.length;
  bool get isEmpty => queue.isEmpty;
  MasterHonorModalEvent get single => queue.single;
  MasterHonorModalEvent? get firstOrNull => queue.isEmpty ? null : queue.first;

  MasterHonorModalQueueState copyWith({
    List<MasterHonorModalEvent>? queue,
    bool? isShowingModal,
  }) {
    return MasterHonorModalQueueState(
      queue: queue ?? this.queue,
      isShowingModal: isShowingModal ?? this.isShowingModal,
    );
  }
}

final masterHonorModalQueueProvider =
    NotifierProvider<MasterHonorModalQueueNotifier, MasterHonorModalQueueState>(
  MasterHonorModalQueueNotifier.new,
);

class MasterHonorModalQueueNotifier
    extends Notifier<MasterHonorModalQueueState> {
  @override
  MasterHonorModalQueueState build() => const MasterHonorModalQueueState();

  void enqueue(MasterHonorModalEvent event) {
    final names = event.masterHonorNames
        .map((name) => name.trim())
        .where((name) => name.isNotEmpty)
        .toList(growable: false);

    if (names.isEmpty) return;

    final normalized = MasterHonorModalEvent(
      transition: event.transition,
      masterHonorIds: event.masterHonorIds,
      masterHonorNames: names,
    );

    state = state.copyWith(queue: [...state.queue, normalized]);
  }

  MasterHonorModalEvent? peekNext() => state.firstOrNull;

  void removeFirst() {
    if (state.queue.isEmpty) return;
    state = state.copyWith(queue: state.queue.sublist(1));
  }

  void markModalStarted() {
    state = state.copyWith(isShowingModal: true);
  }

  void markModalFinished() {
    state = state.copyWith(isShowingModal: false);
  }

  void clear() {
    state = const MasterHonorModalQueueState();
  }
}
