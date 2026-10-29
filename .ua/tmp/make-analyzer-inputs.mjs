import fs from 'node:fs';
const root = 'C:/Users/abdal/final';
const b = JSON.parse(fs.readFileSync(`${root}/.ua/intermediate/batches.json`, 'utf8'));
for (const batch of b.batches) {
  const input = {
    projectRoot: root,
    batchFiles: batch.files.map((f) => ({
      path: f.path,
      language: f.language,
      sizeLines: f.sizeLines,
      fileCategory: f.fileCategory,
    })),
    batchImportData: batch.batchImportData,
  };
  fs.writeFileSync(`${root}/.ua/tmp/ua-file-analyzer-input-${batch.batchIndex}.json`, JSON.stringify(input, null, 2));
}
console.log(`wrote ${b.batches.length} input files`);
