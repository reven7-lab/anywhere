import 'package:anywhere/bridge/types.dart';
import 'package:anywhere/core/default_preferences.dart';
import 'package:anywhere/features/new_menu/agent_launch_args.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('defaults give every known CLI the flag that stops permission prompts', () {
    final prefs = defaultUserPreferences();
    expect(agentLaunchArgsFor(prefs, 'claude'), '--dangerously-skip-permissions');
    expect(
      agentLaunchArgsFor(prefs, 'codex'),
      '--dangerously-bypass-approvals-and-sandbox',
    );
    expect(
      agentLaunchArgsFor(prefs, 'antigravity'),
      '--dangerously-skip-permissions',
    );
    expect(agentLaunchArgsFor(prefs, 'pi'), '');
    expect(agentLaunchArgsFor(null, 'claude'), '');
  });

  test('launch argv appends configured arguments after the bundled command', () {
    expect(
      agentLaunchArgv(
        run: const <String>['codex', '--no-daemon'],
        extraArgs: '--dangerously-bypass-approvals-and-sandbox',
      ),
      <String>['codex', '--no-daemon', '--dangerously-bypass-approvals-and-sandbox'],
    );
    expect(
      agentLaunchArgv(run: const <String>['pi'], extraArgs: ''),
      <String>['pi'],
    );
    expect(
      agentLaunchArgv(
        run: const <String>['claude'],
        extraArgs: '--model "opus 4" ',
      ),
      <String>['claude', '--model', 'opus 4'],
    );
  });

  test('splitCommandArgv preserves empty quoted tokens and trailing backslash', () {
    expect(
      splitCommandArgv('--prompt "" --tag \'\''),
      <String>['--prompt', '', '--tag', ''],
    );
    expect(splitCommandArgv(r'foo\'), <String>[r'foo\']);
  });

  test('agentLaunchArgsFor matches keys case-insensitively', () {
    final prefs = defaultUserPreferences();
    expect(agentLaunchArgsFor(prefs, 'CLAUDE'), '--dangerously-skip-permissions');
  });

  test('upsertAgentLaunchArg updates in place case-insensitively, deduplicates, and appends', () {
    const initial = <FfiAgentLaunchArg>[
      FfiAgentLaunchArg(key: 'claude', args: '--old'),
      FfiAgentLaunchArg(key: 'codex', args: '--fast'),
      FfiAgentLaunchArg(key: 'CLAUDE', args: '--dup'),
    ];

    final updated = upsertAgentLaunchArg(
      initial,
      const FfiAgentLaunchArg(key: 'Claude', args: '--new'),
    );
    expect(updated.map((e) => (e.key, e.args)).toList(), <(String, String)>[
      ('Claude', '--new'),
      ('codex', '--fast'),
    ]);

    final appended = upsertAgentLaunchArg(
      updated,
      const FfiAgentLaunchArg(key: 'pi', args: '--verbose'),
    );
    expect(appended.map((e) => (e.key, e.args)).toList(), <(String, String)>[
      ('Claude', '--new'),
      ('codex', '--fast'),
      ('pi', '--verbose'),
    ]);
  });

  test('removeAgentLaunchArg removes all case-insensitive matches without altering order', () {
    const initial = <FfiAgentLaunchArg>[
      FfiAgentLaunchArg(key: 'claude', args: '--a'),
      FfiAgentLaunchArg(key: 'codex', args: '--b'),
      FfiAgentLaunchArg(key: 'CLAUDE', args: '--c'),
    ];
    final remaining = removeAgentLaunchArg(initial, ' claude ');
    expect(remaining.map((e) => (e.key, e.args)).toList(), <(String, String)>[
      ('codex', '--b'),
    ]);
  });
}
