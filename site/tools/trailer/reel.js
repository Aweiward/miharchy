// The music grid of both cuts: 102 BPM. t(beat) is the 60 fps frame that shows that beat.
const t = beat => Math.round(beat * 3600 / 102) / 60
const tl = gsap.timeline({ paused: true })
const $ = sel => document.querySelector(sel)
// HyperFrames sizes the root after this script. The cameras measure their windows before that.
Object.assign($("#root").style, { width: $("#root").dataset.width + "px", height: $("#root").dataset.height + "px" })

// A cut lands a hair before its frame, so rounding never shows the frame before.
const on = (sel, from, to) => {
  tl.set(sel, { autoAlpha: 1 }, Math.max(0, t(from) - .004))
  if (to) tl.set(sel, { autoAlpha: 0 }, t(to) - .004)
}
// Only the scene on screen is in the page. The others wait until every camera has measured its window.
const scenes = []
const scene = (sel, from, to) => {
  scenes.push(sel)
  tl.set(sel, { display: "block" }, Math.max(0, t(from) - .004))
  if (to) tl.set(sel, { display: "none" }, t(to) - .004)
}
const ready = id => {
  scenes.slice(1).forEach(sel => gsap.set(sel, { display: "none" }))
  window.__timelines[id] = tl
}
const from = (sel, a, b, beat, dur, ease) => tl.fromTo(sel, a, { ...b, duration: dur, ease: ease || "expo.out", immediateRender: false }, t(beat))

// Type: a plate slides out of its own edge, a word rises out of its mask.
const hide = (sel, state) => gsap.set(sel, state)
const plate = (sel, beat, dur) => { hide(sel, { xPercent: -102 }); tl.to(sel, { xPercent: 0, duration: dur || .42, ease: "expo.out" }, t(beat)) }
const plateR = (sel, beat, dur) => { hide(sel, { xPercent: 102 }); tl.to(sel, { xPercent: 0, duration: dur || .42, ease: "expo.out" }, t(beat)) }
const rise = (sel, beat, dur, stagger) => { hide(sel, { yPercent: 112 }); tl.to(sel, { yPercent: 0, duration: dur || .5, ease: "expo.out", stagger: stagger || 0 }, t(beat)) }
const drop = (sel, beat) => tl.to(sel, { xPercent: -102, duration: .2, ease: "power3.in" }, t(beat))

// The camera looks at a point of the footage (0 to 1) at a zoom, and never past its edge.
const view = (sel, x, y, z) => {
  const el = $(sel), w = el.parentNode.clientWidth, h = el.parentNode.clientHeight
  const edge = (v, size) => Math.min(0, Math.max(size - size * z, size / 2 - v * size * z))
  return { scale: z, x: edge(x, w), y: edge(y, h) }
}
const look = (sel, x, y, z) => hide(sel, view(sel, x, y, z))
const move = (sel, beat, beats, x, y, z, ease) => tl.to(sel, { ...view(sel, x, y, z), duration: t(beats), ease: ease || "expo.inOut" }, t(beat))

// A hit on the window: it jumps and settles.
const hit = (sel, beat, scale, dur) => from(sel, { scale: scale || 1.05 }, { scale: 1 }, beat, dur || .5)

// The slash crosses the frame and covers it on the beat.
const slash = beat => {
  tl.set("#slash", { opacity: 1 }, t(beat) - .17)
  tl.fromTo("#slash", { y: 2900 }, { y: -2900, duration: .34, ease: "none", immediateRender: false }, t(beat) - .17)
  tl.set("#slash", { opacity: 0 }, t(beat) + .17)
}
