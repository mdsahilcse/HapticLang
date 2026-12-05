# HapticLang Project Guidance

Work from this HapticLang folder. Keep application code, tests, design references, and project documentation together here. Inspect the current files and build status before starting a new turn.

Use `MASTER_PROMPT.md` as the product and engineering brief. The HTML and screenshots in `design/reference/` show the earlier mobile concept. Use them for the pulse timeline and visual language. The master brief defines current platform scope and behavior.

Claude Code owns app implementation and build verification. Codex or ChatGPT owns product design, design review, presentation, and demo materials. Across turns, record implemented features, the commands and devices used to verify them, unresolved issues, and the next concrete objective in `BUILD_STATUS.md` once implementation begins.

Track platform build status, native hardware checks, and participant results separately. Preserve source material and label simulated playback, sample data, and unverified hardware clearly. Keep installed SDKs, credentials, build caches, and downloaded repositories out of the project source.

## GitHub updates

The owner authorizes ongoing pushes of HapticLang project changes to `origin` at `mdsahilcse/HapticLang`. At the end of each completed change, review the diff, run the relevant checks, update build notes and affected release artifacts, commit the intended files and push to `main`. Verify the remote commit and report any checks or push failures. Coordinate with the other assistant if work overlaps. Preserve unrelated edits and remote history. Keep credentials, signing keys, private participant data, local caches and the installed ECC distribution out of Git. Changing repository visibility or submitting to the hackathon requires a separate request.
