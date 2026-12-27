import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:sacdia_app/core/utils/search_text.dart';
import 'package:sacdia_app/core/widgets/sac_text_field.dart';
import 'package:sacdia_app/core/widgets/sac_top_bar.dart';

/// Same limit as `users_allergies.other_text` / `users_medicines.other_text`.
const kOtherHealthTextMaxLength = 120;

/// Text of the "other" entry (allergy or medicine) while it is being edited.
///
/// The catalog has one "other" row, so a person has one text; several items go
/// in it separated by commas.
class OtherHealthDraft {
  final TextEditingController controller = TextEditingController();
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  String _saved = '';

  String get text => controller.text.trim();
  bool get isEmpty => text.isEmpty;

  /// Takes what the server has (`null`: no "other" entry). Text typed and not
  /// saved yet survives a refresh.
  void seed(String? saved) {
    final edited = text != _saved;
    _saved = saved?.trim() ?? '';
    if (!edited && text != _saved) controller.text = _saved;
  }

  /// The entry was deleted.
  void clear() {
    _saved = '';
    controller.clear();
  }

  /// Drops what was typed and not saved.
  void reset() => controller.text = _saved;

  /// Whether the search holds something the text does not say yet.
  bool lacks(String query) =>
      query.trim().isNotEmpty && !matchesSearch(text, query);

  void add(String query) {
    final joined = isEmpty ? query.trim() : '$text, ${query.trim()}';
    controller.text = joined.length > kOtherHealthTextMaxLength
        ? joined.substring(0, kOtherHealthTextMaxLength)
        : joined;
  }

  /// Marks the visible field as missing and brings it into view.
  void showMissing() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _formKey.currentState?.validate();
      final field = _formKey.currentContext;
      if (field != null) SacTopBar.revealBelowBar(field);
    });
  }

  void dispose() => controller.dispose();
}

/// Field where the person writes what the catalog does not have.
/// [i18nBase] is `post_registration.health.allergies` or `.medicines`.
class OtherHealthField extends StatelessWidget {
  final String i18nBase;
  final OtherHealthDraft draft;
  final VoidCallback onChanged;

  const OtherHealthField({
    super.key,
    required this.i18nBase,
    required this.draft,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Form(
      key: draft._formKey,
      child: SacTextField(
        controller: draft.controller,
        label: '$i18nBase.other_field'.tr(),
        hint: '$i18nBase.other_hint'.tr(),
        maxLength: kOtherHealthTextMaxLength,
        textCapitalization: TextCapitalization.sentences,
        validator: (value) => (value?.trim() ?? '').isEmpty
            ? '$i18nBase.other_required'.tr()
            : null,
        onChanged: (_) => onChanged(),
      ),
    );
  }
}
