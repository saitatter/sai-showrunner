import {posix} from 'node:path';

export function resolveLocalImport(file, uri, files) {
  const packagePrefix = 'package:showrunner_flutter/';
  const candidate = uri.startsWith(packagePrefix)
    ? `packages/showrunner-flutter/lib/${uri.slice(packagePrefix.length)}`
    : !/^[a-z][a-z\d+.-]*:/i.test(uri) && !uri.startsWith('/')
      ? posix.normalize(posix.join(posix.dirname(file), uri)) : null;
  if (!candidate || candidate.startsWith('../')) return null;
  return [candidate, candidate.replace(/\.js$/, '.ts'),
    ...['.ts','.tsx','.mjs','.dart','/index.ts'].map(extension => candidate + extension)]
    .find(path => files.has(path)) ?? null;
}

// A lexical inventory, not a Dart parser or a runtime-cycle detector.
export function dartImportUris(source) {
  return [...source.matchAll(/^\s*(?:import|export)\s+([^;]+);/gm)]
    .flatMap(match => [...match[1].matchAll(/['"]([^'"]+)['"]/g)].map(uri => uri[1]));
}
