import {readdirSync, readFileSync} from 'node:fs';
import {join, posix, relative, resolve} from 'node:path';
import {expect, it} from 'vitest';
import {dartImportUris, resolveLocalImport} from './audit-imports.mjs';

const repoRoot = resolve(import.meta.dirname, '..');

function listDartFiles(dir, out = []) {
  for (const entry of readdirSync(dir, {withFileTypes: true})) {
    const full = join(dir, entry.name);
    if (entry.isDirectory()) listDartFiles(full, out);
    else if (entry.name.endsWith('.dart')) out.push(relative(repoRoot, full).split('\\').join('/'));
  }
  return out;
}

it('resolves Dart sibling, parent, package and part paths without requiring ./', () => {
  const files = new Set(['packages/showrunner-flutter/lib/feature/a.dart',
    'packages/showrunner-flutter/lib/feature/b.dart', 'packages/showrunner-flutter/lib/root.dart']);
  const source = 'packages/showrunner-flutter/lib/feature/a.dart';
  for (const uri of ['b.dart', './b.dart', 'package:showrunner_flutter/feature/b.dart']) {
    expect(resolveLocalImport(source, uri, files)).toBe('packages/showrunner-flutter/lib/feature/b.dart');
  }
  expect(resolveLocalImport(source, '../root.dart', files)).toBe('packages/showrunner-flutter/lib/root.dart');
  for (const uri of ['dart:io', 'package:other/a.dart', 'https://example.test/a.dart', '/root.dart']) {
    expect(resolveLocalImport(source, uri, files)).toBeNull();
  }
});

it('collects conditional imports and exports, excluding part-of library names', () => {
  expect(dartImportUris(`import 'stub.dart' if (dart.library.io) 'native.dart';
export 'contract.dart';
part of 'owner.dart';`)).toEqual(['stub.dart','native.dart','contract.dart']);
});

it('keeps packages/showrunner-flutter/lib free of Dart import cycles', () => {
  const files = listDartFiles(join(repoRoot, 'packages/showrunner-flutter/lib'));
  const fileSet = new Set(files);
  const graph = new Map();
  for (const file of files) {
    const source = readFileSync(join(repoRoot, file), 'utf8');
    const targets = [];
    for (const uri of dartImportUris(source)) {
      const target = resolveLocalImport(file, uri, fileSet);
      if (target && target !== file) targets.push(target);
    }
    graph.set(file, targets);
  }
  const state = new Map(); // 0/undef=unvisited, 1=visiting, 2=done
  const cycles = [];
  function dfs(node, stack) {
    state.set(node, 1);
    for (const next of graph.get(node) ?? []) {
      const nextState = state.get(next) ?? 0;
      if (nextState === 1) {
        cycles.push([...stack.slice(stack.indexOf(next)), next].map(p => posix.basename(p)).join(' -> '));
      } else if (nextState === 0) {
        dfs(next, [...stack, next]);
      }
    }
    state.set(node, 2);
  }
  for (const file of files) {
    if ((state.get(file) ?? 0) === 0) dfs(file, [file]);
  }
  expect(cycles).toEqual([]);
});
