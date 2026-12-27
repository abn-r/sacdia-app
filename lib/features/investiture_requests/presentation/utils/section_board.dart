import '../../domain/entities/investiture_request.dart';
import '../../domain/entities/presentation_context.dart';

/// Reparto de la sección en los tres grupos del tablero de la directiva.
class SectionBoard {
  const SectionBoard({
    required this.ready,
    required this.waiting,
    required this.notYet,
  });

  /// Cumplen y pueden enviarse a autorización.
  final List<PresentationCandidate> ready;

  /// Ya enviadas y esperando al autorizador.
  final List<RequestPerson> waiting;

  /// Aún no cumplen; las más avanzadas primero.
  final List<PresentationCandidate> notYet;

  int get total => ready.length + waiting.length + notYet.length;
  bool get isEmpty => total == 0;
}

SectionBoard partitionSectionBoard(
  PresentationContext ctx,
  InvestitureRequest? request,
) {
  // The request and the candidates load apart: right after presenting someone
  // the request may already have the person while the candidates do not.
  final sent = {
    for (final person in request?.pendingPeople ?? const <RequestPerson>[])
      person.enrollmentId,
  };
  bool isOpen(PresentationCandidate c) =>
      c.pendingPersonId == null && !sent.contains(c.enrollmentId);
  final ready = ctx.candidates
      .where((c) => c.eligible && isOpen(c))
      .toList(growable: false);
  final notYet = ctx.candidates.where((c) => !c.eligible && isOpen(c)).toList()
    ..sort((a, b) => b.overallProgress.compareTo(a.overallProgress));
  return SectionBoard(
    ready: ready,
    waiting: request?.pendingPeople ?? const [],
    notYet: notYet,
  );
}
