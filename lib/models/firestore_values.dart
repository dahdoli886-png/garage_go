String? firestoreString(Object? value) =>
    value is String && value.trim().isNotEmpty ? value : null;

String? firestoreDocumentId(Object? value) {
  final id = firestoreString(value);
  return id != null && !id.contains('/') ? id : null;
}

String? firestoreImageUrl(Object? value) {
  final url = firestoreString(value)?.trim();
  final uri = url == null ? null : Uri.tryParse(url);
  return uri != null &&
          uri.scheme == 'https' &&
          uri.host.isNotEmpty &&
          uri.userInfo.isEmpty
      ? url
      : null;
}
