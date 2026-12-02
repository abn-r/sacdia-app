import 'dart:async';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:sacdia_app/core/widgets/sac_pressable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:sacdia_app/core/animations/motion_tokens.dart';
import 'package:sacdia_app/core/theme/app_colors.dart';
import 'package:sacdia_app/core/theme/sac_accent.dart';
import 'package:sacdia_app/core/theme/sac_colors.dart';
import 'package:sacdia_app/core/widgets/sac_button.dart';
import 'package:sacdia_app/core/widgets/sac_filter_chip.dart';
import 'package:sacdia_app/core/widgets/sac_text_field.dart';
import 'package:sacdia_app/core/widgets/sac_top_bar.dart';
import 'package:sacdia_app/core/widgets/sac_snack_bar.dart';
import 'package:sacdia_app/features/post_registration/presentation/widgets/bottom_sheet_picker.dart';
import 'package:sacdia_app/providers/catalogs_provider.dart';
import '../../domain/entities/create_activity_request.dart';
import '../../domain/entities/activity_series.dart';
import '../../domain/entities/recurrence_rule.dart';
import '../providers/activities_providers.dart';
import '../utils/activity_place.dart';
import '../widgets/activity_form_widgets.dart';
import '../widgets/activity_audience_section.dart';
import '../widgets/activity_series_form_section.dart';
import 'location_picker_view.dart';
import '../../../auth/domain/utils/authorization_utils.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import 'package:sacdia_app/core/animations/page_transitions.dart';
import 'package:sacdia_app/core/widgets/sac_date_picker.dart';
import 'package:sacdia_app/core/theme/app_theme.dart';
import 'package:sacdia_app/core/widgets/sac_loading.dart';

/// Vista para crear una nueva actividad en el club.
///
/// Expone todos los campos requeridos y opcionales del endpoint
/// POST /api/v1/clubs/:clubId/activities.
///
/// El picker de "Tipo de club" fue eliminado — el backend deriva `club_type_id`
/// desde la sección del usuario autenticado.
///
/// Solo los directores pueden crear actividades conjuntas (is_joint). Cuando
/// el toggle está activo, se muestra un picker de secciones usando SacFilterChip.
class CreateActivityView extends ConsumerStatefulWidget {
  /// ID del club al que pertenece la actividad.
  final int clubId;

  /// ID de la sección del club (club_sections) a la que pertenece la actividad.
  final int clubSectionId;

  const CreateActivityView({
    super.key,
    required this.clubId,
    required this.clubSectionId,
  });

  @override
  ConsumerState<CreateActivityView> createState() => _CreateActivityViewState();
}

class _CreateActivityViewState extends ConsumerState<CreateActivityView> {
  final _formKey = GlobalKey<FormState>();
  final _nameFieldKey = GlobalKey();

  // Controladores de texto
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  // _imageController is kept for internal sync with the uploaded URL
  final _imageController = TextEditingController();
  final _timeController = TextEditingController(text: '09:00');
  final _linkMeetController = TextEditingController();

  // Ubicación seleccionada desde el mapa
  LocationPickerResult? _selectedLocation;
  // Flag para marcar que el usuario intentó guardar sin seleccionar ubicación
  bool _locationTouched = false;

  // Fechas de la actividad
  DateTime? _activityDate;
  DateTime? _activityEndDate;

  // Valores de picker / selector
  int _selectedPlatform = 0; // 0 = Presencial, 1 = Virtual

  /// A virtual activity has no place on the map.
  bool get _isVirtual => _selectedPlatform == kActivityPlatformVirtual;
  int _selectedActivityType = 1; // 1 = Regular, 2 = Especial, 3 = Camporee
  String? _selectedActivityTypeName;

  // Image state: file picked locally (upload happens after activity creation)
  XFile? _pickedImageFile;
  bool _isUploadingImage = false;

  // Joint activity state
  bool _isJoint = false;
  Set<int> _selectedSectionIds = {};
  String _audience = 'all';
  Set<int> _selectedClassIds = {};

  bool _repeat = false;
  String _repeatKind = 'weekly';
  int _weekday = DateTime.sunday;
  int _intervalDays = 7;
  DateTime? _until;
  Timer? _previewTimer;
  bool _previewLoading = false;
  ActivitySeriesPreview? _preview;

  @override
  void dispose() {
    _previewTimer?.cancel();
    _nameController.dispose();
    _descriptionController.dispose();
    _imageController.dispose();
    _timeController.dispose();
    _linkMeetController.dispose();
    super.dispose();
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  DateTime _today() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  DateTime _yearEnd() {
    final year = ref.read(currentEcclesiasticalYearProvider).value;
    final end = year?.endDate.toLocal();
    if (end == null) {
      final now = DateTime.now();
      return DateTime(now.year, 12, 31);
    }
    return DateTime(end.year, end.month, end.day);
  }

  Future<void> _pickActivityDate() async {
    final today = _today();
    final last = _yearEnd();
    final initial = _activityDate ?? today;
    final picked = await showSacDatePicker(
      context: context,
      initialDate: initial.isBefore(today)
          ? today
          : (initial.isAfter(last) ? last : initial),
      firstDate: today,
      lastDate: last.isBefore(today) ? today : last,
      locale: const Locale('es'),
    );
    if (picked != null && mounted) {
      setState(() {
        _activityDate = picked;
        if (_activityEndDate != null && _activityEndDate!.isBefore(picked)) {
          _activityEndDate = null;
        }
      });
      _schedulePreview();
    }
  }

  Future<void> _pickActivityEndDate() async {
    final today = _today();
    final last = _yearEnd();
    final minDate = _activityDate ?? today;
    final picked = await showSacDatePicker(
      context: context,
      initialDate: _activityEndDate ?? minDate,
      firstDate: minDate,
      lastDate: last.isBefore(minDate) ? minDate : last,
      locale: const Locale('es'),
    );
    if (picked != null && mounted) {
      setState(() => _activityEndDate = picked);
      _schedulePreview();
    }
  }

  Future<void> _pickUntil() async {
    final today = _today();
    final last = _yearEnd();
    final minDate = _activityDate ?? today;
    final picked = await showSacDatePicker(
      context: context,
      initialDate: _until ?? last,
      firstDate: minDate,
      lastDate: last.isBefore(minDate) ? minDate : last,
      locale: const Locale('es'),
    );
    if (picked != null && mounted) {
      setState(() => _until = picked);
      _schedulePreview();
    }
  }

  void _schedulePreview() {
    _previewTimer?.cancel();
    if (!_repeat || _activityDate == null) {
      setState(() {
        _preview = null;
        _previewLoading = false;
      });
      return;
    }
    setState(() => _previewLoading = true);
    _previewTimer = Timer(const Duration(milliseconds: 350), () async {
      if (!mounted) return;
      final request = _buildRequest();
      final preview = await ref
          .read(createActivitySeriesNotifierProvider.notifier)
          .preview(clubId: widget.clubId, request: request);
      if (!mounted) return;
      setState(() {
        _preview = preview;
        _previewLoading = false;
      });
    });
  }

  RecurrenceRule _recurrence() {
    if (_repeatKind == 'interval') {
      return RecurrenceRule.interval(days: _intervalDays, until: _until);
    }
    return RecurrenceRule.weekly(weekday: _weekday, until: _until);
  }

  CreateActivityRequest _buildRequest({bool withRecurrence = true}) {
    final place = activityPlaceFields(
      platform: _selectedPlatform,
      location: _selectedLocation,
    );
    return CreateActivityRequest(
      name: _nameController.text.trim().isEmpty
          ? 'Serie'
          : _nameController.text.trim(),
      description: _descriptionController.text.trim().isEmpty
          ? null
          : _descriptionController.text.trim(),
      lat: place?.lat ?? 0,
      long: place?.long ?? 0,
      activityTime: _timeController.text.trim().isEmpty
          ? '09:00'
          : _timeController.text.trim(),
      activityPlace: place?.place ?? 'place',
      image: null,
      platform: _selectedPlatform,
      activityTypeId: _selectedActivityType,
      linkMeet: _linkMeetController.text.trim().isEmpty
          ? null
          : _linkMeetController.text.trim(),
      clubSectionId: widget.clubSectionId,
      activityDate: _activityDate,
      activityEndDate: _repeat ? null : _activityEndDate,
      clubSectionIds: _isJoint ? _selectedSectionIds.toList() : null,
      audience: _audience,
      classes: _audience == 'classes' ? _selectedClassIds.toList() : null,
      recurrence: withRecurrence && _repeat ? _recurrence() : null,
    );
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
      _schedulePreview();
    }
  }

  Future<void> _pickAndUploadImage(ImageSource source) async {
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
    // Marcar ubicación como tocada para mostrar error si falta
    setState(() => _locationTouched = true);

    // Validar formulario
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

    if (_activityDate == null) {
      _showError(_repeat
          ? 'activities.series.date_required'.tr()
          : 'activities.form.error_no_date'.tr());
      return;
    }

    // Para actividades virtuales se requiere imagen
    if (_selectedPlatform == 1 && _pickedImageFile == null) {
      _showError('activities.form.error_virtual_no_image'.tr());
      return;
    }

    // Validar secciones para actividades conjuntas
    if (_isJoint && _selectedSectionIds.length < 2) {
      _showError('activities.form.error_joint_min_sections'.tr());
      return;
    }

    if (_audience == 'classes' && _selectedClassIds.isEmpty) {
      _showError('activities.form.audience_classes_required'.tr());
      return;
    }

    final clubSectionIds = _isJoint ? _selectedSectionIds.toList() : null;
    final request = CreateActivityRequest(
      name: _nameController.text.trim(),
      description: _descriptionController.text.trim().isEmpty
          ? null
          : _descriptionController.text.trim(),
      lat: place.lat,
      long: place.long,
      activityTime: _timeController.text.trim().isEmpty
          ? '09:00'
          : _timeController.text.trim(),
      activityPlace: place.place,
      image: null,
      platform: _selectedPlatform,
      activityTypeId: _selectedActivityType,
      linkMeet: _linkMeetController.text.trim().isEmpty
          ? null
          : _linkMeetController.text.trim(),
      clubSectionId: widget.clubSectionId,
      activityDate: _activityDate,
      activityEndDate: _repeat ? null : _activityEndDate,
      clubSectionIds: clubSectionIds,
      audience: _audience,
      classes: _audience == 'classes' ? _selectedClassIds.toList() : null,
      recurrence: _repeat ? _recurrence() : null,
    );

    late final bool success;
    List<int> createdIds = [];

    if (_repeat) {
      final seriesNotifier =
          ref.read(createActivitySeriesNotifierProvider.notifier);
      success = await seriesNotifier.create(
        clubId: widget.clubId,
        request: request,
      );
      createdIds =
          ref.read(createActivitySeriesNotifierProvider).result?.activityIds ??
              [];
    } else {
      final notifier = ref.read(createActivityNotifierProvider.notifier);
      success = await notifier.create(
        clubId: widget.clubId,
        request: request,
      );
      final created = ref.read(createActivityNotifierProvider).createdActivity;
      if (created != null) createdIds = [created.id];
    }

    if (!mounted) return;
    if (!success) return;

    if (_pickedImageFile != null && createdIds.isNotEmpty) {
      setState(() => _isUploadingImage = true);
      final uploadSuccess =
          await ref.read(activityImageUploadNotifierProvider.notifier).upload(
                activityId: createdIds.first,
                imageFile: File(_pickedImageFile!.path),
              );
      if (uploadSuccess && createdIds.length > 1) {
        final url = ref.read(activityImageUploadNotifierProvider).value;
        if (url != null) {
          for (final id in createdIds.skip(1)) {
            await ref.read(updateActivityNotifierProvider.notifier).update(
                  activityId: id,
                  image: url,
                );
          }
        }
      }
      if (mounted) setState(() => _isUploadingImage = false);
      if (!mounted) return;
      if (!uploadSuccess) {
        final error = ref.read(activityImageUploadNotifierProvider).error;
        SacSnackBar.show(
            context,
            'activities.create.success_image_error'.tr(
              namedArgs: {'error': error?.toString() ?? tr('common.error')},
            ),
            isError: true);
      }
    }

    if (!mounted) return;

    ref.invalidate(clubActivitiesProvider);

    final count = _repeat
        ? (ref
                .read(createActivitySeriesNotifierProvider)
                .result
                ?.createdCount ??
            createdIds.length)
        : 1;
    SacSnackBar.show(
        context,
        _repeat
            ? 'activities.series.created'.tr(namedArgs: {'count': '$count'})
            : 'activities.create.success'.tr(),
        isSuccess: true);

    Navigator.of(context).pop(true);
  }

  void _showError(String message) {
    SacSnackBar.show(context, message, isError: true);
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final createState = ref.watch(createActivityNotifierProvider);
    final seriesState = ref.watch(createActivitySeriesNotifierProvider);
    final activityTypesAsync = ref.watch(activityTypesProvider);
    final sectionsAsync = ref.watch(clubSectionsForActivityProvider);
    final c = context.sac;
    final isLoading =
        createState.isLoading || seriesState.isLoading || _isUploadingImage;
    final activityTypeItems = activityTypesAsync.maybeWhen(
      data: (activityTypes) => activityTypes
          .map((t) => PickerItem(id: t.activityTypeId, name: t.name))
          .toList(),
      orElse: () => const <PickerItem>[],
    );

    // Only the active director can create joint activities
    // (`club.active_director`, calculated by the server).
    final isDirector = hasCapability(
      ref.watch(authNotifierProvider.select((v) => v.value)),
      'club.active_director',
    );

    // Mostrar error del notifier si hay uno nuevo
    ref.listen<CreateActivityState>(
      createActivityNotifierProvider,
      (previous, next) {
        if (next.errorMessage != null &&
            next.errorMessage != previous?.errorMessage) {
          _showError(next.errorMessage!);
        }
      },
    );
    ref.listen<CreateActivitySeriesState>(
      createActivitySeriesNotifierProvider,
      (previous, next) {
        if (next.errorMessage != null &&
            next.errorMessage != previous?.errorMessage) {
          _showError(next.errorMessage!);
        }
      },
    );

    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: c.background,
      appBar: SacTopBar(
          title: 'activities.create.title'.tr(),
          automaticallyImplyLeading: !isLoading,
          frosted: true),
      body: SacFrostedVeil(
        child: Builder(
          builder: (context) => Form(
            key: _formKey,
            // SingleChildScrollView + Column (not ListView): a lazy ListView
            // disposes off-screen fields, so validate() would skip them.
            child: SingleChildScrollView(
              padding:
                  SacTopBar.paddingBelowBar(context, const EdgeInsets.all(20)),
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
                    // Sin elección explícita se envía el tipo por defecto
                    // (Regular): mostrarlo en lugar del placeholder.
                    selectedName: _selectedActivityTypeName ??
                        activityTypeItems
                            .where((i) => i.id == _selectedActivityType)
                            .firstOrNull
                            ?.name,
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

                  // ── Sección: Actividad conjunta (solo directores) ─────────
                  if (isDirector) ...[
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
                            // Reset selection when disabling joint mode
                            _selectedSectionIds = {};
                          } else {
                            // Pre-select own section
                            _selectedSectionIds = {widget.clubSectionId};
                          }
                        });
                      },
                    ),
                    AnimatedSize(
                      duration: SacMotion.reduceMotionOf(context)
                          ? Duration.zero
                          : SacMotion.standard,
                      curve: SacMotion.easeInOut,
                      child: _isJoint
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: 12),
                                _SectionMultiPicker(
                                  clubId: widget.clubId,
                                  ownSectionId: widget.clubSectionId,
                                  selectedIds: _selectedSectionIds,
                                  enabled: !isLoading,
                                  onChanged: (ids) =>
                                      setState(() => _selectedSectionIds = ids),
                                ),
                                const SizedBox(height: 8),
                              ],
                            )
                          : const SizedBox.shrink(),
                    ),
                    const SizedBox(height: 16),
                  ],

                  ActivityAudienceSection(
                    sections: sectionsAsync.value ?? const [],
                    ownSectionId: widget.clubSectionId,
                    isJoint: _isJoint,
                    selectedSectionIds: _selectedSectionIds,
                    audience: _audience,
                    selectedClassIds: _selectedClassIds,
                    onAudience: (value) => setState(() => _audience = value),
                    onClasses: (ids) => setState(() => _selectedClassIds = ids),
                  ),
                  const SizedBox(height: 24),

                  // ── Sección: Lugar y tiempo ───────────────────────────────
                  ActivitySectionHeader(
                    icon: HugeIcons.strokeRoundedLocation01,
                    label: 'activities.form.section_place_time'.tr(),
                  ),
                  const SizedBox(height: 12),

                  // Selector de ubicación (tappable — abre el mapa) *. Una
                  // actividad virtual no tiene lugar en el mapa.
                  if (!_isVirtual) ...[
                    ActivityLocationPickerField(
                      result: _selectedLocation,
                      hasError: _locationTouched && _selectedLocation == null,
                      enabled: !isLoading,
                      onTap: isLoading ? null : _openLocationPicker,
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Fecha de inicio (obligatoria: sin fecha la actividad no
                  // aparece en el calendario).
                  ActivityDatePickerField(
                    label: _repeat
                        ? '${'activities.series.first_date'.tr()} *'
                        : '${'activities.form.date_label'.tr()} *',
                    value: _activityDate,
                    enabled: !isLoading,
                    onTap: isLoading ? null : _pickActivityDate,
                    errorText: _locationTouched && _activityDate == null
                        ? (_repeat
                            ? 'activities.series.date_required'.tr()
                            : 'activities.form.error_no_date'.tr())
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

                  // Fecha de fin solo en una actividad suelta. En serie, el límite
                  // es «Repetir hasta».
                  AnimatedSize(
                    duration: SacMotion.reduceMotionOf(context)
                        ? Duration.zero
                        : SacMotion.standard,
                    curve: SacMotion.easeInOut,
                    alignment: Alignment.topCenter,
                    child: _repeat
                        ? const SizedBox(width: double.infinity)
                        : Column(
                            children: [
                              ActivityDatePickerField(
                                label: 'activities.form.end_date_label'.tr(),
                                value: _activityEndDate,
                                enabled: !isLoading && _activityDate != null,
                                onTap: (isLoading || _activityDate == null)
                                    ? null
                                    : _pickActivityEndDate,
                                onClear: _activityEndDate == null
                                    ? null
                                    : () =>
                                        setState(() => _activityEndDate = null),
                              ),
                              const SizedBox(height: 24),
                            ],
                          ),
                  ),

                  ActivitySectionHeader(
                    icon: HugeIcons.strokeRoundedRefresh,
                    label: 'activities.series.section_title'.tr(),
                  ),
                  const SizedBox(height: 8),
                  ActivitySeriesFormSection(
                    enabled: !isLoading,
                    repeat: _repeat,
                    onRepeatChanged: (value) {
                      setState(() {
                        _repeat = value;
                        _until ??= _yearEnd();
                        if (value) _activityEndDate = null;
                      });
                      _schedulePreview();
                    },
                    kind: _repeatKind,
                    onKindChanged: (value) {
                      setState(() => _repeatKind = value);
                      _schedulePreview();
                    },
                    weekday: _weekday,
                    onWeekdayChanged: (value) {
                      setState(() => _weekday = value);
                      _schedulePreview();
                    },
                    intervalDays: _intervalDays,
                    onIntervalDaysChanged: (value) {
                      setState(() => _intervalDays = value);
                      _schedulePreview();
                    },
                    until: _until,
                    onPickUntil: isLoading ? null : _pickUntil,
                    onClearUntil: () {
                      setState(() => _until = null);
                      _schedulePreview();
                    },
                    preview: _preview,
                    previewLoading: _previewLoading,
                    previewError: seriesState.previewError,
                  ),
                  const SizedBox(height: 24),

                  // ── Sección: Modalidad ────────────────────────────────────
                  ActivitySectionHeader(
                    icon: HugeIcons.strokeRoundedComputerVideoCall,
                    label: 'activities.form.section_modality'.tr(),
                  ),
                  const SizedBox(height: 12),

                  // Plataforma (presencial / virtual) — always visible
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
                              // Reset image when switching to presencial
                              if (v == 0) {
                                _pickedImageFile = null;
                                _imageController.clear();
                              }
                            }),
                  ),
                  const SizedBox(height: 16),

                  // Virtual-only fields (animated in/out)
                  AnimatedSize(
                    duration: SacMotion.reduceMotionOf(context)
                        ? Duration.zero
                        : SacMotion.standard,
                    curve: SacMotion.easeInOut,
                    child: _selectedPlatform == 1
                        ? Column(
                            children: [
                              // Link videoconferencia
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
                              // Image picker
                              ActivityImagePicker(
                                localImagePath: _pickedImageFile?.path,
                                isUploading: _isUploadingImage,
                                enabled: !isLoading,
                                onPickGallery: () =>
                                    _pickAndUploadImage(ImageSource.gallery),
                                onPickCamera: () =>
                                    _pickAndUploadImage(ImageSource.camera),
                              ),
                              const SizedBox(height: 16),
                            ],
                          )
                        : const SizedBox.shrink(),
                  ),
                  const SizedBox(height: 8),

                  // ── Botón de guardar ──────────────────────────────────────
                  SacButton.primary(
                    text: _repeat
                        ? 'activities.series.create_many'.tr(
                            namedArgs: {'count': '${_preview?.count ?? 0}'},
                          )
                        : 'activities.create.save_button'.tr(),
                    icon: HugeIcons.strokeRoundedCalendarAdd01,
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
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Toggle de actividad conjunta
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
// Picker de secciones para actividades conjuntas
// ─────────────────────────────────────────────────────────────────────────────

class _SectionMultiPicker extends ConsumerWidget {
  final int clubId;
  final int ownSectionId;
  final Set<int> selectedIds;
  final bool enabled;
  final ValueChanged<Set<int>> onChanged;

  const _SectionMultiPicker({
    required this.clubId,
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
