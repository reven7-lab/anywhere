/// Pure POSIX and Windows remote directory path normalization, joining, and
/// breadcrumb splitting helpers.
library;

/// Normalizes a remote POSIX or Windows directory path for display and comparison.
String normalizeRemoteDirPath(String raw) {
  final cleaned = raw.trim().replaceAll('\\', '/');
  if (cleaned.isEmpty) return '~';
  if (cleaned == '/' || cleaned == '~') return cleaned;
  var out = cleaned;
  while (out.length > 1 && out.endsWith('/')) {
    // Keep Windows drive root like "C:/".
    if (out.length == 3 && out[1] == ':') break;
    out = out.substring(0, out.length - 1);
  }
  return out;
}

/// Returns the parent directory of [path], or `null` at filesystem root (`/` or `C:/`).
String? parentRemoteDirPath(String path) {
  final norm = normalizeRemoteDirPath(path);
  if (norm == '/' || norm == '~') return null;
  if (norm.length == 3 && norm[1] == ':' && norm.endsWith('/')) return null;
  final idx = norm.lastIndexOf('/');
  if (idx < 0) return null;
  if (idx == 0) return '/';
  if (idx == 2 && norm[1] == ':') return '${norm.substring(0, 2)}/';
  return norm.substring(0, idx);
}

/// Joins [childName] onto [dirPath] without doubling slashes.
String joinRemoteDirPath(String dirPath, String childName) {
  final norm = normalizeRemoteDirPath(dirPath);
  if (norm == '/') return '/$childName';
  if (norm.endsWith('/')) return '$norm$childName';
  return '$norm/$childName';
}

/// Splits [path] into clickable breadcrumb `(label, fullPath)` pairs.
List<({String label, String path})> remotePathBreadcrumbs(String path) {
  final norm = normalizeRemoteDirPath(path);
  if (norm == '~') {
    return const <({String label, String path})>[(label: '~', path: '~')];
  }
  if (norm == '/') {
    return const <({String label, String path})>[(label: '/', path: '/')];
  }

  final crumbs = <({String label, String path})>[];
  if (norm.startsWith('/')) {
    crumbs.add((label: '/', path: '/'));
    final parts = norm.substring(1).split('/').where((p) => p.isNotEmpty);
    var acc = '';
    for (final part in parts) {
      acc = '$acc/$part';
      crumbs.add((label: part, path: acc));
    }
    return crumbs;
  }

  final parts = norm.split('/').where((p) => p.isNotEmpty).toList();
  var acc = '';
  for (var i = 0; i < parts.length; i++) {
    final part = parts[i];
    if (i == 0 && part.endsWith(':')) {
      acc = '$part/';
    } else if (acc.isEmpty) {
      acc = part;
    } else if (acc.endsWith('/')) {
      acc = '$acc$part';
    } else {
      acc = '$acc/$part';
    }
    crumbs.add((label: part, path: acc));
  }
  return crumbs;
}
