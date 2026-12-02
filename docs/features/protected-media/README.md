# Protected media and codecs

Oa implementation notes. The [Chromium chapter](../../architecture/chromium/README.md)
describes the broader intended responsibilities.

Oa's engine is built with the codecs Chrome has and with Widevine, as Arc's
is, so pages that stream AAC or H.264, or that protect what they stream, play.
Before this the engine had Chromium's open set only: a page asking for AAC,
H.264 or Widevine was told no, which is what stopped Spotify's web player.

All of it is three lines in `chromium/args.gn`. Core subclasses Chrome's main
delegate and browser client, so Chrome's own registration of the codecs, the
Widevine component and its key system runs as it is; there is no Oa code.

## Codecs

`proprietary_codecs = true` and `ffmpeg_branding = "Chrome"` give the set
ArcCore has:

- AAC and H.264 in FFmpeg, with H.264 through VideoToolbox where the Mac can.
- HEVC through macOS only; there is no software decoder for it.
- HLS playlists.
- OpenH264 as the H.264 encoder for WebRTC.

AC-3 and E-AC-3 stay off, as in Chrome.

## Widevine

`enable_widevine = true` turns on the key system and its component. The
decryption module is not in the bundle or in this repository. Chromium's
component updater downloads it from Google, about a minute after the first
launch of a new data directory, into `Chromium/WidevineCdm` there, and keeps
it up to date. `chrome://components` lists it.

Until that first download ends a page asking for Widevine is told no. From
then on the module is there from the start of every launch.

Arc downloads the module the same way and asks nothing of the user. Oa does
the same.

## What Arc has and Oa does not

Arc's engine carries a signature of itself, `ArcCore.sig`, made with a
certificate Google's Widevine authority issued to The Browser Company. The
module reads it to tell a licence server that the browser around it is a
verified one. Chromium builds this, host verification, only for Google
Chrome, and the certificate comes with a Widevine agreement, so Oa has none.

A licence server may refuse a browser that is not verified. Which services do
is not something this page can list: a public Widevine test stream plays in
Oa, and Spotify's page is granted the key system it asks for, but playing a
Spotify track needs an account and has not been checked here.

Neither browser has Widevine's hardware level on macOS.

## Licensing

These flags are a choice for whoever distributes a build, not only a
technical one:

- H.264 and AAC are covered by patent pools Via LA runs
  ([AVC](https://www.via-la.com/licensing-programs/avc-h-264/),
  [AAC](https://www.via-la.com/licensing-programs/aac/)).
- The Widevine module's licence, downloaded beside it, says it may not be
  used or distributed without a separate agreement with Google. Oa does not
  distribute it; each copy downloads its own from Google.

## Checked on the live engine

On a renamed copy of the bundle with its own data directory:

- AAC, H.264 and HEVC answer yes to `MediaSource.isTypeSupported`,
  `canPlayType` and WebCodecs, and an AAC `.m4a` and an H.264 `.mp4` load.
  All answered no before.
- The Widevine component arrives about a minute after the first launch, and
  `requestMediaKeySystemAccess` for `com.widevine.alpha` then grants AAC,
  Opus, H.264 and VP9 and creates media keys. The hardware level is refused.
- Axinom's public Widevine test stream, H.264 with AAC, gets its licence and
  plays, also straight after a relaunch.
- Spotify's page, logged out, asks for Widevine with AAC and is granted it.
