import 'package:flutter/painting.dart' show Color;

import '../../l10n/app_localizations.dart';
import '../../theme/anywhere_theme.dart';

// Dart DateTime supports up to +/- 8.64e15 ms (~275,760 years). OpenSSH uses
// u64::MAX (18446744073709551615) for "forever" certificates.
final BigInt _kMaxSafeUnixSeconds = BigInt.from(8640000000000);
final BigInt _kOneDaySeconds = BigInt.from(86400);

/// Formats an OpenSSH certificate Unix timestamp in UTC, returning `'forever'`
/// for negative or unbounded (`u64::MAX`) values.
String formatOpenSshUnixTimestamp(BigInt seconds) {
  if (seconds < BigInt.zero || seconds > _kMaxSafeUnixSeconds) {
    return 'forever';
  }
  final dt = DateTime.fromMillisecondsSinceEpoch(
    seconds.toInt() * 1000,
    isUtc: true,
  );
  final y = dt.year.toString().padLeft(4, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  final h = dt.hour.toString().padLeft(2, '0');
  final min = dt.minute.toString().padLeft(2, '0');
  return '$y-$m-$d $h:${min}Z';
}

/// Formats a certificate remaining duration in compact units (`s`, `m`, `h`, `d`).
String formatCertDuration(int seconds) {
  if (seconds < 60) return '${seconds}s';
  if (seconds < 3600) return '${seconds ~/ 60}m';
  if (seconds < 86400) return '${seconds ~/ 3600}h';
  return '${seconds ~/ 86400}d';
}

/// Evaluates certificate validity window into a localized badge label and color.
({String label, Color color})? evaluateCertExpiry({
  required BigInt? validAfter,
  required BigInt? validBefore,
  required AnywhereTokens tokens,
  required AppLocalizations l10n,
  BigInt? nowSeconds,
}) {
  if (validBefore == null) return null;
  final nowSec =
      nowSeconds ?? BigInt.from(DateTime.now().millisecondsSinceEpoch ~/ 1000);
  final afterSec = validAfter ?? BigInt.zero;
  if (nowSec < afterSec) {
    return (label: l10n.credentialsNotYetValid, color: tokens.signalNeedsYou);
  }
  final remaining = validBefore - nowSec;
  if (remaining <= BigInt.zero) {
    return (label: l10n.credentialsExpired, color: tokens.signalDanger);
  }
  if (remaining < _kOneDaySeconds) {
    return (
      label: l10n.credentialsExpiring(formatCertDuration(remaining.toInt())),
      color: tokens.signalNeedsYou,
    );
  }
  return (label: l10n.credentialsValid, color: tokens.signalPositive);
}

const List<String> kEasyTierAllowedAlgorithms = <String>[
  'aes-gcm',
  'aes-256-gcm',
  'chacha20',
];

const Set<String> _kEasyTierAllowedSchemes = <String>{
  'tcp',
  'udp',
  'ws',
  'wss',
};

/// Splits newline- or comma-separated EasyTier peer or STUN entries.
List<String> parsePeerUrls(String raw) => raw
    .split(RegExp(r'[\r\n,]+'))
    .map((s) => s.trim())
    .where((s) => s.isNotEmpty)
    .toList(growable: false);

/// Validates an EasyTier peer URL (`tcp`/`udp` require a valid port; `ws`/`wss` allow optional port).
bool isValidEasyTierPeerUrl(String raw) {
  final uri = Uri.tryParse(raw);
  if (uri == null || !_kEasyTierAllowedSchemes.contains(uri.scheme)) {
    return false;
  }
  if (uri.host.isEmpty) return false;
  if (uri.scheme == 'tcp' || uri.scheme == 'udp') {
    return uri.hasPort && uri.port > 0 && uri.port <= 65535;
  }
  return !uri.hasPort || (uri.port > 0 && uri.port <= 65535);
}

/// Validates a dotted-quad IPv4 CIDR string (`a.b.c.d/prefix`).
bool isValidIpv4Cidr(String raw) {
  final parts = raw.split('/');
  if (parts.length != 2) return false;
  final prefix = int.tryParse(parts[1]);
  if (prefix == null || prefix < 0 || prefix > 32) return false;
  final octets = parts[0].split('.');
  if (octets.length != 4) return false;
  for (final o in octets) {
    final n = int.tryParse(o);
    if (n == null || n < 0 || n > 255) return false;
  }
  return true;
}

/// Validates a bare `host`, `host:port`, `[ipv6]:port`, or IPv6 STUN server address.
bool isValidStunServer(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return false;
  if (RegExp(r'[\s\x00-\x1f\x7f]').hasMatch(trimmed)) return false;
  if (trimmed.contains('://') ||
      trimmed.contains('/') ||
      trimmed.toLowerCase().startsWith('txt:')) {
    return false;
  }
  if (trimmed.startsWith('[')) {
    final endBracket = trimmed.indexOf(']');
    if (endBracket <= 1) return false;
    final rest = trimmed.substring(endBracket + 1);
    if (rest.isEmpty) return true;
    if (!rest.startsWith(':')) return false;
    final port = int.tryParse(rest.substring(1));
    return port != null && port >= 1 && port <= 65535;
  }
  final firstColon = trimmed.indexOf(':');
  final lastColon = trimmed.lastIndexOf(':');
  if (firstColon != -1) {
    if (firstColon != lastColon) {
      // Bare IPv6 literal without port: allow hex + colons only.
      return RegExp(r'^[0-9a-fA-F:]+$').hasMatch(trimmed);
    }
    final host = trimmed.substring(0, lastColon);
    final port = int.tryParse(trimmed.substring(lastColon + 1));
    if (host.isEmpty || port == null || port < 1 || port > 65535) {
      return false;
    }
  }
  return true;
}
