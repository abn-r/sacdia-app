import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:sacdia_app/core/widgets/sac_pressable.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:sacdia_app/core/theme/sac_accent.dart';
import 'package:sacdia_app/core/theme/app_theme.dart';
import 'package:sacdia_app/core/theme/sac_colors.dart';
import 'package:sacdia_app/core/widgets/sac_loading.dart';
import 'package:sacdia_app/core/utils/icon_helper.dart';
import 'package:sacdia_app/core/widgets/fixed_input_icon_slot.dart';
import 'package:sacdia_app/core/widgets/sac_sheet.dart';
import 'package:sacdia_app/core/utils/search_text.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Generic item model
// ─────────────────────────────────────────────────────────────────────────────

/// Minimal representation of an item shown in the picker sheet.
class PickerItem {
  final int id;
  final String name;
  final String? logoAsset;

  const PickerItem({
    required this.id,
    required this.name,
    this.logoAsset,
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// Helper — open the sheet and return the selected id (or null if dismissed)
// ─────────────────────────────────────────────────────────────────────────────

/// Shows the [BottomSheetPickerSheet] modally and returns the id of the item
/// that was tapped, or `null` if the user dismissed the sheet without picking.
Future<int?> showPickerSheet({
  required BuildContext context,
  required String title,
  required List<PickerItem> items,
  int? selectedId,
  String? searchHint,
  HugeIconData icon = HugeIcons.strokeRoundedListView,
}) {
  return showSacSheet<int>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => BottomSheetPickerSheet(
      title: title,
      items: items,
      selectedId: selectedId,
      searchHint: searchHint,
      icon: icon,
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// Tappable field widget
// ─────────────────────────────────────────────────────────────────────────────

/// A tappable container that looks like a form field and opens a
/// [BottomSheetPickerSheet] when tapped.
///
/// Designed to replace `SacDropdownField` / `CascadingDropdown` with the
/// bottom-sheet pattern already used in the emergency contacts form.
class PickerField extends StatelessWidget {
  /// Field label shown above the tappable container.
  final String label;

  /// Placeholder shown inside the field when nothing is selected.
  final String hint;

  /// Currently selected item's display name. `null` means nothing selected.
  final String? selectedName;

  /// Icon shown on the left side of the field.
  final HugeIconData icon;

  /// Optional logo shown before [selectedName]. Falls back to [icon].
  final String? selectedLogoAsset;

  /// Called when the user taps the field (and enabled is true).
  final VoidCallback? onTap;

  /// Whether the field is interactive. When false it renders in a muted style.
  final bool enabled;

  /// Whether the field is in a loading state (shows a spinner).
  final bool isLoading;

  /// Whether to show the dropdown chevron.
  final bool showChevron;

  const PickerField({
    super.key,
    required this.label,
    required this.hint,
    required this.icon,
    this.selectedLogoAsset,
    this.selectedName,
    this.onTap,
    this.enabled = true,
    this.isLoading = false,
    this.showChevron = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasValue = selectedName != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        GestureDetector(
          onTap: (enabled && !isLoading) ? onTap : null,
          child: Container(
            decoration: BoxDecoration(
              color: enabled ? context.sac.surface : context.sac.surfaceVariant,
              boxShadow: [
                BoxShadow(
                  color: context.sac.shadow,
                  offset: const Offset(0, 3),
                  blurRadius: 20,
                ),
              ],
              borderRadius: BorderRadius.circular(AppTheme.radiusSM),
              border: Border.all(
                color: context.sac.border,
                width: 1,
              ),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
            child: Row(
              children: [
                selectedLogoAsset != null
                    ? _PickerLogo(
                        assetPath: selectedLogoAsset!,
                        isSelected: hasValue,
                        fallbackIcon: icon,
                      )
                    : HugeIcon(
                        icon: icon,
                        size: 20,
                        color: hasValue
                            ? SacAccent.of(context).color
                            : context.sac.textSecondary,
                      ),
                const SizedBox(width: 12),
                Expanded(
                  child: isLoading
                      ? SizedBox(
                          height: 20,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: SizedBox(
                              width: 18,
                              height: 18,
                              child: SacLoadingSmall(),
                            ),
                          ),
                        )
                      : Text(
                          hasValue ? selectedName! : hint,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: hasValue
                                ? context.sac.text
                                : context.sac.textTertiary,
                          ),
                        ),
                ),
                if (showChevron)
                  HugeIcon(
                    icon: HugeIcons.strokeRoundedArrowDown01,
                    color: enabled
                        ? context.sac.textSecondary
                        : context.sac.textTertiary,
                    size: 22,
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Bottom sheet
// ─────────────────────────────────────────────────────────────────────────────

/// A modal bottom sheet with:
/// - drag handle
/// - title
/// - search text field
/// - scrollable list with icon, name, and checkmark for the selected item
/// - empty-state when no results match
///
/// Pops with the [PickerItem.id] of the tapped item (int) or null on dismiss.
class BottomSheetPickerSheet extends StatefulWidget {
  final String title;
  final List<PickerItem> items;
  final int? selectedId;
  final String? searchHint;
  final HugeIconData icon;

  const BottomSheetPickerSheet({
    super.key,
    required this.title,
    required this.items,
    this.selectedId,
    this.searchHint,
    this.icon = HugeIcons.strokeRoundedListView,
  });

  @override
  State<BottomSheetPickerSheet> createState() => _BottomSheetPickerSheetState();
}

class _BottomSheetPickerSheetState extends State<BottomSheetPickerSheet> {
  final _searchController = TextEditingController();
  List<PickerItem> _filtered = [];

  @override
  void initState() {
    super.initState();
    _filtered = widget.items;
    _searchController.addListener(_onSearch);
  }

  @override
  void dispose() {
    _searchController.removeListener(_onSearch);
    _searchController.dispose();
    super.dispose();
  }

  void _onSearch() {
    final query = _searchController.text.trim();
    setState(() {
      _filtered = query.isEmpty
          ? widget.items
          : widget.items
              .where((item) => matchesSearch(item.name, query))
              .toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final screenHeight = MediaQuery.of(context).size.height;

    return Container(
      constraints: BoxConstraints(maxHeight: screenHeight * 0.70),
      decoration: BoxDecoration(
        color: context.sac.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppTheme.radiusLG),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SacSheetHeader(title: widget.title),

          const Divider(height: 1),

          // Search field
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _searchController,
              autofocus: false,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintText: widget.searchHint ?? tr('common.search'),
                prefixIconConstraints: FixedInputIconSlot.constraints,
                prefixIcon: const FixedInputIconSlot(
                  icon: HugeIcons.strokeRoundedSearch01,
                  color: Colors.black,
                ),
                suffixIcon: _searchController.text.isNotEmpty
                    ? SacPressable(
                        listenOnly: true,
                        child: IconButton(
                          enableFeedback: false,
                          icon: const HugeIcon(
                              icon: HugeIcons.strokeRoundedCancel01, size: 18),
                          onPressed: () {
                            _searchController.clear();
                          },
                          splashRadius: 16,
                        ),
                      )
                    : null,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppTheme.radiusSM),
                  borderSide: BorderSide(color: context.sac.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppTheme.radiusSM),
                  borderSide: BorderSide(color: context.sac.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppTheme.radiusSM),
                  borderSide:
                      BorderSide(color: SacAccent.of(context).color, width: 2),
                ),
                filled: true,
                fillColor: context.sac.surfaceVariant,
              ),
            ),
          ),

          // List or empty state
          Flexible(
            child: _filtered.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        HugeIcon(
                          icon: HugeIcons.strokeRoundedSearchRemove,
                          size: 48,
                          color: context.sac.textTertiary,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          tr('common.no_results'),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: context.sac.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    // shrinkWrap removed: parent Flexible provides a bounded
                    // height constraint — ListView can scroll normally.
                    itemCount: _filtered.length,
                    itemBuilder: (_, index) {
                      final item = _filtered[index];
                      final isSelected = item.id == widget.selectedId;

                      return SacPressable(
                        listenOnly: true,
                        child: Material(
                            type: MaterialType.transparency,
                            child: ListTile(
                              enableFeedback: false,
                              minTileHeight: 48,
                              leading: item.logoAsset != null
                                  ? _PickerLogo(
                                      assetPath: item.logoAsset!,
                                      isSelected: isSelected,
                                      fallbackIcon: widget.icon,
                                    )
                                  : HugeIcon(
                                      icon: widget.icon,
                                      size: 22,
                                      color: isSelected
                                          ? SacAccent.of(context).color
                                          : context.sac.textSecondary,
                                    ),
                              title: Text(
                                item.name,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: isSelected
                                      ? SacAccent.of(context).color
                                      : context.sac.text,
                                  fontWeight: isSelected
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
                              ),
                              trailing: isSelected
                                  ? HugeIcon(
                                      icon: HugeIcons.strokeRoundedTick02,
                                      color: SacAccent.of(context).color,
                                      size: 20,
                                    )
                                  : null,
                              onTap: () => Navigator.of(context).pop(item.id),
                            )),
                      );
                    },
                  ),
          ),

          // Bottom safe-area padding
          SizedBox(height: MediaQuery.of(context).padding.bottom + 8),
        ],
      ),
    );
  }
}

class _PickerLogo extends StatelessWidget {
  final String assetPath;
  final bool isSelected;
  final HugeIconData fallbackIcon;

  const _PickerLogo({
    required this.assetPath,
    required this.isSelected,
    required this.fallbackIcon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 32,
      height: 32,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: isSelected
            ? SacAccent.of(context).color.withValues(alpha: 0.08)
            : context.sac.surfaceVariant,
        borderRadius: BorderRadius.circular(AppTheme.radiusXS),
        border: Border.all(
          color: isSelected
              ? SacAccent.of(context).color.withValues(alpha: 0.35)
              : context.sac.border,
        ),
      ),
      child: Image.asset(
        assetPath,
        fit: BoxFit.contain,
        excludeFromSemantics: true,
        errorBuilder: (_, __, ___) => HugeIcon(
          icon: fallbackIcon,
          size: 20,
          color: isSelected
              ? SacAccent.of(context).color
              : context.sac.textSecondary,
        ),
      ),
    );
  }
}
