import 'package:flutter/material.dart';
import 'package:sacdia_app/core/widgets/sac_pressable.dart';
import 'package:flutter/services.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:sacdia_app/core/theme/sac_colors.dart';
import 'package:sacdia_app/core/theme/app_theme.dart';
import 'package:sacdia_app/core/utils/icon_helper.dart';
import 'package:sacdia_app/core/widgets/fixed_input_icon_slot.dart';

class SacTextField extends StatefulWidget {
  final TextEditingController? controller;
  final String? label;
  final String? hint;

  /// Ayuda bajo el campo, fuera de la caja; el error la reemplaza.
  final String? helperText;

  /// Líneas máximas del texto de ayuda. Sin valor, envuelve las que necesite.
  final int? helperMaxLines;
  final bool obscureText;
  final String? Function(String?)? validator;
  final TextInputType keyboardType;
  final HugeIconData? prefixIcon;

  /// Texto fijo antes del valor (ej. `$` en montos).
  /// Compatible con [prefixIcon]; Material lo renderiza a la derecha del icono.
  final String? prefixText;

  /// Texto fijo después del valor (ej. `pts`, `kg`).
  final String? suffixText;

  final Widget? suffix;
  final void Function(String)? onChanged;
  final void Function(String)? onSubmitted;
  final VoidCallback? onEditingComplete;
  final TapRegionCallback? onTapOutside;
  final bool enabled;
  final bool readOnly;
  final int? maxLength;
  final int maxLines;
  final List<TextInputFormatter>? inputFormatters;
  final AutovalidateMode autovalidateMode;
  final FocusNode? focusNode;
  final TextInputAction? textInputAction;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? margin;
  final TextCapitalization textCapitalization;

  /// `false` para identificadores (usuario, código): sin autocorrección ni
  /// sugerencias.
  final bool autocorrect;

  /// Pistas de autocompletado del sistema (p. ej. `oneTimeCode` para que iOS
  /// ofrezca el código de verificación o el gestor de contraseñas).
  final Iterable<String>? autofillHints;

  final bool autofocus;

  const SacTextField({
    super.key,
    this.controller,
    this.label,
    this.hint,
    this.helperText,
    this.helperMaxLines,
    this.obscureText = false,
    this.validator,
    this.keyboardType = TextInputType.text,
    this.prefixIcon,
    this.prefixText,
    this.suffixText,
    this.suffix,
    this.onChanged,
    this.onSubmitted,
    this.onEditingComplete,
    this.onTapOutside,
    this.enabled = true,
    this.readOnly = false,
    this.maxLength,
    this.maxLines = 1,
    this.inputFormatters,
    this.autovalidateMode = AutovalidateMode.disabled,
    this.focusNode,
    this.textInputAction,
    this.onTap,
    this.margin,
    this.textCapitalization = TextCapitalization.none,
    this.autocorrect = true,
    this.autofillHints,
    this.autofocus = false,
  });

  @override
  State<SacTextField> createState() => _SacTextFieldState();
}

class _SacTextFieldState extends State<SacTextField> {
  late bool _obscureText;
  bool _hasError = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _obscureText = widget.obscureText;
  }

  /// Actualiza el estado de error manualmente
  void _updateError() {
    if (widget.validator != null) {
      setState(() {
        _errorMessage = widget.validator!(widget.controller?.text ?? '');
        _hasError = _errorMessage != null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      margin: widget.margin,
      child: FormField<String>(
        autovalidateMode: widget.autovalidateMode,
        validator: widget.validator != null
            ? (_) {
                _updateError();
                return _errorMessage;
              }
            : null,
        builder: (formFieldState) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Label externo arriba del campo
            if (widget.label != null) ...[
              Text(
                widget.label!,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
            ],

            // Contenedor con sombra y borde de error condicional
            Container(
              decoration: BoxDecoration(
                color: widget.enabled
                    ? context.sac.surface
                    : context.sac.surfaceVariant,
                boxShadow: [
                  BoxShadow(
                    color: context.sac.shadow,
                    offset: const Offset(0, 3),
                    blurRadius: 20,
                  ),
                ],
                borderRadius: BorderRadius.circular(AppTheme.radiusSM),
                border: _hasError
                    ? Border.all(color: theme.colorScheme.error, width: 1.5)
                    : null,
              ),
              clipBehavior: Clip.antiAlias,
              child: TextFormField(
                controller: widget.controller,
                obscureText: _obscureText,
                keyboardType: widget.keyboardType,
                onFieldSubmitted: widget.onSubmitted,
                onEditingComplete: widget.onEditingComplete,
                onTapOutside: widget.onTapOutside,
                enabled: widget.enabled,
                readOnly: widget.readOnly,
                maxLength: widget.maxLength,
                maxLines: widget.maxLines,
                inputFormatters: widget.inputFormatters,
                focusNode: widget.focusNode,
                textInputAction: widget.textInputAction,
                textCapitalization: widget.textCapitalization,
                autocorrect: widget.autocorrect,
                enableSuggestions: widget.autocorrect,
                autofillHints: widget.autofillHints,
                autofocus: widget.autofocus,
                onTap: widget.onTap,
                style: theme.textTheme.bodyMedium,
                autovalidateMode: AutovalidateMode.disabled,
                onChanged: (value) {
                  _updateError();
                  widget.onChanged?.call(value);
                },
                decoration: InputDecoration(
                  hintText: widget.hint,
                  counterText: widget.maxLength != null ? '' : null,
                  prefixText: widget.prefixText,
                  prefixStyle: theme.textTheme.bodyMedium?.copyWith(
                    color: context.sac.textSecondary,
                    fontWeight: FontWeight.w700,
                  ),
                  suffixText: widget.suffixText,
                  suffixStyle: theme.textTheme.bodyMedium?.copyWith(
                    color: context.sac.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                  // Bordes transparentes — el contenedor padre maneja el estilo visual
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppTheme.radiusSM),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppTheme.radiusSM),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppTheme.radiusSM),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
                  hintStyle: TextStyle(color: context.sac.textTertiary),
                  filled: true,
                  fillColor: widget.enabled
                      ? context.sac.surface
                      : context.sac.surfaceVariant,
                  prefixIcon: _buildPrefixIcon(),
                  prefixIconConstraints: widget.prefixIcon != null
                      ? FixedInputIconSlot.constraints
                      : null,
                  suffixIcon: _buildSuffixIcon(),
                  // Ocultar error interno — se muestra debajo del contenedor
                  errorStyle: const TextStyle(height: 0, fontSize: 0),
                ),
              ),
            ),

            // Mensaje de error debajo del contenedor
            if (_hasError && _errorMessage != null)
              Padding(
                padding: const EdgeInsets.only(top: 6, left: 6),
                child: Text(
                  _errorMessage!,
                  style: TextStyle(
                    color: theme.colorScheme.error,
                    fontSize: SacFontSize.bodySmall,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              )
            else if (widget.helperText != null)
              Padding(
                padding: const EdgeInsets.only(top: 6, left: 6),
                child: Text(
                  widget.helperText!,
                  maxLines: widget.helperMaxLines,
                  overflow: widget.helperMaxLines == null
                      ? null
                      : TextOverflow.ellipsis,
                  style: TextStyle(
                    color: context.sac.textSecondary,
                    fontSize: SacFontSize.bodySmall,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Construye el ícono de prefijo
  Widget? _buildPrefixIcon() {
    if (widget.prefixIcon == null) return null;

    return FixedInputIconSlot(
      icon: widget.prefixIcon!,
      color: context.sac.textSecondary,
    );
  }

  /// Construye el ícono de sufijo (toggle de contraseña o custom)
  Widget? _buildSuffixIcon() {
    // El hueco del sufijo mide al menos 48 x 48; sin centrarlo, un HugeIcon
    // suelto se estira hasta llenarlo.
    if (widget.suffix != null) {
      return Center(widthFactor: 1, heightFactor: 1, child: widget.suffix);
    }

    if (widget.obscureText) {
      return SacPressable(
        listenOnly: true,
        child: IconButton(
          enableFeedback: false,
          icon: HugeIcon(
            icon: _obscureText
                ? HugeIcons.strokeRoundedViewOffSlash
                : HugeIcons.strokeRoundedViewOff,
            size: 20,
            color: context.sac.textSecondary,
          ),
          onPressed: () => setState(() => _obscureText = !_obscureText),
        ),
      );
    }

    return null;
  }
}
