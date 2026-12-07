/// Bounds of the reason the backend requires on every review-queue reject
/// (trimmed, whitespace-only fails).
const int kReviewReasonMin = 5;
const int kReviewReasonMax = 500;

/// A reason is valid once its trimmed text has 5 to 500 characters.
bool isValidReviewReason(String? raw) {
  final length = (raw ?? '').trim().length;
  return length >= kReviewReasonMin && length <= kReviewReasonMax;
}
