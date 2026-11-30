// The singer's "in tune" display, frame by frame - a JavaScript port of
// feedback_reference.m / tuning_feedback.slx, written from the "rules" in
// ../feedback_vectors.json. It is a reference for the team's own version, not
// part of the live page.
//
//   import { createFeedback } from './tuning_feedback.mjs'
//   const step = createFeedback({ TOL_IN, TOL_OUT, HOLD_FRAMES, SILENCE_FRAMES })
//   const state = step(hz, refCents)   // once per analysed frame, 60 per second
//
// Check it (or any module exporting the same two functions):
//   node check_vectors.mjs [../feedback_vectors.json] [module.mjs]

export const SILENT = 0
export const LISTENING = 1
export const IN_TUNE = 2
export const FLAT = 3
export const SHARP = 4

// Cents from the nearest semitone of the REFERENCE tuning (not A440):
// -50 <= dev < 50. refCents is the reference in cents vs A440.
export function deviation(hz, refCents) {
  const semis = 12 * Math.log2(hz / 440) - refCents / 100
  return 100 * (semis - Math.floor(semis + 0.5))
}

export function createFeedback({ TOL_IN, TOL_OUT, HOLD_FRAMES, SILENCE_FRAMES }) {
  let shown = SILENT
  let pending = 0 // the verdict waiting to be shown (0 = none)
  let seen = 0 // voiced frames in a row it has been seen
  let quiet = 0 // frames in a row with no pitch

  return function step(hz, refCents) {
    if (!(hz > 0)) {
      quiet += 1
      // A breath or a missed frame changes nothing; a real pause clears the screen.
      if (shown !== SILENT && quiet >= SILENCE_FRAMES) {
        shown = SILENT
        pending = 0
        seen = 0
      }
      return shown
    }
    quiet = 0
    const dev = deviation(hz, refCents)
    // Hysteresis: harder to leave IN_TUNE than to enter it.
    const tol = shown === IN_TUNE ? TOL_OUT : TOL_IN
    const verdict = Math.abs(dev) <= tol ? IN_TUNE : dev < 0 ? FLAT : SHARP
    if (verdict === pending) seen += 1
    else {
      pending = verdict
      seen = 1
    }
    if (shown === SILENT) shown = LISTENING
    else if (verdict !== shown && seen > HOLD_FRAMES) shown = verdict
    return shown
  }
}
