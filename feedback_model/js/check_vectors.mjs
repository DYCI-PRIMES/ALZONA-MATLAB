// Back-to-back test: run a JavaScript in-tune display over the frames in
// feedback_vectors.json and compare its state, frame by frame, with the
// Simulink model's.
//
//   node check_vectors.mjs [vectors.json] [module.mjs]
//
// Defaults: ../feedback_vectors.json and ./tuning_feedback.mjs. The module must
// export createFeedback(params) -> step(hz, refCents) -> state, and
// deviation(hz, refCents) -> cents. Exits with code 1 on any mismatch.

import { readFileSync } from 'node:fs'
import { resolve, dirname } from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'

const here = dirname(fileURLToPath(import.meta.url))
const [jsonArg, moduleArg] = process.argv.slice(2)
const J = JSON.parse(readFileSync(jsonArg ?? resolve(here, '..', 'feedback_vectors.json'), 'utf8'))
const impl = await import(pathToFileURL(resolve(moduleArg ?? resolve(here, 'tuning_feedback.mjs'))).href)

let failed = false
for (const v of J.vectors) {
  const step = impl.createFeedback(J.parameters)
  let wrong = 0
  let firstWrong = -1
  let worstDev = 0
  for (let k = 0; k < v.frames; k += 1) {
    const state = step(v.hz[k], v.ref_cents[k])
    if (state !== v.state[k]) {
      wrong += 1
      if (firstWrong < 0) firstWrong = k
    }
    if (v.hz[k] > 0) {
      worstDev = Math.max(worstDev, Math.abs(impl.deviation(v.hz[k], v.ref_cents[k]) - v.dev[k]))
    }
  }
  const ok = wrong === 0 && worstDev <= 1e-5
  if (!ok) failed = true
  const where = firstWrong < 0 ? '' : `, first at frame ${firstWrong + 1}`
  console.log(`${ok ? 'PASS' : 'FAIL'}  ${v.name}: ${v.frames} frames, ${wrong} states differ${where}; `
    + `dev differs by at most ${worstDev.toExponential(2)} cents`)
}
console.log(failed ? 'back-to-back test FAILED' : 'back-to-back test passed: every frame matches the model')
process.exit(failed ? 1 : 0)
