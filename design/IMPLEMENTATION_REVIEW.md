# Review for the next implementation pass

Recheck each observation against the latest build. Keep working changes and add regression coverage.

## What a person should see

Open Learn directly. Give the rhythm and the play control priority. Explain the selected cue in ordinary words, for example “Short then long means left. Two taps mean now.” Make it easy to change just one part and compare. Keep device details in settings or the Studio inspector. Use a single clear action per step, modest headings, real icons, and compact controls. Remove redundant titles, tutorial prose, decorative panels and status badges. The references in MASTER_PROMPT.md illustrate how familiar audio tools handle time, playback and navigation.

Use the same time scale when comparing cues at the same width and profile. Mark elapsed time and the gap between groups. Keep labels legible at 360 px and 200% text by stacking them outside the drawing when needed. Show an unmistakable keyboard focus ring around selected and filled controls. Test phone portrait, narrow desktop and 1440 px in both themes. Keep unavailable actions out of the main path and give a clear recovery when a device cannot vibrate.

## Reliability and evidence

- Claim the playback request before awaiting native dispatch. Invalidate stale responses on stop, replacement, disposal and lifecycle interruption. Exercise a delayed adapter and ensure an old cancellation cannot stop a newer play.
- Bind scoring to the current completed presentation. Reject foreign, premature, late and duplicate answers. Retry the same cue after failed playback without scoring. Remove answer hints from semantics as well as the visible screen. Keep the profile and actual output stable through a block.
- Reject fractional schema versions and malformed profile values. Migrate known older profiles deliberately. Exercise import size and bounds before decoding.
- Preserve the OS default or a comfortable supported intensity. Distinguish fixed strength, amplitude, true carrier Hz and Apple sharpness. Check valid frequency range, envelope size and timing support before dispatch. Preserve the grammar in fallback. Record requested and applied settings separately.
- Cover all four messages across both paces and both carrying contexts with simulated capability fixtures. Record physical observations separately.

See the eight-factor matrix in MASTER_PROMPT.md. Keep going through persistence, exchange and the remaining local milestones when a platform SDK or device is missing.

## First rendered review

Isolated Flutter widget renders of Learn and Studio at 390, 360 (2× text), 800 and 1440 showed the following. These used a substitute font and a minimal shell. Verify final icons and type in the packaged app.

- At 360 with large text, the ends of Direction and Timing fade out. Make those labels readable even when the group is narrow.
- Hide the Space shortcut hint on touch layouts. Remove the scenario line and move schema version into technical details.
- Make Play the filled primary button on Learn. Place the recognition exercise after the practice choices or give it a quieter secondary action. Rename Vocabulary to “All four cues”.
- Replace generic introductory instructions with a short explanation tied to the chosen rhythm. On wide screens align the comparison rows to one shared time scale so the pause lands in the same place.
- Studio promises phone sending before pairing is available. Name the actual transfer action and clearly identify manual transfer.

The complete shell renders in design/review/first confirm the issue. Use ordinary language throughout. For example, “This device can show the rhythm on screen” explains preview mode. “Your pace stays the same for all eight cues” explains the test. Replace “exact-cue” with “both answers correct”. Avoid exposing raw capability errors unless the person opens device details.
