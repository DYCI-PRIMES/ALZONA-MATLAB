// Reviewer's check: is the change in "singer vs ALZONA on the same note" due
// to WHICH notes are compared or to HOW ALZONA's note is measured? On the
// notes where all three exist - the singer's pitch, ALZONA's pitch measured in
// the take (alzona_cents) and in her part file (alzona_file_cents) - the
// median distance from the singer is computed both ways, plus how far the two
// measurements of ALZONA's own note are apart.
//
//   node C:/Users/Robotics/Documents/alzona-matlab/review/same_note_check.mjs
//
// Writes review/results/same_note_check.csv.
import { readFileSync, readdirSync, writeFileSync } from 'node:fs'
import { resolve, dirname } from 'node:path'
import { fileURLToPath } from 'node:url'

const here = dirname(fileURLToPath(import.meta.url))
const results = resolve(here, '..', 'results')
const median = (v) => {
  const s = [...v].sort((a, b) => a - b)
  const m = Math.floor(s.length / 2)
  return s.length ? (s.length % 2 ? s[m] : (s[m - 1] + s[m]) / 2) : NaN
}
const num = (x) => (typeof x === 'number' ? x : NaN)
const rows = ['take,part,notes_all_three,singer_vs_take_median_c,singer_vs_file_median_c,take_vs_file_median_abs_c,notes_singer_and_file']
for (const f of readdirSync(results).filter((n) => n.endsWith('_check.json'))) {
  const S = JSON.parse(readFileSync(resolve(results, f), 'utf8'))
  if (!S.sang_part) continue
  const R = S.notes.filter((n) => n.part === S.sang_part)
  const three = R.filter((n) => [n.cents, n.alzona_cents, n.alzona_file_cents].every((v) => Number.isFinite(num(v))))
  const two = R.filter((n) => [n.cents, n.alzona_file_cents].every((v) => Number.isFinite(num(v))))
  rows.push([S.take.slice(0, 19), S.sang_part, three.length,
    median(three.map((n) => Math.abs(n.cents - n.alzona_cents))).toFixed(2),
    median(three.map((n) => Math.abs(n.cents - n.alzona_file_cents))).toFixed(2),
    median(three.map((n) => Math.abs(n.alzona_cents - n.alzona_file_cents))).toFixed(2),
    two.length].join(','))
}
writeFileSync(resolve(here, 'results', 'same_note_check.csv'), rows.join('\n') + '\n')
console.log(rows.join('\n'))
