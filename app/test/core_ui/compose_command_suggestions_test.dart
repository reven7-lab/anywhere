import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/features/shell/compose_command_suggestions.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_anywhere_client.dart';

void main() {
  test('detectCommandTrigger matches slash and dollar tokens after start or whitespace and ignores paths or mid-word symbols', () {
    final slashStart = detectCommandTrigger('/way', 4);
    expect(slashStart, isNotNull);
    expect(slashStart!.prefix, '/');
    expect(slashStart.query, 'way');
    expect(slashStart.replaceStart, 0);
    expect(slashStart.replaceEnd, 4);

    final bareDollar = detectCommandTrigger('run \$', 5);
    expect(bareDollar, isNotNull);
    expect(bareDollar!.prefix, r'$');
    expect(bareDollar.query, '');
    expect(bareDollar.replaceStart, 4);
    expect(bareDollar.replaceEnd, 5);

    final afterNewline = detectCommandTrigger('line1\n/comp', 11);
    expect(afterNewline, isNotNull);
    expect(afterNewline!.prefix, '/');
    expect(afterNewline.query, 'comp');
    expect(afterNewline.replaceStart, 6);

    // Paths, URLs, and mid-word symbols do not trigger command completion.
    expect(detectCommandTrigger('/home/dev', 9), isNull);
    expect(detectCommandTrigger('https://example.com', 19), isNull);
    expect(detectCommandTrigger('foo/bar', 7), isNull);
    expect(detectCommandTrigger(r'price$10', 8), isNull);
  });

  test('filterCommandSuggestions ranks prefix matches ahead of fuzzy matches and applyCommandSuggestion preserves surrounding text', () {
    const items = <ComposeCommandSuggestion>[
      ComposeCommandSuggestion(
        prefix: '/',
        name: 'compact',
        source: ComposeCommandSource.builtin,
        description: 'Compact conversation context',
      ),
      ComposeCommandSuggestion(
        prefix: '/',
        name: 'my-compact',
        source: ComposeCommandSource.project,
      ),
      ComposeCommandSuggestion(
        prefix: r'$',
        name: 'wayfinder',
        source: ComposeCommandSource.skill,
      ),
    ];

    final slashTrigger = detectCommandTrigger('please /com now', 11)!;
    final matched = filterCommandSuggestions(items, slashTrigger);
    expect(matched.map((e) => e.name).toList(), <String>['compact', 'my-compact']);

    final applied = applyCommandSuggestion(
      const TextEditingValue(
        text: 'please /com now',
        selection: TextSelection.collapsed(offset: 11),
      ),
      slashTrigger,
      matched.first,
    );
    expect(applied.text, 'please /compact now');
    expect(applied.selection.baseOffset, 16);
  });

  test('ComposeCommandCatalog syncs remote skills and custom commands, merges agent builtins, ignores missing folders, and caches until forced refresh', () async {
    final client = FakeAnywhereClient(startWithDemoData: true);
    client.failUnmatchedDirectoryRoots = true;
    client.directoryListingsByRoot['~/.agents/skills'] =
        const FfiDirectoryListing(
          root: '/home/dev/.agents/skills',
          relPath: '',
          entries: <FfiFileEntry>[
            FfiFileEntry(name: 'wayfinder', relPath: 'wayfinder', isDir: true),
            FfiFileEntry(name: 'tdd', relPath: 'tdd', isDir: true),
            FfiFileEntry(name: '.hidden', relPath: '.hidden', isDir: true),
            FfiFileEntry(name: 'README.md', relPath: 'README.md', isDir: false),
          ],
          limited: false,
        );
    client.directoryListingsByRoot['/home/dev/repo/.claude/commands'] =
        const FfiDirectoryListing(
          root: '/home/dev/repo/.claude/commands',
          relPath: '',
          entries: <FfiFileEntry>[
            FfiFileEntry(name: 'deploy.md', relPath: 'deploy.md', isDir: false),
            FfiFileEntry(name: 'notes.txt', relPath: 'notes.txt', isDir: false),
          ],
          limited: false,
        );
    client.directoryListingsByRoot['~/.codex/skills/.system'] =
        const FfiDirectoryListing(
          root: '/home/dev/.codex/skills/.system',
          relPath: '',
          entries: <FfiFileEntry>[
            FfiFileEntry(
              name: 'skill-creator',
              relPath: 'skill-creator',
              isDir: true,
            ),
          ],
          limited: false,
        );

    final catalog = ComposeCommandCatalog();
    final first = await catalog.sync(
      client: client,
      machineId: FakeAnywhereClient.demoMachineId,
      spaceFolder: '/home/dev/repo',
      agentKey: 'codex',
    );

    // Built-in codex slash commands + project custom command + synced dollar skills.
    expect(
      first.any((c) => c.prefix == '/' && c.name == 'model'),
      isTrue,
    );
    expect(
      first.any((c) => c.prefix == '/' && c.name == 'deploy' && c.source == ComposeCommandSource.project),
      isTrue,
    );
    expect(
      first.any((c) => c.prefix == r'$' && c.name == 'wayfinder'),
      isTrue,
    );
    expect(
      first.any((c) => c.prefix == r'$' && c.name == 'skill-creator'),
      isTrue,
    );
    expect(first.any((c) => c.name == '.hidden'), isFalse);

    // Mutate remote directory: cached call still returns previous snapshot, forceRefresh picks up new skill.
    client.directoryListingsByRoot['~/.agents/skills'] =
        const FfiDirectoryListing(
          root: '/home/dev/.agents/skills',
          relPath: '',
          entries: <FfiFileEntry>[
            FfiFileEntry(name: 'wayfinder', relPath: 'wayfinder', isDir: true),
            FfiFileEntry(name: 'fresh-skill', relPath: 'fresh-skill', isDir: true),
          ],
          limited: false,
        );

    final cached = await catalog.sync(
      client: client,
      machineId: FakeAnywhereClient.demoMachineId,
      spaceFolder: '/home/dev/repo',
      agentKey: 'codex',
    );
    expect(cached.any((c) => c.name == 'fresh-skill'), isFalse);

    final refreshed = await catalog.sync(
      client: client,
      machineId: FakeAnywhereClient.demoMachineId,
      spaceFolder: '/home/dev/repo',
      agentKey: 'codex',
      forceRefresh: true,
    );
    expect(
      refreshed.any((c) => c.prefix == r'$' && c.name == 'fresh-skill'),
      isTrue,
    );

    await client.dispose();
  });
}
