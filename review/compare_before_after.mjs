// Reviewer's before/after table for the take analysis: the key figures of
// results/takes_summary.csv before the review's fixes (review/before/takes)
// and after (results/), one row per take and figure.
//
//   node C:/Users/Robotics/Documents/alzona-matlab/review/compare_before_after.mjs
//
// Writes review/results/takes_before_after.csv, and
// review/results/offset_vs_player.csv: an independent check of the offset's
// sign and of lead_in. The player starts the parts 0.060 s after the take
// recorder starts (harmonyPlayer.js start()), from file time lead_in, and the
// backend delays the right channel by lag_ms to line it up with the mic
// (recordings.py aligned()). So the first offset should be
// 0.060 + lag_ms/1000 - lead_in, give or take an audio block.

import { readFileSync, writeFileSync } from 'node:fs'
import { resolve, dirname, basename } from 'node:path'
import { fileURLToPath } from 'node:url'

const here = dirname(fileURLToPath(import.meta.url))
const root = resolve(here, '..')

// A CSV line split on commas outside double quotes ("Isang Mundo, Isang Awit").
function cells(line) {
  const out = []
  let cur = ''
  let quoted = false
  for (const ch of line) {
    if (ch === '"') quoted = !quoted
    else if (ch === ',' && !quoted) { out.push(cur); cur = '' }
    else cur += ch
  }
  out.push(cur)
  return out
}

function table(file) {
  const [head, ...rows] = readFileSync(file, 'utf8').trim().split(/\r?\n/)
  const names = cells(head)
  return rows.map((r) => Object.fromEntries(cells(r).map((v, i) => [names[i], v])))
}

const before = table(resolve(here, 'before', 'takes', 'takes_summary.csv'))
const after = table(resolve(root, 'results', 'takes_summary.csv'))
const figures = [
  'alzona_tuning_cents', 'alzona_tuning_take_cents', 'pitch_peak_shift_ms',
  'on_her_notes_after', 'alzona_within_25_of_tuning', 'singer_sang', 'part_spread_cents',
  'runner_up_spread_cents', 'notes_heard', 'tuning_vs_a440_cents', 'within_15_a440',
  'within_15_nearest_a440', 'within_15_alzona', 'within_25_alzona', 'within_50_alzona',
  'notes_vs_alzona_note', 'median_error_vs_alzona_note', 'within_25_alzona_note',
]
const lines = ['take,figure,before,after']
for (const a of after) {
  const b = before.find((r) => r.take === a.take) ?? {}
  for (const f of figures) lines.push([a.take.slice(0, 19), f, b[f] ?? '', a[f] ?? ''].join(','))
}
writeFileSync(resolve(here, 'results', 'takes_before_after.csv'), lines.join('\n') + '\n')
console.log(lines.join('\n'))

// Offset of the first stretch: predicted from the player and the backend, and found.
const alz = resolve(root, '..', 'alzona-final')
const rows = ['take,lead_in_s,lag_ms,predicted_offset_s,found_offset_s,difference_ms']
for (const a of after) {
  const S = JSON.parse(readFileSync(resolve(root, 'results', `${a.take}_check.json`), 'utf8'))
  const meta = JSON.parse(readFileSync(resolve(alz, 'recordings', `${a.take}.json`), 'utf8'))
  const song = meta.song === 'lupang-hinirang' ? '' : meta.song
  const M = JSON.parse(readFileSync(resolve(alz, 'source', 'harmony', song, 'manifest.json'), 'utf8'))
  const predicted = 0.060 + meta.lag_ms / 1000 - M.lead_in
  const found = S.segments[0].offset_s
  rows.push([basename(a.take).slice(0, 19), M.lead_in, meta.lag_ms, predicted.toFixed(4),
    found.toFixed(4), (1000 * (found - predicted)).toFixed(1)].join(','))
}
writeFileSync(resolve(here, 'results', 'offset_vs_player.csv'), rows.join('\n') + '\n')
console.log(rows.join('\n'))
