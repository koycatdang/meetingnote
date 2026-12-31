# MeetingNote

**Private meeting notes for macOS.** MeetingNote records both sides of a call and transcribes Vietnamese, English and
Spanish entirely on your Mac.

[Website](https://mnote.sentrux.vn/en/) · [Download](https://github.com/koycatdang/meetingnote/releases/latest) · [Privacy](https://mnote.sentrux.vn/en/privacy.html) · [Tiếng Việt](README.vi.md)

![MeetingNote showing an example meeting with transcript, notes and summary](site/public/app-en.png)

## Features

- **Both sides of the call.** Your microphone and the sound your Mac plays are recorded separately and labelled Me and Others.
- **On-device transcription.** Speech recognition works offline. Recordings never leave your Mac.
- **Three languages, detected automatically.** Vietnamese, English and Spanish, even when a meeting switches between them.
- **Searchable history.** Search every meeting, replay any line, correct the text, and export to Word or PDF.
- **Optional summaries and translation.** Summaries use your own Claude Code. Translation uses Claude or the translator built
  into macOS. Transcript text is sent to Anthropic only after you agree to use Claude.
- **Crash-safe recording.** An interrupted meeting is restored the next time the app opens.

## Requirements

A Mac with Apple silicon and macOS 15 or later. The download is about 113 MB.

## Installation

1. Download the DMG from the [latest release](https://github.com/koycatdang/meetingnote/releases/latest), drag MeetingNote to
   Applications and open it from there.
2. The app is signed but not notarized by Apple, so macOS blocks the first launch. Go to System Settings → Privacy & Security
   → Security and choose **Open Anyway**.

Do this only if the file's SHA-256 matches the `.sha256` file published beside it: `shasum -a 256 <file>.dmg`.
Macs managed by a company may not allow it.

## Known limitations

- MeetingNote is an early release. Transcripts can contain mistakes, so check anything important against the recording.
- Headphones give the best results. On loudspeakers, other people's words may appear as yours.
- A sentence that mixes languages is transcribed as a single language.

Always ask for consent before you record. Many places require it by law.

## Building from source

You need [Rust](https://rustup.rs) and the Xcode command line tools.

```bash
git clone https://github.com/koycatdang/meetingnote.git
cd meetingnote
./get-models.sh          # downloads the speech models, about 111 MB
SIGN_ID=- ./build.sh
open MeetingNote.app
```

### Publishing your own version

Change `BUNDLE_ID`, `REPO`, `UPDATE_KEY`, `SIGN_ID` and `FEED` in `release.conf`, and use your own name and icon. Otherwise your
copies will update themselves to the official version. Create an update key with `vendor/Sparkle/bin/generate_keys`.

## Contributing

Bug reports and pull requests are welcome. [Issues](https://github.com/koycatdang/meetingnote/issues) are public, so please never
include meeting content.

## Technical notes

- Notes and audio: `~/MeetingNotes/<date> <title>/`.
- While recording, audio is a bare `.aac`, readable after a crash or power cut; stopping turns it into `.m4a`. An interrupted
  meeting is restored when the app opens again (`Model.recover`). Log, without meeting content: `~/Library/Logs/MeetingNote/`.
- A finished meeting is kept in `.cuoc-hop.json` beside its note, which is written from it (`app/Library.swift`).
- Interface texts: Vietnamese in the code through `L()`, English in `app/en.lproj`; `tests/strings.py` checks them.
- To try the app without touching real meetings: `open -n MeetingNote.app --args -folder <path>`.
- Tests: `tests/run.sh <mic.wav> <system.wav>`, about a minute. Model files are not in git; `models.sha256` identifies them.
- From the command line: `MeetingNote.app/Contents/MacOS/MeetingNote --file talk.m4a --lang auto|vi|en|es --out folder [--glossary terms.txt]`

The microphone can be chosen in the window. What the speakers play is filtered out of it (`app/Echo.swift`), and a line
that still comes through twice is dropped; headphones remain better. **Check Sound** tests both sources first.

Summary and line-by-line translation are optional and use the Claude Code installed and signed in on the Mac
(`app/Claude.swift`). They send the title, notes and transcript text to Anthropic, never the audio, after the user agrees
once, and count toward that user's Claude plan. Settings → Translate with can switch translation to macOS
(`app/AppleTranslate.swift`), which works on the device and downloads its languages on first use. On the command line, use
`--translate vi|en|es` and `--summarize`; both use Claude.

"Auto" cuts each channel at pauses, asks tinylid which of Vietnamese, English and Spanish each utterance is in, and
recognizes it with that language's pack. Languages mixed inside one sentence are still recognized as one language.

`vendor/tinyasr` is upstream commit c2e03f2 plus additions marked "MeetingNote addition" in `src/ffi.rs` and `include/tinyasr.h`.

## Acknowledgements

Speech recognition by [tinyasr](https://github.com/dkaraush/tinyasr), voice detection by
[Silero VAD](https://github.com/snakers4/silero-vad), updates by [Sparkle](https://sparkle-project.org).
Full notices are in [assets/Licenses.txt](assets/Licenses.txt).

## License

[Apache License 2.0](LICENSE). The MeetingNote name and logo are not covered by it; see [NOTICE](NOTICE).
