// Turns docs/translations.txt (English|French|Spanish|German|Italian, one string a line)
// into the table the Windows app reads. Run it after changing that file.
import { readFileSync, writeFileSync } from 'node:fs'

const rows = readFileSync(new URL('../../docs/translations.txt', import.meta.url), 'utf8').split(/\r?\n/).filter(Boolean)
  .map(line => line.replaceAll('\\n', '\n').split('|'))
for (const row of rows) if (row.length !== 5 || row.some(x => !x)) throw new Error(`Needs five columns: ${row.join('|')}`)
writeFileSync(new URL('../src/shared/translations.json', import.meta.url), JSON.stringify(Object.fromEntries(rows.map(([key, ...rest]) => [key, rest])), null, 1) + '\n')
console.log(`${rows.length} strings`)
