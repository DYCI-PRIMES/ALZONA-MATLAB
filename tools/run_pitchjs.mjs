// Run ALZONA's own browser pitch detector (dycinovus/src/pitch.js) over a
// recording, frame by frame, exactly as the live page does - so MATLAB can
// check it against a reference and against known test tones.
//
//   node run_pitchjs.mjs <in.f32> <sampleRate> <out.csv> [hop] [--no-gate]
//
// <in.f32> is mono audio as raw little-endian float32 (MATLAB writes it with
// fwrite(fid, x, 'float32')). Like Sing.jsx: a 2048-sample window, the room's
// noise floor learned by NoiseFloor and passed to detectPitch as the gate.
// The live page analyses once per screen refresh, so the default hop is
// sampleRate/60 samples.
//
// --no-gate: like the live singing panel, songs/Leader.jsx, which calls
// detectPitch(buffer, sampleRate) with NO gate argument, so pitch.js uses its
// own default floor. The gate column is then written as NaN. Without the flag
// the output is exactly what it always was.
//
// Writes one row per frame: t (seconds, window centre), hz (-1 = no pitch),
// raw (the candidate it found even when it refused it, -1 if none),
// clarity, rms, gate, why.

import { readFileSync, writeFileSync } from 'node:fs'
import { pathToFileURL } from 'node:url'
import { resolve, dirname } from 'node:path'
import { fileURLToPath } from 'node:url'

const here = dirname(fileURLToPath(import.meta.url))
const PITCH = resolve(here, '..', '..', 'alzona-final', 'dycinovus', 'src', 'pitch.js')
const { detectPitch, NoiseFloor } = await import(pathToFileURL(PITCH).href)

const args = process.argv.slice(2)
const noGate = args.includes('--no-gate')
const [inPath, srArg, outPath, hopArg] = args.filter((a) => a !== '--no-gate')
if (!inPath || !srArg || !outPath) {
  console.error('usage: node run_pitchjs.mjs <in.f32> <sampleRate> <out.csv> [hop] [--no-gate]')
  process.exit(2)
}
const sr = Number(srArg)
const raw = readFileSync(inPath)
const x = new Float32Array(raw.buffer, raw.byteOffset, Math.floor(raw.byteLength / 4))
const SIZE = 2048
const hop = hopArg ? Number(hopArg) : Math.round(sr / 60)

const floor = new NoiseFloor()
const lines = ['t,hz,raw,clarity,rms,gate,why']
const buf = new Float32Array(SIZE)
for (let start = 0; start + SIZE <= x.length; start += hop) {
  buf.set(x.subarray(start, start + SIZE))
  let lvl = 0
  for (let i = 0; i < SIZE; i += 1) lvl += buf[i] * buf[i]
  lvl = Math.sqrt(lvl / SIZE)
  const gate = floor.update(lvl)
  const r = noGate ? detectPitch(buf, sr) : detectPitch(buf, sr, gate)
  const t = (start + SIZE / 2) / sr
  const raw = r.hz > 0 ? r.hz : (r.raw ?? -1)
  const gateText = noGate ? 'NaN' : gate.toExponential(4)
  lines.push(`${t.toFixed(5)},${r.hz.toFixed(3)},${raw.toFixed(3)},${r.clarity.toFixed(4)},${r.rms.toExponential(4)},${gateText},${r.why}`)
}
writeFileSync(outPath, lines.join('\n') + '\n')
console.log(`${lines.length - 1} frames -> ${outPath}`)
