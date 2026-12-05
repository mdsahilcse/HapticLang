# Mobile design review · 5 December 2026

On the Android 16 emulator, I checked Communicate, Studio, Calibrate, Decode, Insights and Device at the system’s 200% font setting. The original Communicate tab split inside the word. Studio offered to play a vibration even when the emulator could only show the sequence. I checked the revised screens in dark mode at the same scale. Compose fits on one line and Studio offers a preview on the emulator. The review used the system font fallback. Roobert needs a separate layout check once licensed files are available.

## Reading the timeline

Keep the legend next to the drawing. Suggested wording is “Wider pulses last longer. Taller pulses feel stronger. The line below each group marks its meaning.” Label the groups with the actual message fields, such as Left, 50–200 m and Please confirm. Add a smooth-to-crisp key when texture is available. During a blind trial keep the meanings hidden until the answer is submitted.

For a future legend, use solid green for direction or category, blue for distance or count, charcoal for confirmation and red for attention. On the light background use #3A5C0F, #245A87, #171A16 and #A1301C. On the dark background use #C6F06C, #91CCFF, #EEF1EA and #FFB4A6. Keep text labels so the groups can be identified without colour. Actual playback depends on the device and the selected pattern.

## Earlier four-cue trainer review


Recheck each observation against the latest build. Keep working changes and add regression coverage.

### What a person should see

Open Learn directly. Give the rhythm and the play control priority. Explain the selected cue in ordinary words, for example “Short then long means left. Two taps mean now.” Make it easy to change just one part and compare. Keep device details in settings or the Studio inspector. Use a single clear action per step, modest headings, real icons, and compact controls. Remove redundant titles, tutorial prose, decorative panels and status badges. The references in MASTER_PROMPT.md illustrate how familiar audio tools handle time, playback and navigation.

Use the same time scale when comparing cues at the same width and profile. Mark elapsed time and the gap between groups. Keep labels legible at 360 px and 200% text by stacking them outside the drawing when needed. Show an unmistakable keyboard focus ring around selected and filled controls. Test phone portrait, narrow desktop and 1440 px in both themes. Keep unavailable actions out of the main path and give a clear recovery when a device cannot vibrate.

### Reliability and evidence

- Claim the playback request before awaiting native dispatch. Invalidate stale responses on stop, replacement, disposal and lifecycle interruption. Exercise a delayed adapter and ensure an old cancellation cannot stop a newer play.
- Bind scoring to the current completed presentation. Reject foreign, premature, late and duplicate answers. Retry the same cue after failed playback without scoring. Remove answer hints from semantics as well as the visible screen. Keep the profile and actual output stable through a block.
- Reject fractional schema versions and malformed profile values. Migrate known older profiles deliberately. Exercise import size and bounds before decoding.
- Preserve the OS default or a comfortable supported intensity. Distinguish fixed strength, amplitude, true carrier Hz and Apple sharpness. Check valid frequency range, envelope size and timing support before dispatch. Preserve the grammar in fallback. Record requested and applied settings separately.
- Cover all four messages across both paces and both carrying contexts with simulated capability fixtures. Record physical observations separately.

See the eight-factor matrix in MASTER_PROMPT.md. Keep going through persistence, exchange and the remaining local milestones when a platform SDK or device is missing.

### First rendered review

Isolated Flutter widget renders of Learn and Studio at 390, 360 (2× text), 800 and 1440 showed the following. These used a substitute font and a minimal shell. Verify final icons and type in the packaged app.

- At 360 with large text, the ends of Direction and Timing fade out. Make those labels readable even when the group is narrow.
- Hide the Space shortcut hint on touch layouts. Remove the scenario line and move schema version into technical details.
- Make Play the filled primary button on Learn. Place the recognition exercise after the practice choices or give it a quieter secondary action. Rename Vocabulary to “All four cues”.
- Replace generic introductory instructions with a short explanation tied to the chosen rhythm. On wide screens align the comparison rows to one shared time scale so the pause lands in the same place.
- Studio promises phone sending before pairing is available. Name the actual transfer action and clearly identify manual transfer.

The complete shell renders in design/review/first confirm the issue. Use ordinary language throughout. For example, “This device can show the rhythm on screen” explains preview mode. “Your pace stays the same for all eight cues” explains the test. Replace “exact-cue” with “both answers correct”. Avoid exposing raw capability errors unless the person opens device details.
