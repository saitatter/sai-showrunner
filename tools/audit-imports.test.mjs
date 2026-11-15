import {expect, it} from 'vitest';
import {dartImportUris, resolveLocalImport} from './audit-imports.mjs';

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
