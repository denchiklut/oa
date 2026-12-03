# Picture-in-picture

Ody implementation notes. The [Chromium chapter](../../architecture/chromium/README.md)
describes the broader intended responsibilities.

A video keeps playing in a small floating window when its tab stops being
shown, and goes back into the page when the tab is shown again, as in Arc.
Chromium does the playing: its picture-in-picture session, its media session
and its one-video-at-a-time manager are untouched. Core replaces only the
window Chrome would draw, a views widget with Chrome's own controls, through
a hook Chromium already has. ArcCore replaces the same window the same way.
Media that plays out of sight with no such window has a mini player in the
sidebar.

## When it opens and closes

The app decides, with Arc's rule in Arc's order, each time the page a window
shows changes: another tab is selected, a new tab opens over it, the Space is
switched. A page that moves between windows counts once the move has settled.

Ody's own, by the author's choice: a window that is minimized, or whose app is
hidden, shows nothing, so its playing page goes to picture-in-picture, and
comes back when the window is restored or Ody unhidden. The picture-in-picture
window stays up while Ody is hidden. Arc opens none in either case, and its
window hides with the app.

The app leaves a page's picture-in-picture alone when any of these holds:

1. the page's address is on the disallow list (Slack, Google Meet and
   Microsoft Teams, as Arc bundles it);
2. automatic picture-in-picture is switched off (`autoPipGloballyDisabled`,
   Arc's key, the switch in Settings ▸ Advanced);
3. the site's Automatic Picture-in-Picture setting is Block.

Otherwise the video should be in picture-in-picture when all of these hold:

1. the page's media session is active, which is what playing means here;
2. the media has sound and picture;
3. no window shows the page;
4. the tab is not muted;
5. the page is audible, or its site is one that may start silent (YouTube).

A page that records, which is one that captures the camera and the microphone
together, is asked for whenever no window shows it, as in Arc. When the answer differs from what the page has, the app
asks the engine to enter or to leave. The window is up within a tenth of a
second of leaving the tab and gone as fast on return.

The engine can still refuse, and nothing shows then. It refuses a page with no
media session, and a video that carries `disablepictureinpicture`: Ody
overrides no restriction a page sets. So a clip that has ended, a paused
video, a muted one and one that opts out all stay in their tabs.

A page's own request, as from a site's picture-in-picture button, lands in
the same window and follows the same rule afterwards. Chromium's automatic
picture-in-picture, which acts only for pages that register the media
session's enter action, is left as it is upstream.

## The window

One window for the app. It is Arc's as read from Arc 1.172.2 and 1.175.0:

- a non-activating panel with no title bar, floating above other windows, on
  every Space and beside full-screen windows, with a shadow and 6 pt corners;
- 320 pt wide at first, with the height from the video's own proportions,
  which resizing keeps; never smaller than 224×126;
- dragged by the video;
- at the frame it had when it last closed, saved as `LastPiPPosition` in the
  JSON Arc writes.

With nothing saved it opens at the main screen's top right, 10 pt in. Arc's
place for that case is unknown, so this one is Ody's own.

The controls show over a video dimmed by a third while the pointer is over
the window and has moved 3 pt or more in the last 3 s. Three sit in the
corners:

| Control | Place | What it does |
| --- | --- | --- |
| Back to Tab | top left | Selects the video's tab in its window, which comes to the front with Ody, restored if it was minimized; the video plays on there |
| Minimize | top right, first | Ends picture-in-picture and leaves the video playing in its tab, with a mini player in the sidebar. The window opens again only after the page was shown and left |
| Close | top right, last | Ends picture-in-picture and pauses the video; the selection stays |

They are 28 pt tall and 16 pt in from the corners, Minimize 8 pt from Close.
Back to Tab is an icon until the window is 400 pt wide and carries its label
from there. Minimize and Close lose their labels under 280 pt, where the
inset drops to 12 pt. These are Arc's measurements. The button under the
pointer brightens, and Back to Tab's arrow grows by two fifths toward the
corner it points at, as measured on a recording of Arc. Back to Tab and
Minimize have tooltips in Arc's neutral colours for this window, dark grey
on a dark appearance and white on a light one, not the Space's. A double click on the video is Back to Tab.

The playback controls are Arc 1.175.0's, read from its binary and measured
live:

| Control | Place | What it does |
| --- | --- | --- |
| Skip back, skip ahead | either side of the centre | Seeks 15 s from where the window's clock stands, kept inside the media. Not under 280 pt of width |
| Play or pause | centre | Resumes or suspends the page's media session. Its glyph follows the engine's playback state, never the press |
| Scrubber | along the bottom, 16 pt in (12 under 280 pt) | A press seeks to its point, and every step of a drag seeks again |

A drag on the scrubber slows down as the pointer rises above where it went
down: half the speed from 30 pt up, then a quarter, an eighth and a sixteenth,
60 pt apart. While it lasts the corner controls and the centre give way to a
label, "Drag upwards to seek precisely" and then "Seeking at 2× precision"
and so on, and the media plays on. Every seek goes to the engine in whole
seconds, as Arc's `seekTo:`: the page's own `seekto` handler takes it, or
every player of a page without one seeks.

The window keeps Arc's clock. It reads the media's position from the engine
when it opens and every half second while the media plays, so the scrubber's
fill moves in steps. Opening the window plays the media, so a paused video
that enters picture-in-picture starts. At its end the video goes back to its
start and waits.

The centre and the scrubber show only where Chromium would show its own play
button, which a stream and a live video without the page's play and pause
handlers don't get. Arc's site attributes take controls away for the window's
life: Twitch has no play button, skips or scrubber; Spotify and Netflix no
skips or scrubber; Google Meet no Close. Whether Arc hides Close or disables
it is unknown; Ody hides it.

Left out by the author's choice: the site's name Arc 1.175 draws at the top
of the controls, and the keys Arc's window takes (←, →, Space).

## The mini player

A card above the sidebar's dock for a page that plays out of sight, as Arc's.
The list is the app's: every window shows the same cards in every Space, an
incognito window those of incognito pages only. It holds five and drops the
oldest.

A page gets a card when a window stops showing it while its media session is
active, its media is audio or audio and video, and its tab is not muted. The
card stays through a pause, the media's end and a navigation. It goes when a
window shows the page, when the tab closes and with its ✕, which leaves the
media playing; the next time the playing page is left brings it back. Media
that starts in a tab already out of sight gets none. A page whose
picture-in-picture is open, or was closed with Close, shows no card; Minimize
brings it up.

A page that records gets a card of its own kind whenever a window stops
showing it, whatever it plays, and the card stays when the capture stops. It
holds the favicon, a microphone and a camera. Each button runs the page's own
handler (`togglemicrophone`, `togglecamera`) and leaves the device alone, and
it shows what the page declares through its media session: struck through
once the page says the device is off, dimmed and inert where the page handles
no toggle. A page that captures only one of the two gets no such card, as in
Arc. Arc switches this card with a remote flag, on at the time of writing; Ody
reads the user default `mediaTrayForRecordingTabsEnabled`, on unless set.

At rest the newest card shows one 33 pt row with the others' edges behind it,
7 pt apart and 10 pt narrower each. Under the pointer every card opens to
66 pt, the oldest on top, 5 pt apart:

| Control | What it does |
| --- | --- |
| Title | The tab's title; it, the favicon and the card itself go back to the tab |
| Open Picture in Picture | For media with a picture, on sites picture-in-picture allows: opens the window again |
| Close Mini Player | Takes the card away and leaves the media playing |
| Previous, Next | The page's own track handlers; dimmed where it has none |
| Play, Pause | Resumes or suspends the page's media session |
| Volume | Opens a slider under the controls that sets the media's own volume in tenths, as the page's script would; on a muted tab it unmutes the tab |

The measurements, the colours (the Space's `backgroundExtra` under Arc's
glyph ink) and the spring are Arc's. A card comes and goes with no animation,
as Arc's.

While a music site plays, notes rise from behind its favicon on the card at
rest and fade above the card's edge, as Arc's: Bandcamp, Apple Music, YouTube
Music, NTS, Pandora, SoundCloud, Spotify, Tidal and their subdomains. They
stop under the pointer, on a pause and with Reduce Motion. The emitter's
values are Arc's; the two note drawings are Ody's own.

A title too long for its card can scroll: still for 3 s after the card opens,
then leftward without a stop, round again after a 32 pt gap, 20 s a round,
its ends faded. Arc keeps this behind a remote flag that was off at the time
of writing, so it was read from Arc's binary and not seen in Arc. Ody reads
the user default `miniPlayerMarqueeTitleEnabled`, off unless set; the title
is cut short with an ellipsis otherwise. Starting the 3 s again at each
opening is Ody's reading of Arc's code.

## Layers

| Layer | Holds |
| --- | --- |
| UI | The rule, the session states (Arc's names), the floating panel, its controls and their clock (Arc's `ObservablePlayer`); the mini players' list, their rule and their cards |
| DevKit | `MediaSession` on the page: its observable state (status, kind, track actions, the page's own mute and volume), request and exit with or without a pause, play, pause, the track calls, the volume, the seek and the position, what a call's page declares of its microphone and camera and their toggles; the page's `isAudible` and `isRecording`, and its picture-in-picture events with the engine's video view, playback state and play button |
| Core | The `VideoOverlayWindow` Chromium is given for a page's video: a view that draws the video's surface through a compositor of its own, and show, hide, close and resolution as page events; request and exit through the page's media session and Chrome's picture-in-picture manager. The session's state, with every change reported, and its controls: resume and suspend, the track actions, the volume, the seek, the toggles. The position Chromium last reported, carried on to the moment it is read. Chromium's playback state and play button calls on the window, as page events |
| Chromium | The window needs nothing: `ContentBrowserClient::CreateWindowForVideoPictureInPicture` is overridden in the client Core returns. One patch for the volume, which upstream has no call for: `MediaSession::SetVolume` asks every player of the page to set its element's volume, and `WebContentsObserver::MediaVolumeChanged` reports a player's volume, beside upstream's calls for mute. ArcCore adds the same pair |

The view gives its compositor its size in points as the size in pixels, as
ArcCore's does.

The stub engine's pages have a "Play a video" link; a playing page's
picture-in-picture shows a placeholder view over a one-minute clock that
loops. A stub page that captures the camera and microphone declares both and
handles their toggles.

Not done yet: the per-site snooze, a refreshed site configuration, throwing
the window to a corner and keeping it inside the screen, pinch and two-finger
gestures, the window's keys, Document Picture-in-Picture and Google Meet with
its meeting controls. Of the mini player: the notes on a Favorite's tile.
