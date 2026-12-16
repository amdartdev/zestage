/// Shared utility for sanitizing untrusted identifiers into safe filenames
/// and URL-safe slugs (prevents directory traversal and OS-illegal characters).
abstract final class FileNameSanitizer {
  /// Sanitizes [raw] to lowercase `[a-z0-9_-]` with collapsed underscores,
  /// stripping leading/trailing underscores and falling back to [fallback].
  static String sanitize(String raw, {String fallback = 'item'}) {
    final cleaned = raw
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_-]'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return cleaned.isEmpty ? fallback : cleaned;
  }
}
