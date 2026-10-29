import fs from 'node:fs';
const root = 'C:/Users/abdal/final';
const scan = JSON.parse(fs.readFileSync(`${root}/.ua/tmp/ua-scan-files.json`, 'utf8'));
const { importMap } = JSON.parse(fs.readFileSync(`${root}/.ua/tmp/ua-import-map.json`, 'utf8'));

const out = {
  name: 'pharmacy_pos',
  description:
    'نظام نقاط البيع وإدارة المخزون للصيدليات، يعمل على Windows وLinux وmacOS. ' +
    'تطبيق سطح مكتب بـ Flutter يغطي البيع والفواتير والمخزون والتقارير والطباعة والنسخ الاحتياطي.',
  languages: ['dart', 'markdown', 'yaml'],
  frameworks: ['Flutter', 'Riverpod', 'SQLite', 'PDF', 'Printing', 'Window Manager'],
  files: scan.files,
  totalFiles: scan.totalFiles,
  filteredByIgnore: scan.filteredByIgnore,
  estimatedComplexity: scan.estimatedComplexity,
  importMap,
};

fs.mkdirSync(`${root}/.ua/intermediate`, { recursive: true });
fs.writeFileSync(`${root}/.ua/intermediate/scan-result.json`, `${JSON.stringify(out, null, 2)}\n`);
console.log(`scan-result.json: ${out.totalFiles} files, ${Object.keys(importMap).length} import entries`);
