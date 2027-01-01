// Follow the Omarchy theme: the theme folder and theme.name change as omarchy-theme-set changes them, one theme a beat.
// Each change happens off camera, so the first frame of a beat is the whole new theme.
// core meta.set {"metas":[{"scope":"global","owner":0,"key":"miharchy.followOmarchyTheme","value":"true"}]}
var THEMES = ["tokyo-night", "gruvbox", "catppuccin-latte", "retro-82", "everforest", "rose-pine", "hackerman", "catppuccin"]
function wear(name) { Quickshell.execDetached(["sh", "-c", 'd=$HOME/.local/state/omarchy/current; rm -rf "$d/theme"; cp -r "${OMARCHY_PATH:-/usr/share/omarchy}/themes/$0" "$d/theme"; echo "$0" > "$d/theme.name"', name]) }
when(library, function() {
  put(window.width + 40, 0)
  start("Pepper&Carrot")
  wear(THEMES[0])
  when(function() { return library() && theme.themed }, function() {
    roll(8.5, false)
    // The film frame each theme starts on, as t() in reel.js rounds it. The scene starts on beat 40, or 24 in the tall cut.
    var first = tall ? 24 : 40, frame = function(beat) { return Math.round(beat * 3600 / 102) }
    for (let b = 1; b < 8; b++) at((frame(first + b) - frame(first)) / 60 / BEAT, function() {
      var old = String(theme.accent)
      rec.paused = true
      wear(THEMES[b])
      when(function() { return theme.themed && String(theme.accent) !== old }, function() { rec.paused = false })
    })
  })
})
