// Write the small table of ALZONA's tuning that the robot page reads
// (dycinovus/src/songs/alzonaTuning.json), from what MATLAB measured on her
// part files (results/part_tuning.json, made by takecheck/measure_part_tuning.m).
//
//   node tools/export_tuning_json.mjs <part_tuning.json> <out.json>
//
// The page's in-tune light judges the singer against ALZONA's own tuning, not
// against A440, so it needs one number per song and part: how many cents her
// recording of that part sits above (+) or below (-) A440. Only that is kept,
// rounded to 0.01 cents - a hundredth of a cent is far below anything a singer
// or the light can tell apart, and a short file is easy to check by eye.
//
// The output has no time stamp of its own (made_by names the MATLAB run it came
// from), so running this again on the same input gives the same bytes.

import { readFileSync, writeFileSync } from 'node:fs'

const [inPath, outPath] = process.argv.slice(2)
if (!inPath || !outPath) {
  console.error('usage: node tools/export_tuning_json.mjs <part_tuning.json> <out.json>')
  process.exit(2)
}

const src = JSON.parse(readFileSync(inPath, 'utf8'))
if (!src.songs || typeof src.songs !== 'object') {
  console.error(`${inPath}: no "songs" in it - is this results/part_tuning.json?`)
  process.exit(1)
}

// Soprano, alto, tenor, bass first, in that order, so the file reads like a
// score; any other part name is kept after them rather than dropped.
const SATB = ['soprano', 'alto', 'tenor', 'bass']
const round2 = (x) => Math.round(x * 100) / 100

const songs = {}
for (const id of Object.keys(src.songs).sort()) {
  const parts = src.songs[id].parts ?? {}
  const names = [...SATB.filter((p) => p in parts),
    ...Object.keys(parts).filter((p) => !SATB.includes(p))]
  const row = {}
  for (const p of names) {
    const cents = parts[p]?.cents
    // A part MATLAB could not measure has no number; leaving it out lets the
    // page fall back to the song's other parts instead of using a made-up 0.
    if (Number.isFinite(cents)) row[p] = round2(cents)
  }
  if (Object.keys(row).length) songs[id] = row
}

const out = {
  made_by: `tools/export_tuning_json.mjs from results/part_tuning.json `
    + `(${src.made_by ?? 'unknown run'}); cents vs A440, + = sharp, rounded to 0.01`,
  songs,
}
writeFileSync(outPath, `${JSON.stringify(out, null, 2)}\n`)
const n = Object.values(songs).reduce((s, r) => s + Object.keys(r).length, 0)
console.log(`wrote ${outPath}: ${Object.keys(songs).length} songs, ${n} parts`)
