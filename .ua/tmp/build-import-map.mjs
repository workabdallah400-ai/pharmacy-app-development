// Deterministic Dart import resolver for Understand-Anything.
// The bundled extract-import-map.mjs has no Dart resolver, so this fills the gap.
import fs from 'node:fs';
import path from 'node:path';

const projectRoot = path.resolve(process.argv[2]);
const scan = JSON.parse(fs.readFileSync(path.join(projectRoot, '.ua/tmp/ua-scan-files.json'), 'utf8'));
const pkg = /^name:\s*(\S+)/m.exec(fs.readFileSync(path.join(projectRoot, 'pubspec.yaml'), 'utf8'))?.[1] ?? '';

const known = new Set(scan.files.map((f) => f.path));
const importMap = {};
const stats = { filesScanned: 0, filesWithImports: 0, totalEdges: 0 };

for (const file of scan.files) {
  if (file.language !== 'dart') { importMap[file.path] = []; continue; }
  stats.filesScanned++;
  const abs = path.join(projectRoot, file.path);
  let src = '';
  try { src = fs.readFileSync(abs, 'utf8'); } catch { importMap[file.path] = []; continue; }

  const targets = new Set();
  const re = /^\s*(?:import|export)\s+['"]([^'"]+)['"]/gm;
  let m;
  while ((m = re.exec(src))) {
    const spec = m[1];
    if (spec.startsWith('dart:')) continue;

    let resolved = null;
    if (spec.startsWith('package:')) {
      const [pkgName, ...rest] = spec.slice('package:'.length).split('/');
      if (pkgName !== pkg) continue;
      resolved = path.posix.join('lib', rest.join('/'));
    } else if (spec.startsWith('/')) {
      continue;
    } else {
      resolved = path.posix.normalize(path.posix.join(path.posix.dirname(file.path), spec));
    }

    resolved = resolved.replace(/[?#].*$/, '');
    if (!resolved.endsWith('.dart')) resolved += '.dart';
    if (resolved.startsWith('../')) continue;
    if (known.has(resolved)) targets.add(resolved);
  }

  const list = [...targets].sort();
  importMap[file.path] = list;
  if (list.length) { stats.filesWithImports++; stats.totalEdges += list.length; }
}

fs.writeFileSync(path.join(projectRoot, '.ua/tmp/ua-import-map.json'), JSON.stringify({ importMap, stats }, null, 2));
console.error(`import-map: filesScanned=${stats.filesScanned} filesWithImports=${stats.filesWithImports} totalEdges=${stats.totalEdges}`);
