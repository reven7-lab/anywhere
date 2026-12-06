import 'dart:ui' show Locale;

import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/core/remote_path.dart';
import 'package:anywhere/core/snapshot_queries.dart';
import 'package:anywhere/features/machines/ssh_validators.dart';
import 'package:anywhere/l10n/app_localizations.dart';
import 'package:anywhere/theme/anywhere_theme.dart';
import 'package:anywhere/ui/status.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_anywhere_client.dart';

void main() {
  group('remote_path', () {
    test('normalizes POSIX, home, empty, and Windows paths', () {
      expect(normalizeRemoteDirPath(''), '~');
      expect(normalizeRemoteDirPath('   '), '~');
      expect(normalizeRemoteDirPath('/'), '/');
      expect(normalizeRemoteDirPath('~'), '~');
      expect(normalizeRemoteDirPath('/home/dev/repo///'), '/home/dev/repo');
      expect(normalizeRemoteDirPath(r'C:\Users\dev\repo\'), 'C:/Users/dev/repo');
      expect(normalizeRemoteDirPath(r'C:\'), 'C:/');
    });

    test('computes parent directory and stops at filesystem roots', () {
      expect(parentRemoteDirPath('/'), isNull);
      expect(parentRemoteDirPath('~'), isNull);
      expect(parentRemoteDirPath('C:/'), isNull);
      expect(parentRemoteDirPath('/home'), '/');
      expect(parentRemoteDirPath('/home/dev/repo'), '/home/dev');
      expect(parentRemoteDirPath('C:/Users'), 'C:/');
      expect(parentRemoteDirPath('C:/Users/dev'), 'C:/Users');
    });

    test('joins child names without doubling slashes', () {
      expect(joinRemoteDirPath('/', 'etc'), '/etc');
      expect(joinRemoteDirPath('/home/dev/', 'app'), '/home/dev/app');
      expect(joinRemoteDirPath('~', 'src'), '~/src');
      expect(joinRemoteDirPath('C:/', 'Users'), 'C:/Users');
    });

    test('splits POSIX and Windows paths into breadcrumbs', () {
      final posix = remotePathBreadcrumbs('/home/dev/app');
      expect(posix.map((c) => c.label).toList(), <String>['/', 'home', 'dev', 'app']);
      expect(posix.map((c) => c.path).toList(), <String>['/', '/home', '/home/dev', '/home/dev/app']);

      final win = remotePathBreadcrumbs('C:/Users/dev');
      expect(win.map((c) => c.label).toList(), <String>['C:', 'Users', 'dev']);
      expect(win.map((c) => c.path).toList(), <String>['C:/', 'C:/Users', 'C:/Users/dev']);
    });
  });

  group('ssh_validators', () {
    test('formats OpenSSH timestamps including forever u64::MAX and negative values', () {
      expect(formatOpenSshUnixTimestamp(BigInt.zero), '1970-01-01 00:00Z');
      expect(formatOpenSshUnixTimestamp(BigInt.from(1700000000)), '2023-11-14 22:13Z');
      expect(
        formatOpenSshUnixTimestamp(BigInt.parse('18446744073709551615')),
        'forever',
      );
      expect(formatOpenSshUnixTimestamp(BigInt.from(-1)), 'forever');
    });

    test('formats certificate durations across seconds, minutes, hours, and days', () {
      expect(formatCertDuration(45), '45s');
      expect(formatCertDuration(120), '2m');
      expect(formatCertDuration(7200), '2h');
      expect(formatCertDuration(172800), '2d');
    });

    test('evaluates certificate expiry states deterministically', () {
      final tokens = AnywhereTokens.graphite;
      final l10n = lookupAppLocalizations(const Locale('en'));
      final now = BigInt.from(1700000000);

      expect(
        evaluateCertExpiry(
          validAfter: null,
          validBefore: null,
          tokens: tokens,
          l10n: l10n,
          nowSeconds: now,
        ),
        isNull,
      );

      final notYet = evaluateCertExpiry(
        validAfter: now + BigInt.from(60),
        validBefore: now + BigInt.from(3600),
        tokens: tokens,
        l10n: l10n,
        nowSeconds: now,
      );
      expect(notYet?.label, l10n.credentialsNotYetValid);
      expect(notYet?.color, tokens.signalNeedsYou);

      final expired = evaluateCertExpiry(
        validAfter: now - BigInt.from(3600),
        validBefore: now - BigInt.from(1),
        tokens: tokens,
        l10n: l10n,
        nowSeconds: now,
      );
      expect(expired?.label, l10n.credentialsExpired);
      expect(expired?.color, tokens.signalDanger);

      final expiring = evaluateCertExpiry(
        validAfter: now - BigInt.from(60),
        validBefore: now + BigInt.from(3600),
        tokens: tokens,
        l10n: l10n,
        nowSeconds: now,
      );
      expect(expiring?.label, l10n.credentialsExpiring('1h'));
      expect(expiring?.color, tokens.signalNeedsYou);

      final valid = evaluateCertExpiry(
        validAfter: now - BigInt.from(60),
        validBefore: BigInt.parse('18446744073709551615'),
        tokens: tokens,
        l10n: l10n,
        nowSeconds: now,
      );
      expect(valid?.label, l10n.credentialsValid);
      expect(valid?.color, tokens.signalPositive);
    });

    test('parses and validates EasyTier peer URLs, IPv4 CIDR, and STUN servers', () {
      expect(
        parsePeerUrls('tcp://1.2.3.4:11010, udp://5.6.7.8:11010\n  wss://relay.example '),
        <String>[
          'tcp://1.2.3.4:11010',
          'udp://5.6.7.8:11010',
          'wss://relay.example',
        ],
      );

      expect(isValidEasyTierPeerUrl('tcp://198.51.100.10:11010'), isTrue);
      expect(isValidEasyTierPeerUrl('udp://relay.example:11010'), isTrue);
      expect(isValidEasyTierPeerUrl('ws://relay.example'), isTrue);
      expect(isValidEasyTierPeerUrl('wss://relay.example:443'), isTrue);
      expect(isValidEasyTierPeerUrl('tcp://relay.example'), isFalse);
      expect(isValidEasyTierPeerUrl('http://relay.example:80'), isFalse);
      expect(isValidEasyTierPeerUrl('tcp://:11010'), isFalse);

      expect(isValidIpv4Cidr('10.144.144.1/24'), isTrue);
      expect(isValidIpv4Cidr('0.0.0.0/0'), isTrue);
      expect(isValidIpv4Cidr('255.255.255.255/32'), isTrue);
      expect(isValidIpv4Cidr('10.144.144.1/33'), isFalse);
      expect(isValidIpv4Cidr('256.0.0.1/24'), isFalse);
      expect(isValidIpv4Cidr('10.0.0.1'), isFalse);

      expect(isValidStunServer('stun.l.google.com:19302'), isTrue);
      expect(isValidStunServer('stun.example.com'), isTrue);
      expect(isValidStunServer('[2001:db8::1]:3478'), isTrue);
      expect(isValidStunServer('2001:db8::1'), isTrue);
      expect(isValidStunServer(''), isFalse);
      expect(isValidStunServer('stun://stun.example.com:3478'), isFalse);
      expect(isValidStunServer('txt:stun.example.com'), isFalse);
      expect(isValidStunServer('host:99999'), isFalse);
      expect(isValidStunServer('has space:3478'), isFalse);
    });
  });

  group('joinMachinesAndProfiles', () {
    FfiSshProfileRecord profile(String id, String name) => FfiSshProfileRecord(
          id: id,
          name: name,
          host: '10.0.0.1',
          port: 22,
          username: 'dev',
          remoteOs: FfiRemoteOs.unix,
          enabled: true,
          createdMs: BigInt.one,
          updatedMs: BigInt.one,
        );

    FfiMachineStatus status(String id, FfiMachineConnectionState state) =>
        FfiMachineStatus(
          machineId: id,
          name: id,
          state: state,
          hintKind: FfiDisconnectHintKind.none,
          isDirect: true,
          enabled: true,
          retryAttempt: 0,
          lastInboundMs: BigInt.zero,
        );

    test('unions profiles and runtime statuses in requested precedence order', () {
      final profilesFirst = joinMachinesAndProfiles(
        profiles: <FfiSshProfileRecord>[profile('p1', 'Alpha'), profile('p2', 'Beta')],
        statuses: <FfiMachineStatus>[
          status('r1', FfiMachineConnectionState.connected),
          status('p2', FfiMachineConnectionState.degraded),
        ],
        profilesFirst: true,
      );
      expect(profilesFirst.map((e) => e.id).toList(), <String>['p1', 'p2', 'r1']);
      expect(profilesFirst[0].profile?.name, 'Alpha');
      expect(profilesFirst[0].status, isNull);
      expect(profilesFirst[1].profile?.name, 'Beta');
      expect(profilesFirst[1].status?.state, FfiMachineConnectionState.degraded);
      expect(profilesFirst[2].profile, isNull);
      expect(profilesFirst[2].status?.state, FfiMachineConnectionState.connected);

      final statusesFirst = joinMachinesAndProfiles(
        profiles: <FfiSshProfileRecord>[profile('p1', 'Alpha'), profile('p2', 'Beta')],
        statuses: <FfiMachineStatus>[
          status('r1', FfiMachineConnectionState.connected),
          status('p2', FfiMachineConnectionState.degraded),
        ],
        profilesFirst: false,
      );
      expect(statusesFirst.map((e) => e.id).toList(), <String>['r1', 'p2', 'p1']);
    });
  });

  group('machineDisplayName', () {
    test('returns friendly machine name and falls back to raw id when absent or blank', () {
      final machines = <FfiMachineStatus>[
        FfiMachineStatus(
          machineId: 'm-1796264385814',
          name: 'Mac Studio',
          state: FfiMachineConnectionState.connected,
          hintKind: FfiDisconnectHintKind.none,
          isDirect: true,
          enabled: true,
          retryAttempt: 0,
          lastInboundMs: BigInt.zero,
        ),
        FfiMachineStatus(
          machineId: 'm-blank',
          name: '   ',
          state: FfiMachineConnectionState.disconnected,
          hintKind: FfiDisconnectHintKind.none,
          isDirect: true,
          enabled: true,
          retryAttempt: 0,
          lastInboundMs: BigInt.zero,
        ),
      ];
      expect(machineDisplayNameFromList(machines, 'm-1796264385814'), 'Mac Studio');
      expect(machineDisplayNameFromList(machines, 'm-blank'), 'm-blank');
      expect(machineDisplayNameFromList(machines, 'm-unknown'), 'm-unknown');
      expect(machineDisplayName(null, 'm-unknown'), 'm-unknown');
    });
  });

  group('machine status helpers', () {
    test('isMachineConnecting classifies in-flight connection phases only', () {
      const connecting = <FfiMachineConnectionState>{
        FfiMachineConnectionState.connectingJump,
        FfiMachineConnectionState.connectingTarget,
        FfiMachineConnectionState.authenticating,
        FfiMachineConnectionState.handshaking,
      };
      for (final state in FfiMachineConnectionState.values) {
        expect(isMachineConnecting(state), connecting.contains(state));
      }
    });

    test('resolveMachineStatus finds matching machine or returns null', () async {
      final client = FakeAnywhereClient(startWithDemoData: false);
      client.setMachineState('m-1', FfiMachineConnectionState.degraded);
      final snapshot = await client.getSnapshot();
      expect(resolveMachineStatus(null, 'm-1'), isNull);
      expect(resolveMachineStatus(snapshot, 'm-missing'), isNull);
      expect(resolveMachineStatus(snapshot, 'm-1')?.state, FfiMachineConnectionState.degraded);
      await client.dispose();
    });

    test('machineStateLabel maps every connection state to localized copy', () {
      final l10n = lookupAppLocalizations(const Locale('en'));
      expect(machineStateLabel(l10n, FfiMachineConnectionState.connected), 'connected');
      expect(machineStateLabel(l10n, FfiMachineConnectionState.degraded), 'degraded');
      expect(machineStateLabel(l10n, FfiMachineConnectionState.authPaused), 'auth paused');
      expect(machineStateLabel(l10n, FfiMachineConnectionState.suspended), 'suspended');
      expect(machineStateLabel(l10n, FfiMachineConnectionState.connectingJump), 'connecting jump');
      expect(machineStateLabel(l10n, FfiMachineConnectionState.connectingTarget), 'connecting');
      expect(machineStateLabel(l10n, FfiMachineConnectionState.verifyingHostKey), 'verifying host key');
      expect(machineStateLabel(l10n, FfiMachineConnectionState.authenticating), 'authenticating');
      expect(machineStateLabel(l10n, FfiMachineConnectionState.handshaking), 'handshaking');
      expect(machineStateLabel(l10n, FfiMachineConnectionState.disconnected), 'offline');
    });
  });
}
