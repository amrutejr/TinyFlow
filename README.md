# TinyFlow

Dictate into macOS apps with [TinyASR](https://github.com/dkaraush/tinyasr). The included model supports English, Spanish, Italian and Portuguese. Pick one language per recording. No account or network connection is needed for dictation after the build.

## New in 0.9

- **Personal dictionary** is available in the waveform menu. Enter only a preferred spelling to guide recognition. Add a misheard phrase if you also want automatic replacement.
- **Use nearby names for recognition** is off by default. With permission, TinyFlow checks up to 256 UTF-16 units before an unselected caret in the focused, nonsecure field. It picks up to 12 capitalized terms and prioritizes matching dictionary entries. This context is neither persisted nor included in Groq requests. A recognized name can still appear in the transcript.
- **Smart cleanup** uses TinyPar on this Mac to break longer passages into paragraphs. Technical style and disabling Smart cleanup skip this model. Short recordings may have no breaks.
- **Back-to-back dictation** joins English passages at the same verified caret within 45 seconds with Smart cleanup on. It skips snippets and Technical mode. A click, typing or app change ends the sequence. Interacting while transcription or Groq editing is pending leaves the new text in History instead of automatically inserting it.
- **Groq** selects examples for the speech, selected language and writing style. The validator checks numbers and negations within each list item. No dictionary list or previous dictations are sent as examples.

## Try the dictation editor

Open **Writing style → Try English smart cleanup** to preview changes locally. Edit the sample or pick another example. The preview applies English cleanup and your dictionary without using the microphone, Groq or History.

| Say this in one recording | Expected local result |
|---|---|
| Let’s meet at four. No, actually, make it six. | Let’s meet at 6. |
| Order 12 boxes. No, wait, make that 15. | Order 15 boxes. |
| Keep this. Send it now. Scratch that. Save it for later. | Keep this. Save it for later. |
| Can you, can you please send it? | Can you please send it? |

Corrections work within one recording. “Scratch that” needs a replacement sentence. It never deletes text from a previous recording. Recognition and punctuation can vary by voice and microphone.

## Menu bar

TinyFlow runs under the waveform icon without a Dock icon. On first launch, choose your permissions in Settings. After that, click the waveform to open Home or Settings. If the menu bar shows a warning on the waveform, choose **Enable automatic typing** to restore permission. Closing the window keeps dictation running. Start at login is optional. Keep the same app bundle in a stable location to minimize repeat approvals.

## First run

1. Open TinyFlow → Settings. Allow Microphone and enable TinyFlow in macOS System Settings → Privacy & Security → Accessibility (called Device Control and Data Access on some systems). Add TinyFlow.app with + if missing. After replacing an ad-hoc signed build, you may need to remove the old entry, re-add the app and approve its permissions again.
2. In System Settings → Keyboard, set the Fn / Globe action to **Do Nothing**. If Apple's Dictation uses a double press of Fn, choose another shortcut there. TinyFlow leaves system keyboard events intact.
3. Point at an editable text field in another app, or place the cursor in it. Hold **Fn** until the recording indicator appears, speak, then release to transcribe and paste. A hold starts after 160 ms. A quick single tap does nothing.
4. For hands-free dictation, **double-tap Fn** with less than 360 ms between taps. Tap Fn once more to finish and paste. The floating checkmark finishes and × discards. The limit is five minutes. When TinyFlow can observe a keyboard shortcut during a hold, it cancels that hold.
5. **Control + Option + Space** toggles recording if the shortcut is available. On keyboards that handle Fn entirely in hardware, use this fallback. The Home button records a preview inside TinyFlow. The menu bar waveform lets you reopen TinyFlow, copy the latest result or quit.

## Recording indicator and sounds

Open Settings → Recording indicator → Preview to simulate dictation with a sample waveform and sound effects. The preview uses neither microphone nor network. It is also available from the menu bar.

The black panel expands below the camera cutout on the display under the pointer. On a display without a cutout, it floats below the menu bar. Select Bottom in Settings for a floating pill above the Dock. The waveform uses recent microphone levels. The checkmark finishes recording and the × discards it. Processing and completion messages replace the controls after recording stops.

Short synthesized cues mark microphone start, recording stop and discard. The stop sound occurs before transcription finishes. Use Sound effects and its volume slider to adjust TinyFlow independently. The app respects your Mac’s output settings. If a speaker cue leaks into the microphone, lower the sound level or turn effects off.

## Smart cleanup

The optional **Smart cleanup** setting runs locally on English dictation before cloud editing. It handles clear spoken restarts, repeated fragments, fillers, some time and day corrections, and paragraph breaks. Quoted text is treated conservatively. Cloud edits are checked for changes to numbers, negation, links, email addresses, code and known terms. These are heuristics and can miss mistakes. Review the original in History when accuracy matters.

Open a History entry and edit a misheard name or short phrase. Review the proposed replacement, check **Remember**, then save. Matching is case-insensitive. You can also teach the Dictionary from edits in other apps. TinyASR uses up to 48 recent short corrections as on-device vocabulary hints. Names recognized in speech may appear in transcripts sent to Groq when enabled. No audio is used to retrain the model. **Clean again** reapplies the current local rules to the original using your selected language. Saving an edit changes your history entry and keeps its original transcript.

## Learning from corrections

**Dictionary → Learn spelling from my edits** is on by default. If you dictate “Please message Jonathon today” and change “Jonathon” to “Jonathan” in the destination, pause briefly at the corrected word. A short “Dictionary updated” notice appears when TinyFlow recognizes a spelling change. Undo the latest addition in the menu bar or Dictionary. You can edit or delete any rule.

For up to 30 seconds, TinyFlow checks the inserted range locally in the same focused field. It requires verified insertion, an accessible text range and a stable, isolated spelling change. Changing focus, starting another recording or disabling learning ends the check. It skips snippets, secure fields, long passages over 2,048 UTF-16 units and editors that hide the required text range. It avoids numbers, addresses, common grammatical changes and existing rules. The heuristics may miss corrections or learn an unintended substitution. The comparison is local, and only the learned word pair is saved to the dictionary. Dictation history is controlled separately.

## Spoken formatting

With English and Smart cleanup enabled, say commands between the items or at the beginning. TinyFlow converts them on this Mac before sending any text for optional cloud cleanup. The local version wins if the cloud edit changes the list structure.

| Say | Result |
|---|---|
| Bullet point send the draft, next bullet collect feedback | Two lines beginning with • |
| Sub bullet check links | Indented bullet |
| Start numbered list book the room, next item send invites | Numbered lines |
| End list, see you Friday | Return to prose after a blank line |
| New line or new paragraph | One or two line breaks |
| Hello comma how are you question mark | Hello, how are you? |

Commands are English heuristics. Quoted passages and code may skip formatting. The optional cloud prompt corrects spelling and grammar while preserving names and list markers. Disable Smart cleanup for literal dictation and disable Groq to skip cloud editing.

## Personalization and privacy

- **Dictionary** corrects whole words and phrases after recognition and optional cleanup. Enter the spelling TinyASR produces and the spelling you want. Matching is case-insensitive.
- **Snippets** expand a shortcut spoken on its own. A matching trigger bypasses Groq. Stored expansions and dictionary rules stay local in app preferences.
- **Writing style** changes the optional Groq editing instructions. Choose Automatic, Natural, Casual, Professional, Concise or Technical. Automatic chooses a style from the destination app identifier on your Mac. Chat apps use Casual, mail apps use Professional and supported developer tools use Technical. Unknown apps and browser tabs use Natural. Only the style instruction accompanies the transcript.
- **History** keeps up to 100 results in memory during a session. Saving between launches is off by default. Enabling it stores current and future history in local app preferences, including original text, output, app name, time and duration. Turning it off removes the saved history and leaves the session visible until quit. Use Clear all for immediate removal from the list. History and custom rules are not encrypted by TinyFlow.
- Home statistics use the results still visible in History, including expanded snippets. Words per minute divides output words by total recorded minutes.
- Fn detection samples the current Fn modifier state independently of Accessibility. With Accessibility enabled, TinyFlow also observes shortcut combinations in other apps and can paste. Without it, other apps’ Fn combinations may be indistinguishable from holding Fn, and dictation results remain available in History. Errors, silence and blocked pastes show in the indicator without bringing the main window forward. TinyFlow does not log keystrokes.

## Where your words go

TinyFlow remembers the editable field under the pointer when you release Fn or stop hands-free dictation. If no editable field is recognized, it tries the focused control in the original app. Keep that app active until insertion finishes. An already focused text box receives text at the caret or replaces your selection. For a newly focused box, TinyFlow tries to append after existing text. It skips controls marked as secure. The Home button always records a preview.

TinyFlow uses direct Accessibility insertion in native fields that expose the caret and character count. This path leaves the clipboard untouched. For web editors, fields with limited caret information and unsupported direct writes, TinyFlow sends Command-V automatically. When macOS disallows posting shortcuts, TinyFlow can use the editor’s Edit → Paste command. It checks the caret and inserted range when the app exposes them. **Inserted** means the editor reported the expected change. **Paste requested** means the app accepted the Paste command or a clipboard read was detected, but the destination could not be verified. **Check the text box** indicates uncertainty. Automatic retries are avoided to prevent duplicate text. Custom editors and remote desktops can restrict verification.

The original clipboard is restored after the paste unless it changes during delivery. If insertion is blocked or the clipboard was never read, TinyFlow can keep the transcript for manual paste. Disable **Copy text if insertion fails** to keep results only in History on failure. Clipboard managers may retain text. Avoid dictating secrets. Use **Test typing** in Settings, then click a blank text box within five seconds to test without recording.

## Engineering references

TinyFlow 0.9 takes design inspiration from TinyDictate’s [recognition context](https://github.com/caliperdynamics/TinyDictate/blob/13fe471811490d161becf5da01ecdd344914bef4/Sources/Transcriber.swift), [vocabulary](https://github.com/caliperdynamics/TinyDictate/blob/13fe471811490d161becf5da01ecdd344914bef4/Sources/Vocabulary.swift) and [successive dictations](https://github.com/caliperdynamics/TinyDictate/blob/13fe471811490d161becf5da01ecdd344914bef4/Sources/Continuation.swift). TinyFlow implements its own rules and Groq instructions and continues to insert once on release.

The v0.8 design draws on [FreeFlow’s editing pipeline](https://github.com/zachlatta/freeflow/blob/27d82a67668f4e43f9862907647da3222b5c92bb/Sources/PostProcessingService.swift), [Accio’s example-based editing](https://github.com/anuragmerndev/accio-ai/blob/da0bc94a7d669b74aa10980ef71bddcb2236fcd8/src/accio/polish.py), [LocalFlow’s fallback to local text](https://github.com/Saibhanupalla/LocalFlow/blob/12924f6a34866e037411b080f520a1585b482c2c/Sources/LocalFlow/DictationController.swift) and [VoiceInk’s correction review](https://github.com/Beingpax/VoiceInk/blob/04b5e38f78701be49c655cb4e8fa4b8df5e10318/VoiceInk/Features/Dictionary/AutoLearn/AutoLearnLocalReviewer.swift). TinyFlow implements its own local correction rules, short-lived insertion checks and test examples.

The independent paste implementation draws on the public behavior described in [VoiceInk’s cursor paster](https://github.com/Beingpax/VoiceInk/blob/04b5e38f78701be49c655cb4e8fa4b8df5e10318/VoiceInk/Infrastructure/SystemIntegration/Paste/CursorPaster.swift) and [Handy’s macOS paste implementation](https://github.com/cjpais/Handy/blob/cbde284ecdd9c157a9fea81ee7459b4967f9d840/src-tauri/src/paste_tx/macos.rs). Prompt design references include [VoiceInk templates](https://github.com/Beingpax/VoiceInk/blob/04b5e38f78701be49c655cb4e8fa4b8df5e10318/VoiceInk/Features/Enhancement/Templates/PromptTemplates.swift) and [Handy’s settings](https://github.com/cjpais/Handy/blob/cbde284ecdd9c157a9fea81ee7459b4967f9d840/src-tauri/src/settings.rs#L861).

## Optional Groq cleanup

Save a [Groq API key](https://console.groq.com/keys) in settings and turn on cleanup. This uses [GPT-OSS 20B on Groq](https://console.groq.com/docs/model/openai/gpt-oss-20b) for punctuation, filler removal and edits. The hosted service receives the transcript and editing instructions. Its terms, rate limits and potential charges apply. Audio stays on the Mac. The key is stored in macOS Keychain. Settings shows a saved-key indicator. Use Replace only to change the key. The app caches a successful lookup in memory until quit, replacement or removal. Automatic reads are noninteractive. If macOS requires approval, dictation continues locally. Choose Unlock Groq in the menu bar or Settings to explicitly request access. The macOS login Keychain prompt asks for your Mac login password. Never paste an API key into that prompt. Remove deletes it from Keychain and turns cleanup off.

A network failure, invalid key or incomplete response falls back to local text. AI edits can change meaning. Open any edited entry and choose **Show original** to review or copy the original text. This does not undo an earlier paste.

TinyFlow writes a temporary mono WAV during recording, then attempts to delete it after decoding or discarding. A crash or force quit can leave a temporary file.

## Build and test

Use macOS 14 or later, Apple's command line tools with Swift 5.10 or later, Git and a recent stable Rust toolchain with Cargo on PATH. The local build was tested on Apple Silicon. Quit a running copy before launching a second build to avoid shortcut conflicts.

```sh
./build.sh
open .build/TinyFlow.app
./test.sh
./speech-test.sh
```

To keep the same signing identity across your own builds, export `SIGN_IDENTITY` with your Apple Development certificate name or fingerprint before running either script. The build fails if that identity cannot sign. Without an identity the scripts ad-hoc sign the app, which can trigger fresh macOS permission and Keychain approvals after updates.

The first build fetches pinned TinyASR sources and model files from GitHub, builds the Rust static library, compiles Swift, creates the icon and signs the app. Rebuilding can require reauthorizing permissions. Public binary distribution would need separate signing and notarization. Tests exercise native text insertion and correction learning, a spoken time correction, Fn gesture transitions, dictionary and snippet behavior, use a synthetic English sample from macOS Samantha, initialize each supported language and check Groq fixtures without a key or microphone.

The optional speech suite generates eight short recordings with the installed Samantha voice and checks their final text after local recognition and cleanup. It needs no microphone access or Groq key. Voice versions can differ across macOS releases.

## Source map

- **Sources/App.swift**, **Home.swift** and **Preferences.swift** contain the window, dashboard, editors, recording indicator and menu.
- **Sources/FnGesture.swift** and **FnMonitor.swift** implement Fn timing and global event handling.
- **Sources/Library.swift** contains history, text rules and writing styles.
- **Sources/Notch.swift**, **NotchLayout.swift** and **Cues.swift** handle overlay behavior, placement and sound synthesis.
- **Sources/Dictation.swift** and **TextTarget.swift** handle the global shortcut, audio recording and paste.
- **Sources/Engine.swift** feeds 16 kHz audio to the TinyASR file decoder on a dedicated Swift actor.
- **Sources/Cleanup.swift** contains the editing prompt, Groq request and Keychain operations.

## License

TinyFlow is available under Apache-2.0. The build links [TinyASR at c2e03f2](https://github.com/dkaraush/tinyasr/tree/c2e03f26442ab2e4b9e14c3919a85eede2f86d84) and includes its en-es-it-pt speech model, TinyPar and Silero VAD. See LICENSE and TinyASR-LICENSE. Groq is an optional external hosted service. macOS system frameworks are provided by Apple.
