/// A folder a file is saved into, as the platform names it.
class SaveFolder {
  const SaveFolder(this.label, this.handle);

  /// What the user sees: the whole path on the desktop, the folder's own name
  /// in a browser, which does not tell pages where a folder is.
  final String label;

  /// The path on the desktop; the browser's directory handle on the web.
  final Object handle;
}

/// [name] with ` (n)` before its extension, for a name already taken.
String numberedName(String name, int n) {
  if (n < 2) return name;
  final dot = name.lastIndexOf('.');
  return dot < 0 ? '$name ($n)' : '${name.substring(0, dot)} ($n)${name.substring(dot)}';
}
