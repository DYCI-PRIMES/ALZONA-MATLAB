// Run ../../tools/run_pitchjs.mjs (ALZONA's own browser pitch detector, frame
// by frame exactly as the live page runs it) on many recordings, a few at a
// time, so a test set of a few hundred clips takes minutes instead of an hour.
//
//   node run_pitchjs_many.mjs <jobs.txt> <sampleRate> [parallel]
//
// jobs.txt holds one job per line: "<in.f32><TAB><out.csv>".
// Each job is its own run of run_pitchjs.mjs, so every clip starts with a fresh
// NoiseFloor - just as every new listening session on the page does.
// parallel defaults to 3: the laptop also runs the robot's backend.

import { readFileSync } from 'node:fs'
import { execFile } from 'node:child_process'
import { resolve, dirname } from 'node:path'
import { fileURLToPath } from 'node:url'

const here = dirname(fileURLToPath(import.meta.url))
const RUNNER = resolve(here, '..', '..', 'tools', 'run_pitchjs.mjs')

const [jobsPath, srArg, parArg] = process.argv.slice(2)
if (!jobsPath || !srArg) {
  console.error('usage: node run_pitchjs_many.mjs <jobs.txt> <sampleRate> [parallel]')
  process.exit(2)
}
const parallel = Math.max(1, Number(parArg ?? 3))
const jobs = readFileSync(jobsPath, 'utf8')
  .split(/\r?\n/)
  .filter((line) => line.trim())
  .map((line) => line.split('\t'))

const runOne = ([inPath, outPath]) =>
  new Promise((done, fail) => {
    execFile(process.execPath, [RUNNER, inPath, srArg, outPath], (err) =>
      err ? fail(new Error(`${inPath}: ${err.message}`)) : done())
  })

// A small pool: each worker takes the next job until none are left.
let next = 0
let finished = 0
const worker = async () => {
  while (next < jobs.length) {
    await runOne(jobs[next++])
    finished += 1
    if (finished % 20 === 0 || finished === jobs.length) {
      console.log(`pitch.js: ${finished}/${jobs.length} files`)
    }
  }
}
await Promise.all(Array.from({ length: Math.min(parallel, jobs.length) }, worker))
