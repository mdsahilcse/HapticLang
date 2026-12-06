# HapticLang tutorial — every feature, step by step

This guide is the written version of the narrated video [HapticLang-tutorial.mp4](HapticLang-tutorial.mp4) (8:30, 9 chapters, English captions in [HapticLang-tutorial.srt](HapticLang-tutorial.srt)). The screens were recorded on the Android emulator. On a phone that can vibrate, the **Preview** buttons read **Feel**. Any scores shown in the video are emulator practice, not real recognition results.

## Chapters

| Time | Chapter |
| --- | --- |
| 0:00 | [Start here](#1-start-here) |
| 0:29 | [Build a message in Fields](#2-build-a-message-in-fields) |
| 2:22 | [Turn text into a rhythm](#3-turn-text-into-a-rhythm) |
| 3:14 | [Tune a buzz in Studio](#4-tune-a-buzz-in-studio) |
| 4:21 | [See what your phone can play](#5-see-what-your-phone-can-play) |
| 4:57 | [Calibrate for your hand](#6-calibrate-for-your-hand) |
| 5:37 | [Try a blind Decode round](#7-try-a-blind-decode-round) |
| 6:41 | [Learn from the results](#8-learn-from-the-results) |
| 7:24 | [Practise the original four cues](#9-practise-the-original-four-cues) |

## 1. Start here

_Video: 0:00_

**At a glance:** Short then long → Left · Long then short → Right · Compose → Fields or Write · Preview on screen · Feel on a phone

1. A buzz can tell you which way to turn. In Haptic Lang, a short buzz followed by a long one means left.
2. A long buzz followed by a short one means right. Let's make a message, feel it, and see how much we can read without looking.
3. Start on Compose. Fields is for directions and alerts. Write turns the text you type into a rhythm.
4. I'll show you the screens on an Android emulator. When it says Preview, watch the bars on screen. On a phone that can vibrate, use Feel.

## 2. Build a message in Fields

_Video: 0:29_

**At a glance:** Pick a sample or build your own · Two ticks → 50–200 m · Routine → Once · Important → Twice · Critical → 3 ticks, then twice · Held buzz → Please confirm · In hand · On a desk · In pocket · Walking / transit · Width → Time · Height → Strength · Shade → Texture · How it is built → Meaning by group · Decoding check → Reads the timing back · Message · Call · Calendar · Alarm · Count → 1, 2–5, or 6+ · Structured input → Edit JSON · Use message · Copy

1. Choose Navigation and tap Turn left in one hundred fifty metres. That's a sample you can change. Pick left, right, straight or U-turn. Use the distance buttons or slide to a number.
2. The buzz tells you the distance range. Here, two little ticks mean fifty to two hundred metres.
3. Pick Routine and the message plays once. Important plays it twice. Critical adds three quick ticks up front, then plays the message twice.
4. Confirmation can ask for a reply, mark a reply as confirmed or rejected, or leave it out. Here, one long held buzz means please confirm.
5. Choose where you'll carry the phone. In hand, on a desk, in your pocket, or walking or in transit. A pocket can make a buzz harder to feel.
6. The pocket setting adds more strength, time and space between pulses where the phone supports it. The message still means the same thing.
7. Scroll to Tactile sequence and play it. Wider bars last longer, taller bars ask for more strength, and the shade shows the texture.
8. The moving line shows where you are. Tap Stop any time. Under How it is built, you can check each piece of the pattern.
9. The decoding check shows what the app can read back from the pulse and pause lengths.
10. It already knows whether you're sending a direction or an alert, and what timing profile you're using. On this phone shows what your phone can play and what it will show on screen.
11. Switch to Notification. Try a new message, a call, a calendar event or an alarm. The first pulses tell you which kind it is.
12. The ticks now mean how many. One, two to five, or six or more. The urgency and reply choices still work the same way.
13. If you'd rather enter the fields as code, scroll to Structured input. Tap Edit JSON, paste or change the message, and tap Use message.
14. It checks the format before opening it. Use Copy to put the message on your clipboard.

## 3. Turn text into a rhythm

_Video: 2:22_

**At a glance:** Type, paste or pick a sample · Clear with × · Up to 160 bytes · Previous and Next part · Play each part · Draft clears when the app closes · 0 = Short · 1 = Long · 8 pulses per byte · Longer pause between bytes · Exact text read-back

1. Go back to the top of Compose and choose Write. Type Hi, paste text, or tap a sample. Other languages and emoji work too. Tap the X to clear your draft.
2. The counter shows how much room you have left, up to one hundred sixty bytes. Emoji often take more space than a letter.
3. Play the rhythm or preview it. Long text is split into small parts. Tap the arrows to choose a part, then press play again.
4. If you change the text, move to another part, or switch to Fields, the current playback stops. Keep a copy somewhere else if you want to save the draft.
5. Open How text becomes touch. Your phone first writes the text as bytes, which are groups of eight zeroes or ones. A zero gets a short pulse. A one gets a long one. Longer pauses tell you where the next byte starts.
6. The app checks that it can get your exact text back. For a quick direction or alert, I'd stick with Fields.

## 4. Tune a buzz in Studio

_Video: 3:14_

**At a glance:** Comfortable strength · Weakest felt strength · Pulse length · Contrast · Gaps · Smooth ↔ Crisp · Resulting timing in milliseconds · Play edited ↔ Play saved · Environment · Save to my profile · Discard · Practise one pattern at a time · Copy pattern as JSON

1. In Studio, you're working with the last message from Fields. The sliders change how the shared rhythm feels. Comfortable strength is how strong the clearest buzz should be.
2. Weakest felt strength is the quietest one you can notice. A phone with a fixed strength still plays the timing.
3. Pulse length changes how long each buzz lasts. Short and long contrast makes those two easier to tell apart. Gap length changes the pauses.
4. Smooth to crisp changes the texture on phones that support it. Try one slider at a time. Resulting timing shows the new lengths in milliseconds.
5. Try the edited version. Then play the saved version to compare. Try the environment setting here too.
6. When it feels right, tap Save to my profile. Discard puts the saved values back. Once you save, the same settings apply to your other messages.
7. Open a section under Vocabulary. Play just Left, or just one distance, urgency or reply pattern. Switch to Notification in Fields to practise its vocabulary.
8. To take a complete pattern out of the app, tap Copy pattern as JSON. It includes the fields, the current profile and every pulse and pause.

## 5. See what your phone can play

_Video: 4:21_

**At a glance:** Device → Reported hardware · Android frequency · iPhone sharpness · Adaptation of the current message · Last native reply · Check again

1. Tap the little vibration icon to open Device. It checks for a motor, strength control and texture controls. A supported Android can change frequency, meaning how fast the motor vibrates.
2. A supported iPhone changes how sharp a buzz feels. Some phones can only play the rhythm.
3. Scroll to Adaptation of the current message to see what will play as requested and what gets simplified. A long pattern can run out of room for texture control.
4. The phone can still play it with strength control or timing when available. You can also see the last reply from the phone after playback. Tap Check again to refresh.

## 6. Calibrate for your hand

_Video: 4:57_

**At a glance:** On a phone with vibration · Find the weakest pulse you can feel · Choose a comfortable strength · 6 short-or-long trials · 6 two-or-three-tick trials · Choose your placement · Apply to my profile · Calibrate again · Reset to defaults

1. Open Calibrate and hold a real phone the way you'll normally use it. Tap Start calibration. If it can change strength, play a pulse and tap Nothing yet until you feel one. Then tap I felt it.
2. Next, try a clear and comfortable strength. With a fixed-strength motor, the app moves straight to the timing questions.
3. Now play each pulse and decide if it's short or long. You can play it again. There are six tries. Next, count two or three quick ticks, for six more tries. A mix-up helps the app learn what it needs to space out.
4. Pick where you carry the phone and tap Apply to my profile. Read the summary to see what changed. You can calibrate again any time or tap Reset to defaults from the first screen to start over.

## 7. Try a blind Decode round

_Video: 5:37_

**At a glance:** Navigation or Notification · 4, 8 or 12 messages · Felt and on-screen results are labelled · Play message → Answer · Play again if needed · Choose all four fields · Check answer · Next message · End the round if needed · Every field must match · Mean answer time · New session · Open Insights

1. In Decode, pick Navigation or Notification, and choose four, eight or twelve messages. Keep the same profile and placement for the round.
2. A phone can play the real vibration with the answer hidden. On an emulator, watch the rhythm instead. The app labels those results as on screen.
3. Tap Start blind session, then Play message. Wait until it finishes. If you need another go, tap Play again. Pick all four answers.
4. In Navigation, that's direction, distance, urgency and confirmation. In Notification, it's type, count, urgency and confirmation.
5. Tap Check answer. The app shows which parts you got right and what it actually played. Tap Next message to go on or End if you need to stop.
6. If vibration becomes unavailable, start a fresh round so the results describe one kind of playback.
7. Finish the round to see how many messages you got completely right and how long you took on average. A whole message is only right if all four fields match.
8. Start a new session to try again, or open Insights to see which parts gave you trouble.

## 8. Learn from the results

_Video: 6:41_

**At a glance:** Whole message and field scores · Most common mix-ups · Recommendations → Apply · Before vs after · Compare like with like · History · Copy CSV · Clear history requires confirmation · Works offline

1. Insights shows your latest round. You get one score for whole messages, and one for each field.
2. Most common mix-ups tells you which answer you picked instead. If the app suggests something like wider gaps, press Apply to save it to your profile.
3. Try another round after you change the profile. Before versus after compares rounds in the same message type and playback mode. Do a few rounds before deciding if your adjustment helped. One small round can swing a lot.
4. Scroll down to History to see past sessions, or tap Copy CSV to take your results into a spreadsheet. You can clear all Decode sessions here too.
5. You'll see a confirmation first. The app works offline, and its profiles and results live on the phone.

## 9. Practise the original four cues

_Video: 7:24_

**At a glance:** More → Four-cue trainer · Direction + timing · Left soon · Left now · Right soon · Right now · 1 tap = Soon · 2 taps = Now · Check comfort · 8 cues · 2 answers each · Playback interruption → Replacement cue · Separate vibration and on-screen results · Direction · Timing · Both correct · Review your mix-ups · Hand or pocket · Pulse spacing · Strength · Device details · Copy results · Clear results

1. If four fields feel like a lot, tap the three-dot menu and open Four-cue trainer. It's an earlier, simpler exercise. This one asks only which way to turn and how soon to do it.
2. On Practice, choose left or right and soon or now. You can also play each of the four cues by itself. The start tells you the direction, and the ending gives you one tap for soon or two for now.
3. Open Test and use Check comfort before you start. The trainer plays eight cues. For each one, answer which direction and how soon.
4. If playback stops before you can answer, the trainer gives you a replacement. You can end the test early.
5. History shows how many directions and timings you got right, plus your mix-ups. Vibration tests and on-screen practice have separate sections.
6. History can suggest a different spacing or send you back to the right part of Practice.
7. In the trainer's Settings, play the comfort check, choose hand or pocket, and try standard or spaced pulses. Change strength if the motor supports it. Device details tells you what the trainer can use.
8. You can copy or clear the trainer results here. Then go back to Compose to build another message.

## Quick reference: the tactile grammar

| Part | Value | How it feels |
| --- | --- | --- |
| Attention | Critical only | three quick ticks first |
| Direction | Left / Right / Straight / U-turn | short·long / long·short / long / long·long |
| Category (Notification) | Message / Call / Calendar / Alarm | short·short / long·long / short·long·short / long·short·long |
| Distance | Over 200 m / 50–200 m / under 50 m | 1 / 2 / 3 ticks |
| Count (Notification) | 1 / 2–5 / 6 or more | 1 / 2 / 3 ticks |
| Urgency | Routine / Important / Critical | once / twice / attention ticks then twice |
| Confirmation | None / Please confirm / Confirmed / Rejected | nothing / one held buzz / soft-then-strong pair / three falling long pulses |
| Write mode | any text, up to 160 UTF-8 bytes | 8 pulses per byte: short = 0, long = 1 |
