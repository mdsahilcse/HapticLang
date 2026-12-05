# HapticLang judging slides

Working copy in the [organizer's order](https://snh.hiringspectov.com/submission/format/). Confirm the registered name and project ID before submission. The challenge code may differ from the assigned project ID.

## 1. HapticLang

Universal Haptic Communication Layer<br>
App Development · SNH-AD-02

Opening question for the audience — Can you tell “turn left now” from “turn right soon” with your phone in your pocket?

## 2. A buzz leaves the next action unclear

A pedestrian in a crowded station might miss spoken directions. Checking a screen takes attention away from the path. A single buzz says something happened, but gives no direction or timing.

Our first use case is a controlled navigation exercise. People who prefer touch can practice while stationary. App developers can describe a cue without specifying the phone’s motor.

## 3. Two small patterns make four messages

| Direction | First group | Timing | Final group |
| --- | --- | --- | --- |
| Left | Short, long | Soon | One tap |
| Right | Long, short | Now | Two taps |

Mix either direction with either ending. A longer pause separates the groups.

Show the phone timeline for Left / Now. At standard pace it lasts 1.28 seconds. Switch to Right and point to the unchanged ending.

## 4. How a phone reads a cue

`{"version":1,"kind":"navigation","direction":"left","timing":"now"}`

Flutter passes this message to a Dart encoder. The encoder validates the fields and uses the selected pace to calculate each pulse and pause. The timeline and the phone adapter read the same sequence. The core exercise runs locally without a server or account.

Show one setting that changes playback on the tested device. Name the applied output. Describe the local storage used in the recorded build.

## 5. Can people read it by touch?

Play a known cue, change just the direction, then invite the audience to identify a hidden cue. The exercise presents each combination twice in shuffled order. Score direction, timing and the whole message separately. A person who consistently gets direction right but misses urgency gives us a specific part of the pattern to improve.

Report the actual number of participants, completed trials, device and conditions. Until a physical pilot is recorded, describe this as the evaluation plan. Keep visual practice separate.

## 6. App Development checklist

- Flutter and Dart target Android and iOS.
- The local encoder, study controller and platform adapters handle the core workflow.
- Android uses the vibrator API. iOS uses Core Haptics.
- Core practice requires no account or hosted backend.
- Before export, copy the verified persistence implementation, deployment artifacts, tested devices and outstanding platform limits from BUILD_STATUS.md. Include any transport actually demonstrated.
- Disclose Claude Code implementation assistance, ChatGPT/Codex design and review assistance, and the dependencies shipped in the build.
