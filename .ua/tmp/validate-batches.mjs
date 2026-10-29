import fs from 'node:fs';
const root = 'C:/Users/abdal/final';
const batches = JSON.parse(fs.readFileSync(`${root}/.ua/intermediate/batches.json`, 'utf8'));
const expected = new Map(batches.batches.map((b) => [b.batchIndex, b]));

const parts = fs.readdirSync(`${root}/.ua/intermediate`).filter((f) => /^batch-\d+(?:-part-\d+)?\.json$/.test(f));
const byBatch = new Map();
for (const f of parts) {
  const m = /^batch-(\d+)/.exec(f);
  const idx = Number(m[1]);
  if (!byBatch.has(idx)) byBatch.set(idx, []);
  byBatch.get(idx).push(f);
}

let totalNodes = 0, totalEdges = 0, totalImports = 0;
const problems = [];

for (const idx of [...byBatch.keys()].sort((a, b) => a - b)) {
  const exp = expected.get(idx);
  const files = byBatch.get(idx);
  let nodes = [], edges = [], bad = [];
  for (const f of files) {
    let j;
    try { j = JSON.parse(fs.readFileSync(`${root}/.ua/intermediate/${f}`, 'utf8')); }
    catch (e) { bad.push(`${f}: INVALID JSON ${e.message}`); continue; }
    if (!Array.isArray(j.nodes) || !Array.isArray(j.edges)) { bad.push(`${f}: missing nodes/edges array`); continue; }
    nodes.push(...j.nodes); edges.push(...j.edges);
  }
  if (bad.length) { problems.push(`batch ${idx}: ${bad.join('; ')}`); continue; }

  const ids = new Set(nodes.map((n) => n.id));
  const fileNodes = new Set(nodes.filter((n) => n.filePath && n.type !== 'function' && n.type !== 'class').map((n) => n.filePath));
  const missingFiles = exp.files.filter((f) => !fileNodes.has(f.path)).map((f) => f.path);
  const imports = edges.filter((e) => e.type === 'imports').length;
  const expectedImports = Object.values(exp.batchImportData).reduce((a, v) => a + v.length, 0);
  const dupIds = nodes.length - ids.size;
  const selfEdges = edges.filter((e) => e.source === e.target).length;
  const badNodes = nodes.filter((n) => !n.id || !n.type || !n.name || !n.summary || !Array.isArray(n.tags) || !n.tags.length || !n.complexity);
  const badEdges = edges.filter((e) => !e.source || !e.target || !e.type || e.direction !== 'forward' || typeof e.weight !== 'number');

  totalNodes += nodes.length; totalEdges += edges.length; totalImports += imports;
  const flags = [];
  if (missingFiles.length) flags.push(`MISSING_FILE_NODES=${missingFiles.length} [${missingFiles.slice(0, 3).join(', ')}]`);
  if (imports !== expectedImports) flags.push(`IMPORTS_MISMATCH got=${imports} expected=${expectedImports}`);
  if (dupIds) flags.push(`DUP_IDS=${dupIds}`);
  if (selfEdges) flags.push(`SELF_EDGES=${selfEdges}`);
  if (badNodes.length) flags.push(`INVALID_NODES=${badNodes.length}`);
  if (badEdges.length) flags.push(`INVALID_EDGES=${badEdges.length}`);
  console.log(`batch ${String(idx).padStart(2)} | files ${String(files.length).padStart(2)} | nodes ${String(nodes.length).padStart(4)} | edges ${String(edges.length).padStart(4)} | imports ${String(imports).padStart(3)}/${expectedImports} ${flags.length ? '⚠ ' + flags.join(' ') : 'OK'}`);
  if (flags.length) problems.push(`batch ${idx}: ${flags.join(', ')}`);
}

console.log(`\nTOTAL nodes=${totalNodes} edges=${totalEdges} imports=${totalImports}`);
console.log(problems.length ? `\n${problems.length} batch(es) need attention` : '\nAll batches OK');
