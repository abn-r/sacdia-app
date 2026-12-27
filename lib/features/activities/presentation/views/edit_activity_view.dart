import 'package:flutter/foundation.dart' show setEquals;
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:sacdia_app/core/widgets/sac_pressable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:image_picker/image_picker.dart';
import 'package:sacdia_app/core/animations/motion_tokens.dart';
import 'package:sacdia_app/core/theme/app_colors.dart';
import 'package:sacdia_app/core/theme/sac_accent.dart';
import 'package:sacdia_app/core/theme/app_theme.dart';
import 'package:sacdia_app/core/theme/sac_colors.dart';
import 'package:sacdia_app/core/widgets/sac_button.dart';
import 'package:sacdia_app/core/widgets/sac_filter_chip.dart';
import 'package:sacdia_app/core/widgets/sac_text_field.dart';
import 'package:sacdia_app/core/widgets/sac_top_bar.dart';
import 'package:sacdia_app/core/widgets/sac_snack_bar.dart';
import 'package:sacdia_app/features/post_registration/presentation/widgets/bottom_sheet_picker.dart';
import 'package:sacdia_app/providers/catalogs_provider.dart';

import '../../domain/entities/activity.dart';
import '../providers/activities_providers.dart';
import '../utils/activity_place.dart';
import '../widgets/activity_audience_section.dart';
import '../widgets/activity_form_widgets.dart';
import 'location_picker_view.dart';
import '../../../auth/domain/utils/authorization_utils.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../members/presentation/providers/members_providers.dart';
import 'package:sacdia_app/core/animations/page_transitions.dart';
import 'package:sacdia_app/core/widgets/sac_date_picker.dart';
import 'package:sacdia_app/core/widgets/sac_loading.dart';
import '../../../../core/utils/extensions.dart' show AsyncValueExtensions;
import 'package:sacdia_app/core/widgets/sac_discard_guard.dart';

/// Vista para editar una actividad existente.
///
/// Pre-popula todos los campos desde [activity] y permite actualizar
/// todos los campos que el endpoint PATCH /activities/:id soporta.
///
/// Para directores, expone el toggle de "Actividad conjunta" con el picker
/// de secciones participantes. Para no-directores que editan una actividad
/// conjunta, muestra un chip informativo de solo lectura.
class EditActivityView extends ConsumerStatefulWidget {
  /// Actividad a editar con sus datos actuales.
  final Activity activity;

  const EditActivityView({
    super.key,
    required this.activity,
  });

  @override
  ConsumerState<EditActivityView> createState() => _EditActivityViewState();
}

class _EditActivityViewState extends ConsumerState<EditActivityView> {
  final _formKey = GlobalKey<FormState>();
  final _nameFieldKey = GlobalKey();

  static String _formatDateOnly(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  // ── Controladores de texto ─────────────────────────────────────────────────
  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _timeController;
  late final TextEditingController _linkMeetController;

  // ── Ubicación ──────────────────────────────────────────────────────────────
  LocationPickerResult? _selectedLocation;
  bool _locationTouched = false;

  // ── Fechas ─────────────────────────────────────────────────────────────────
  DateTime? _activityDate;
  DateTime? _activityEndDate;

  // ── Tipo de actividad ─────────────────────────────────────────────────────
  late int _selectedActivityType;
  String? _selectedActivityTypeName;

  // ── Plataforma (0=Presencial, 1=Virtual) ──────────────────────────────────
  late int _selectedPlatform;

  /// A virtual activity has no place on the map.
  bool get _isVirtual => _selectedPlatform == kActivityPlatformVirtual;

  // ── Imagen ────────────────────────────────────────────────────────────────
  XFile? _pickedImageFile;
  bool _isUploadingImage = false;

  // ── Actividad conjunta ─────────────────────────────────────────────────────
  bool _isJoint = false;
  Set<int> _selectedSectionIds = {};

  // ── Público ───────────────────────────────────────────────────────────────
  late String _audience;
  late Set<int> _selectedClassIds;

  @override
  void initState() {
    super.initState();

    final a = widget.activity;

    _nameController = TextEditingController(text: a.name);
    _descriptionController = TextEditingController(text: a.description ?? '');
    _timeController = TextEditingController(text: a.activityTime ?? '09:00');
    _linkMeetController = TextEditingController(text: a.linkMeet ?? '');

    // Pre-populate location from existing coordinates + place name. A virtual
    // activity stores (0, 0): that is not a pin, so switching it to in person
    // asks for a real place.
    if (hasRealCoordinates(a.lat, a.longitude)) {
      _selectedLocation = LocationPickerResult(
        name: a.activityPlace,
        lat: a.lat!,
        long: a.longitude!,
      );
    }

    _activityDate = a.activityDate;
    _activityEndDate = a.activityEndDate;
    _selectedPlatform = a.platform;
    _selectedActivityType = a.activityType;

    // Pre-populate joint activity state from the existing activity
    _isJoint = a.isJoint;
    if (a.isJoint && a.instances != null) {
      _selectedSectionIds = a.instances!.map((i) => i.clubSectionId).toSet();
    }

    _audience = a.audience;
    _selectedClassIds = _originalClassIds;
  }

  Set<int> get _originalClassIds {
    final a = widget.activity;
    return a.audienceClasses.isNotEmpty
        ? a.audienceClasses.map((c) => c.classId).toSet()
        : {...?a.classes};
  }

  /// True when the audience picker differs from what the activity had.
  bool get _audienceChanged {
    if (_audience != widget.activity.audience) return true;
    if (_audience != 'classes') return false;
    final original = _originalClassIds;
    return original.length != _selectedClassIds.length ||
        !original.containsAll(_selectedClassIds);
  }

  late final Listenable _fields = Listenable.merge([
    _nameController,
    _descriptionController,
    _timeController,
    _linkMeetController,
  ]);

  /// Whether leaving now would lose something the person edited.
  bool get _hasChanges {
    final a = widget.activity;
    final original = hasRealCoordinates(a.lat, a.longitude) ? a : null;
    final sections = {
      if (a.isJoint) ...?a.instances?.map((i) => i.clubSectionId),
    };
    return _nameController.text != a.name ||
        _descriptionController.text != (a.description ?? '') ||
        _timeController.text != (a.activityTime ?? '09:00') ||
        _linkMeetController.text != (a.linkMeet ?? '') ||
        _activityDate != a.activityDate ||
        _activityEndDate != a.activityEndDate ||
        _selectedPlatform != a.platform ||
        _selectedActivityType != a.activityType ||
        _selectedLocation?.lat != original?.lat ||
        _selectedLocation?.long != original?.longitude ||
        _pickedImageFile != null ||
        _isJoint != a.isJoint ||
        (_isJoint && !setEquals(_selectedSectionIds, sections)) ||
        _audienceChanged;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _timeController.dispose();
    _linkMeetController.dispose();
    super.dispose();
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  void _showError(String message) {
    SacSnackBar.show(context, message, isError: true);
  }

  Future<void> _pickTime() async {
    final parts = _timeController.text.split(':');
    final initial = TimeOfDay(
      hour: int.tryParse(parts.isNotEmpty ? parts[0] : '9') ?? 9,
      minute: int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0,
    );

    final picked = await showTimePickerSheet(context, initial);

    if (picked != null && mounted) {
      final hh = picked.hour.toString().padLeft(2, '0');
      final mm = picked.minute.toString().padLeft(2, '0');
      _timeController.text = '$hh:$mm';
    }
  }

  Future<void> _pickActivityDate() async {
    final now = DateTime.now();
    final picked = await showSacDatePicker(
      context: context,
      initialDate: _activityDate ?? now,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 5),
      locale: const Locale('es'),
    );
    if (picked != null && mounted) {
      setState(() {
        _activityDate = picked;
        if (_activityEndDate != null && _activityEndDate!.isBefore(picked)) {
          _activityEndDate = null;
        }
      });
    }
  }

  Future<void> _pickActivityEndDate() async {
    final now = DateTime.now();
    final minDate = _activityDate ?? now;
    final picked = await showSacDatePicker(
      context: context,
      initialDate: _activityEndDate ?? minDate,
      firstDate: minDate,
      lastDate: DateTime(now.year + 5),
      locale: const Locale('es'),
    );
    if (picked != null && mounted) {
      setState(() => _activityEndDate = picked);
    }
  }

  Future<void> _openLocationPicker() async {
    final result = await Navigator.push<LocationPickerResult>(
      context,
      SacSlideUpRoute(
        builder: (_) => LocationPickerView(
          initialLocation: _selectedLocation != null
              ? LatLng(_selectedLocation!.lat, _selectedLocation!.long)
              : null,
        ),
      ),
    );

    if (result != null && mounted) {
      setState(() {
        _selectedLocation = result;
        _locationTouched = true;
      });
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    final picker = ImagePicker();
    final XFile? picked = await picker.pickImage(
      source: source,
      imageQuality: 75,
      maxWidth: 1200,
      maxHeight: 1200,
    );
    if (picked == null || !mounted) return;
    setState(() => _pickedImageFile = picked);
  }

  /// Scrolls the name field (the only validated text field) into view so
  /// its error is visible even when the user submitted from the bottom.
  void _revealNameField() {
    final ctx = _nameFieldKey.currentContext;
    if (ctx == null) return;
    SacTopBar.revealBelowBar(
      ctx,
      duration: SacMotion.reduceMotionOf(context)
          ? Duration.zero
          : SacMotion.standard,
      curve: SacMotion.easeInOut,
    );
  }

  Future<void> _handleSave() async {
    setState(() => _locationTouched = true);

    final formState = _formKey.currentState;
    if (formState == null) return;
    if (!formState.validate()) {
      _revealNameField();
      return;
    }

    final place = activityPlaceFields(
      platform: _selectedPlatform,
      location: _selectedLocation,
    );
    if (place == null) {
      _showError('activities.form.error_no_location'.tr());
      return;
    }

    // Sin fecha la actividad no aparece en el calendario: una actividad vieja
    // sin fecha debe recibir una al editarse.
    if (_activityDate == null) {
      _showError('activities.form.error_no_date'.tr());
      return;
    }

    // Validate joint activity sections when the user is the active director
    final isDirector = hasCapability(
      ref.read(authNotifierProvider).value,
      'club.active_director',
    );
    if (isDirector && _isJoint && _selectedSectionIds.length < 2) {
      _showError('activities.form.error_joint_min_sections'.tr());
      return;
    }

    if (_audience == 'classes' && _selectedClassIds.isEmpty) {
      _showError('activities.form.audience_classes_required'.tr());
      return;
    }

    final a = widget.activity;
    final clearFields = <String>{};

    // Detect which nullable fields were explicitly cleared
    final descText = _descriptionController.text.trim();
    final String? newDescription = descText.isEmpty ? null : descText;
    if (a.description != null && newDescription == null) {
      clearFields.add('description');
    }

    if (a.activityEndDate != null && _activityEndDate == null) {
      clearFields.add('activity_end_date');
    }

    final linkText = _linkMeetController.text.trim();
    final String? newLinkMeet = linkText.isEmpty ? null : linkText;
    if (a.linkMeet != null && newLinkMeet == null) {
      clearFields.add('link_meet');
    }

    // Resolve club_section_ids only when the director actively controls joint mode
    List<int>? clubSectionIds;
    if (isDirector) {
      clubSectionIds = _isJoint ? _selectedSectionIds.toList() : null;
    }

    final notifier = ref.read(updateActivityNotifierProvider.notifier);
    final success = await notifier.update(
      activityId: a.id,
      name: _nameController.text.trim(),
      description: newDescription,
      lat: place.lat,
      long: place.long,
      activityPlace: place.place,
      activityTime: _timeController.text.trim().isEmpty
          ? '09:00'
          : _timeController.text.trim(),
      activityDate:
          _activityDate != null ? _formatDateOnly(_activityDate!) : null,
      activityEndDate:
          _activityEndDate != null ? _formatDateOnly(_activityEndDate!) : null,
      platform: _selectedPlatform,
      activityTypeId: _selectedActivityType,
      linkMeet: newLinkMeet,
      clearFields: clearFields,
      clubSectionIds: clubSectionIds,
      audience: _audienceChanged ? _audience : null,
      classes: _audienceChanged && _audience == 'classes'
          ? _selectedClassIds.toList()
          : null,
    );

    if (!mounted) return;
    if (!success) return;

    // Upload new image if one was picked
    if (_pickedImageFile != null) {
      setState(() => _isUploadingImage = true);

      final uploadSuccess =
          await ref.read(activityImageUploadNotifierProvider.notifier).upload(
                activityId: a.id,
                imageFile: File(_pickedImageFile!.path),
              );

      if (mounted) setState(() => _isUploadingImage = false);
      if (!mounted) return;

      if (!uploadSuccess) {
        final error = ref.read(activityImageUploadNotifierProvider).error;
        SacSnackBar.show(
            context,
            'activities.edit.success_image_error'.tr(
              namedArgs: {'error': error?.toString() ?? tr('common.error')},
            ),
            isError: true);
      }
    }

    if (!mounted) return;

    SacSnackBar.show(context, 'activities.edit.success'.tr(), isSuccess: true);
    Navigator.of(context).pop(true);
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final updateState = ref.watch(updateActivityNotifierProvider);
    final activityTypesAsync = ref.watch(activityTypesProvider);
    final clubCtxAsync = ref.watch(clubContextProvider);
    final c = context.sac;
    final isLoading = updateState.isLoading || _isUploadingImage;

    final activityTypeItems = activityTypesAsync.maybeWhen(
      data: (activityTypes) => activityTypes
          .map((t) => PickerItem(id: t.activityTypeId, name: t.name))
          .toList(),
      orElse: () => const <PickerItem>[],
    );

    // Only the active director can edit joint activity settings
    // (`club.active_director`, calculated by the server).
    final isDirector = hasCapability(
      ref.watch(authNotifierProvider.select((v) => v.value)),
      'club.active_director',
    );
    final ownSectionId = clubCtxAsync.currentValue?.sectionId;

    // Sync activity type name once types are loaded
    if (_selectedActivityTypeName == null && activityTypeItems.isNotEmpty) {
      try {
        _selectedActivityTypeName = activityTypeItems
            .firstWhere((i) => i.id == _selectedActivityType)
            .name;
      } catch (_) {
        // activityType not found in catalog — keep null
      }
    }

    ref.listen<UpdateActivityState>(
      updateActivityNotifierProvider,
      (previous, next) {
        if (next.errorMessage != null &&
            next.errorMessage != previous?.errorMessage) {
          _showError(next.errorMessage!);
        }
      },
    );

    return SacDiscardGuard(
      hasChanges: () => _hasChanges,
      enabled: !isLoading,
      fields: _fields,
      child: Scaffold(
        extendBodyBehindAppBar: true,
        backgroundColor: c.background,
        appBar: SacTopBar(
            title: 'activities.edit.title'.tr(),
            automaticallyImplyLeading: !isLoading,
            frosted: true),
        body: SacFrostedVeil(
          child: Builder(
            builder: (context) => Form(
              key: _formKey,
              // SingleChildScrollView + Column (not ListView): a lazy ListView
              // disposes off-screen fields, so validate() would skip them.
              child: SingleChildScrollView(
                padding: SacTopBar.paddingBelowBar(
                    context, const EdgeInsets.all(20)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // ── Sección: Información general ──────────────────────────
                    ActivitySectionHeader(
                      icon: HugeIcons.strokeRoundedInformationCircle,
                      label: 'activities.form.section_general'.tr(),
                    ),
                    const SizedBox(height: 12),

                    // Nombre *
                    SacTextField(
                      key: _nameFieldKey,
                      controller: _nameController,
                      label: 'activities.form.name_label'.tr(),
                      hint: 'activities.form.name_hint'.tr(),
                      prefixIcon: HugeIcons.strokeRoundedCalendar01,
                      textCapitalization: TextCapitalization.sentences,
                      enabled: !isLoading,
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'activities.form.name_required'.tr();
                        }
                        if (value.trim().length < 3) {
                          return 'activities.form.name_min_length'.tr();
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Descripción (opcional)
                    SacTextField(
                      controller: _descriptionController,
                      label: 'activities.form.description_label'.tr(),
                      hint: 'activities.form.description_hint'.tr(),
                      prefixIcon: HugeIcons.strokeRoundedNote,
                      maxLines: 3,
                      enabled: !isLoading,
                      textCapitalization: TextCapitalization.sentences,
                    ),
                    const SizedBox(height: 16),

                    // Tipo de actividad
                    ActivityPickerField(
                      label: 'activities.form.type_label'.tr(),
                      hint: activityTypesAsync.isLoading
                          ? 'activities.form.type_loading'.tr()
                          : 'activities.form.type_hint'.tr(),
                      icon: HugeIcons.strokeRoundedLabel,
                      selectedName: _selectedActivityTypeName,
                      enabled: !isLoading &&
                          !activityTypesAsync.isLoading &&
                          activityTypeItems.isNotEmpty,
                      isLoading: activityTypesAsync.isLoading,
                      onTap: () async {
                        if (activityTypeItems.isEmpty) return;
                        final selected = await showPickerSheet(
                          context: context,
                          title: 'activities.form.type_picker_title'.tr(),
                          items: activityTypeItems,
                          selectedId: _selectedActivityType,
                          icon: HugeIcons.strokeRoundedLabel,
                        );
                        if (selected != null && mounted) {
                          setState(() {
                            _selectedActivityType = selected;
                            _selectedActivityTypeName = activityTypeItems
                                .firstWhere((i) => i.id == selected)
                                .name;
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 24),

                    // ── Sección: Actividad conjunta ────────────────────────────
                    // Directors: editable toggle + section picker
                    // Non-directors on a joint activity: read-only info chip
                    if (isDirector && ownSectionId != null) ...[
                      ActivitySectionHeader(
                        icon: HugeIcons.strokeRoundedUserGroup,
                        label: 'activities.form.section_joint'.tr(),
                      ),
                      const SizedBox(height: 8),
                      _JointActivityToggle(
                        value: _isJoint,
                        enabled: !isLoading,
                        onChanged: (val) {
                          setState(() {
                            _isJoint = val;
                            if (!val) {
                              _selectedSectionIds = {};
                            } else {
                              // Keep existing selections if re-enabling, or seed with own section
                              if (_selectedSectionIds.isEmpty) {
                                _selectedSectionIds = {ownSectionId};
                              } else {
                                // Always ensure own section is present
                                _selectedSectionIds = {
                                  ownSectionId,
                                  ..._selectedSectionIds,
                                };
                              }
                            }
                          });
                        },
                      ),
                      AnimatedSize(
                        duration: SacMotion.reduceMotionOf(context)
                            ? SacMotion.reducedSize
                            : SacMotion.standard,
                        curve: SacMotion.easeInOut,
                        child: _isJoint
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const SizedBox(height: 12),
                                  _SectionMultiPicker(
                                    ownSectionId: ownSectionId,
                                    selectedIds: _selectedSectionIds,
                                    enabled: !isLoading,
                                    onChanged: (ids) => setState(
                                        () => _selectedSectionIds = ids),
                                  ),
                                  const SizedBox(height: 8),
                                ],
                              )
                            : const SizedBox.shrink(),
                      ),
                      const SizedBox(height: 16),
                    ] else if (!isDirector && widget.activity.isJoint) ...[
                      // Read-only info chip for non-directors viewing a joint activity
                      _JointActivityReadOnlyBadge(activity: widget.activity),
                      const SizedBox(height: 24),
                    ],

                    ActivityAudienceSection(
                      sections:
                          ref.watch(clubSectionsForActivityProvider).value ??
                              const [],
                      ownSectionId: widget.activity.clubSectionId,
                      isJoint: _isJoint,
                      selectedSectionIds: _selectedSectionIds,
                      audience: _audience,
                      selectedClassIds: _selectedClassIds,
                      onAudience: (value) => setState(() => _audience = value),
                      onClasses: (ids) =>
                          setState(() => _selectedClassIds = ids),
                    ),
                    const SizedBox(height: 24),

                    // ── Sección: Lugar y tiempo ───────────────────────────────
                    ActivitySectionHeader(
                      icon: HugeIcons.strokeRoundedLocation01,
                      label: 'activities.form.section_place_time'.tr(),
                    ),
                    const SizedBox(height: 12),

                    // Selector de ubicación (abre el mapa) *. Una actividad
                    // virtual no tiene lugar en el mapa.
                    if (!_isVirtual) ...[
                      ActivityLocationPickerField(
                        result: _selectedLocation,
                        hasError: _locationTouched && _selectedLocation == null,
                        enabled: !isLoading,
                        onTap: isLoading ? null : _openLocationPicker,
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Fecha de inicio
                    ActivityDatePickerField(
                      label: '${'activities.form.date_label'.tr()} *',
                      value: _activityDate,
                      enabled: !isLoading,
                      onTap: isLoading ? null : _pickActivityDate,
                      errorText: _locationTouched && _activityDate == null
                          ? 'activities.form.error_no_date'.tr()
                          : null,
                    ),
                    const SizedBox(height: 16),

                    // Hora
                    SacTextField(
                      controller: _timeController,
                      label: 'activities.form.time_label'.tr(),
                      hint: '09:00',
                      prefixIcon: HugeIcons.strokeRoundedClock01,
                      readOnly: true,
                      enabled: !isLoading,
                      onTap: isLoading ? null : _pickTime,
                      suffix: SacPressable(
                        listenOnly: true,
                        child: IconButton(
                          enableFeedback: false,
                          icon: HugeIcon(
                            icon: HugeIcons.strokeRoundedClock01,
                            size: 18,
                            color: SacAccent.of(context).color,
                          ),
                          onPressed: isLoading ? null : _pickTime,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Fecha de fin (opcional)
                    ActivityDatePickerField(
                      label: 'activities.form.end_date_label'.tr(),
                      value: _activityEndDate,
                      enabled: !isLoading && _activityDate != null,
                      onTap: (isLoading || _activityDate == null)
                          ? null
                          : _pickActivityEndDate,
                      onClear: _activityEndDate == null
                          ? null
                          : () => setState(() => _activityEndDate = null),
                    ),
                    const SizedBox(height: 24),

                    // ── Sección: Modalidad ────────────────────────────────────
                    ActivitySectionHeader(
                      icon: HugeIcons.strokeRoundedComputerVideoCall,
                      label: 'activities.form.section_modality'.tr(),
                    ),
                    const SizedBox(height: 12),

                    // Plataforma (presencial / virtual)
                    ActivitySegmentedSelector<int>(
                      label: 'activities.form.modality_label'.tr(),
                      value: _selectedPlatform,
                      options: [
                        ActivitySegmentOption(
                            value: 0,
                            label: 'activities.form.modality_in_person'.tr()),
                        ActivitySegmentOption(
                            value: 1,
                            label: 'activities.form.modality_virtual'.tr()),
                      ],
                      onChanged: isLoading
                          ? null
                          : (v) => setState(() {
                                _selectedPlatform = v;
                                if (v == 0) _pickedImageFile = null;
                              }),
                    ),
                    const SizedBox(height: 16),

                    // Campos solo para virtual
                    AnimatedSize(
                      duration: SacMotion.reduceMotionOf(context)
                          ? SacMotion.reducedSize
                          : SacMotion.standard,
                      curve: SacMotion.easeInOut,
                      child: _selectedPlatform == 1
                          ? Column(
                              children: [
                                SacTextField(
                                  controller: _linkMeetController,
                                  label: 'activities.form.link_meet_label'.tr(),
                                  hint: 'activities.form.link_meet_hint'.tr(),
                                  prefixIcon:
                                      HugeIcons.strokeRoundedComputerVideoCall,
                                  keyboardType: TextInputType.url,
                                  enabled: !isLoading,
                                ),
                                const SizedBox(height: 16),
                                ActivityImagePicker(
                                  localImagePath: _pickedImageFile?.path,
                                  networkImageUrl: _pickedImageFile == null
                                      ? widget.activity.image
                                      : null,
                                  isUploading: _isUploadingImage,
                                  enabled: !isLoading,
                                  onPickGallery: () =>
                                      _pickImage(ImageSource.gallery),
                                  onPickCamera: () =>
                                      _pickImage(ImageSource.camera),
                                ),
                                const SizedBox(height: 16),
                              ],
                            )
                          : const SizedBox.shrink(),
                    ),
                    const SizedBox(height: 8),

                    // ── Botón guardar ─────────────────────────────────────────
                    SacButton.primary(
                      text: 'activities.edit.save_button'.tr(),
                      icon: HugeIcons.strokeRoundedFloppyDisk,
                      isLoading: isLoading,
                      isEnabled: !isLoading,
                      onPressed: _handleSave,
                    ),
                    const SizedBox(height: 32),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Toggle de actividad conjunta (editable — solo directores)
// ─────────────────────────────────────────────────────────────────────────────

class _JointActivityToggle extends StatelessWidget {
  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  const _JointActivityToggle({
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusSM),
        border: Border.all(
          color: value
              ? SacAccent.of(context).color.withValues(alpha: 0.4)
              : c.border,
          width: value ? 1.5 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: c.shadow,
            offset: const Offset(0, 3),
            blurRadius: 12,
          ),
        ],
      ),
      child: SacPressable(
        listenOnly: true,
        child: Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              enableFeedback: false,
              value: value,
              onChanged: enabled ? onChanged : null,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              title: Text(
                'activities.form.joint_toggle_title'.tr(),
                style: TextStyle(
                  fontSize: SacFontSize.titleSmall,
                  fontWeight: FontWeight.w600,
                  color: c.text,
                ),
              ),
              subtitle: Text(
                'activities.form.joint_toggle_subtitle'.tr(),
                style: TextStyle(
                  fontSize: SacFontSize.bodySmall,
                  color: c.textSecondary,
                ),
              ),
              secondary: Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: value ? SacAccent.of(context).light : c.surfaceVariant,
                  borderRadius: BorderRadius.circular(AppTheme.radiusXS),
                ),
                child: HugeIcon(
                  icon: HugeIcons.strokeRoundedUserGroup,
                  size: 18,
                  color: value ? SacAccent.of(context).color : c.textTertiary,
                ),
              ),
            )),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Picker de secciones para actividades conjuntas (editable — solo directores)
// ─────────────────────────────────────────────────────────────────────────────

class _SectionMultiPicker extends ConsumerWidget {
  final int ownSectionId;
  final Set<int> selectedIds;
  final bool enabled;
  final ValueChanged<Set<int>> onChanged;

  const _SectionMultiPicker({
    required this.ownSectionId,
    required this.selectedIds,
    required this.enabled,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sectionsAsync = ref.watch(clubSectionsForActivityProvider);
    final c = context.sac;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'activities.form.sections_title'.tr(),
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
        ),
        const SizedBox(height: 6),
        Text(
          'activities.form.sections_hint'.tr(),
          style: TextStyle(
            fontSize: SacFontSize.bodySmall,
            color: c.textSecondary,
          ),
        ),
        const SizedBox(height: 10),
        sectionsAsync.when(
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: SacLoadingSmall(),
          ),
          error: (_, __) => Text(
            'activities.form.sections_error_load'.tr(),
            style: TextStyle(
              fontSize: SacFontSize.bodySmall,
              color: c.textSecondary,
            ),
          ),
          data: (sections) {
            if (sections.isEmpty) {
              return Text(
                'activities.form.sections_empty'.tr(),
                style: TextStyle(
                    fontSize: SacFontSize.bodySmall, color: c.textSecondary),
              );
            }
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: sections.map((section) {
                final isOwn = section.clubSectionId == ownSectionId;
                final isSelected =
                    selectedIds.contains(section.clubSectionId) || isOwn;
                final label =
                    section.clubTypeName ?? 'Sección ${section.clubSectionId}';

                return SacFilterChip(
                  label: label,
                  selected: isSelected,
                  icon: isOwn ? HugeIcons.strokeRoundedStar : null,
                  onTap: enabled && !isOwn
                      ? () {
                          final updated = Set<int>.from(selectedIds);
                          updated.add(ownSectionId);
                          if (isSelected) {
                            updated.remove(section.clubSectionId);
                          } else {
                            updated.add(section.clubSectionId);
                          }
                          onChanged(updated);
                        }
                      : null,
                );
              }).toList(),
            );
          },
        ),
        if (selectedIds.length < 2) ...[
          const SizedBox(height: 6),
          Text(
            'activities.form.sections_min_hint'.tr(),
            style: TextStyle(
              fontSize: SacFontSize.labelSmall,
              color: AppColors.error,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Badge de solo lectura para actividades conjuntas (no directores)
// ─────────────────────────────────────────────────────────────────────────────

class _JointActivityReadOnlyBadge extends StatelessWidget {
  final Activity activity;

  const _JointActivityReadOnlyBadge({required this.activity});

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final theme = Theme.of(context);

    // Collect participating section names from instances
    final sectionNames = activity.instances
            ?.map((i) => i.clubTypeName ?? 'Sección ${i.clubSectionId}')
            .toList() ??
        const <String>[];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: SacAccent.of(context).light,
        borderRadius: BorderRadius.circular(AppTheme.radiusSM),
        border: Border.all(
          color: SacAccent.of(context).color.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: SacAccent.of(context).color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(AppTheme.radiusXS),
            ),
            child: HugeIcon(
              icon: HugeIcons.strokeRoundedUserGroup,
              size: 18,
              color: SacAccent.of(context).color,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'activities.edit.joint_badge_title'.tr(),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: SacAccent.of(context).dark,
                  ),
                ),
                if (sectionNames.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: sectionNames
                        .map(
                          (name) => Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: c.surface,
                              borderRadius:
                                  BorderRadius.circular(AppTheme.radiusLG),
                              border: Border.all(
                                color: SacAccent.of(context)
                                    .color
                                    .withValues(alpha: 0.4),
                              ),
                            ),
                            child: Text(
                              name,
                              style: TextStyle(
                                fontSize: SacFontSize.bodySmall,
                                fontWeight: FontWeight.w500,
                                color: SacAccent.of(context).dark,
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ] else ...[
                  const SizedBox(height: 4),
                  Text(
                    'activities.edit.joint_badge_fallback'.tr(),
                    style: TextStyle(
                      fontSize: SacFontSize.bodySmall,
                      color: c.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
