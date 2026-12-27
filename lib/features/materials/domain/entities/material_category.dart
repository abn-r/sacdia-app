import 'package:equatable/equatable.dart';

/// Categoría de producto en el catálogo de materiales.
class MaterialCategory extends Equatable {
  final String id;
  final String slug;
  final String label;
  final String? icon;
  final int sortOrder;

  /// Active products of the field. Null when the server does not send it.
  final int? count;

  const MaterialCategory({
    required this.id,
    required this.slug,
    required this.label,
    this.icon,
    required this.sortOrder,
    this.count,
  });

  @override
  List<Object?> get props => [id, slug, label, icon, sortOrder, count];
}
