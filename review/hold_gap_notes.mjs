// Reviewer's check: the alignment places each hold 45-115 ms after the robot
// logged it. That only matters if a note starts in between - then that note
// would get the wrong offset. For each hold: the logged and the found song
// time, how many notes (any part, at the time they are heard: contour t +
// song lag) start between them (+-50 ms), and the next note after the earlier.
//
//   node C:/Users/Robotics/Documents/alzona-matlab/review/hold_gap_notes.mjs
//
// The logged holds are from alzona-final/static/sing_debug.log ("HARMONY
// hold-at-boundary at=<playhead>"), plus the manifest's lead_in 0.32 s:
//   18:05 take: 22.43 -> 22.75;  18:08 take: 22.44, 22.47 -> 22.76, 22.79 and 55.81 -> 56.13
// Writes review/results/hold_gap_notes.csv.
import { readFileSync, writeFileSync } from 'node:fs'
import { resolve, dirname } from 'node:path'
import { fileURLToPath } from 'node:url'

const here = dirname(fileURLToPath(import.meta.url))
const results = resolve(here, '..', 'results')
const logged = {
  '2026-11-19_18-05-36_Isang-Mundo-Isang-Awit_alto': [[22.75]],
  '2026-11-19_18-08-48_Isang-Mundo-Isang-Awit_soprano-alto': [[22.76, 22.79], [56.13]],
}
const rows = ['take,logged_song_s,found_song_s,notes_starting_between,next_note_s']
for (const [take, holds] of Object.entries(logged)) {
  const S = JSON.parse(readFileSync(resolve(results, `${take}_check.json`), 'utf8'))
  const starts = S.notes.map((n) => n.t + S.song_lag_ms / 1000).sort((a, b) => a - b)
  holds.forEach((log, k) => {
    const found = S.segments[k].song_to
    const lo = Math.min(...log, found) - 0.05
    const hi = Math.max(...log, found) + 0.05
    const between = starts.filter((t) => t >= lo && t <= hi).length
    const next = starts.find((t) => t > Math.min(...log, found))
    rows.push([take.slice(0, 19), log.join(' '), found.toFixed(3), between, next.toFixed(3)].join(','))
  })
}
writeFileSync(resolve(here, 'results', 'hold_gap_notes.csv'), rows.join('\n') + '\n')
console.log(rows.join('\n'))
