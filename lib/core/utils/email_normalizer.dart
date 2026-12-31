/// Normaliza un correo escrito por el usuario antes de enviarlo al servidor:
/// recorta espacios y lo pasa a minúsculas.
String normalizeEmail(String value) => value.trim().toLowerCase();

/// Normaliza el campo "correo o usuario" del login.
///
/// Siempre recorta. Si contiene `@` es un correo y se pasa a minúsculas; un
/// valor sin `@` es el usuario (handle) de un menor y se deja tal cual, porque
/// el servidor lo resuelve por su cuenta.
String normalizeLoginIdentifier(String value) {
  final trimmed = value.trim();
  return trimmed.contains('@') ? trimmed.toLowerCase() : trimmed;
}
