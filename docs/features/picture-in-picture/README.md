# Picture-in-picture

Oa implementation notes. The [Chromium chapter](../../architecture/chromium/README.md)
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

Oa's own, by the author's choice: a window that is minimized, or whose app is
hidden, shows nothing, so its playing page goes to picture-in-picture, and
comes back when the window is restored or Oa unhidden. The picture-in-picture
window stays up while Oa is hidden. Arc opens none in either case, and its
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

A page that captures the camera or microphone is asked for whenever no window
shows it, as in Arc. When the answer differs from what the page has, the app
asks the engine to enter or to leave. The window is up within a tenth of a
second of leaving the tab and gone as fast on return.

The engine can still refuse, and nothing shows then. It refuses a page with no
media session, and a video that carries `disablepictureinpicture`: Oa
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
place for that case is unknown, so this one is Oa's own.

Three controls show over a dimmed video when the pointer moves 3 pt or more
over the window, and fade 3 s after its last move:

| Control | Place | What it does |
| --- | --- | --- |
| Back to Tab | top left | Selects the video's tab in its window, which comes to the front with Oa, restored if it was minimized; the video plays on there |
| Minimize | top right, first | Ends picture-in-picture and leaves the video playing in its tab, with a mini player in the sidebar. The window opens again only after the page was shown and left |
| Close | top right, last | Ends picture-in-picture and pauses the video; the selection stays |

They are 28 pt tall and 16 pt in from the corners, Minimize 8 pt from Close.
Back to Tab is an icon until the window is 400 pt wide and carries its label
from there. Minimize and Close lose their labels under 280 pt, where the
inset drops to 12 pt. These are Arc's measurements. How much Arc dims the
video is read off its captures. By the author's choice the site's name, which
Arc 1.175 draws over Minimize, is left out.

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

## Layers

| Layer | Holds |
| --- | --- |
| UI | The rule, the session states (Arc's names), the floating panel and its controls; the mini players' list, their rule and their cards |
| DevKit | `MediaSession` on the page: its observable state (status, kind, track actions, the page's own mute and volume), request and exit with or without a pause, play, pause, the track calls and the volume; the page's `isAudible` and its picture-in-picture events with the engine's video view |
| Core | The `VideoOverlayWindow` Chromium is given for a page's video: a view that draws the video's surface through a compositor of its own, and show, hide, close and resolution as page events; request and exit through the page's media session and Chrome's picture-in-picture manager. The session's state, with every change reported, and its controls: resume and suspend, the track actions, the volume |
| Chromium | The window needs nothing: `ContentBrowserClient::CreateWindowForVideoPictureInPicture` is overridden in the client Core returns. One patch for the volume, which upstream has no call for: `MediaSession::SetVolume` asks every player of the page to set its element's volume, and `WebContentsObserver::MediaVolumeChanged` reports a player's volume, beside upstream's calls for mute. ArcCore adds the same pair |

The view gives its compositor its size in points as the size in pixels, as
ArcCore's does.

The stub engine's pages have a "Play a video" link; a playing page's
picture-in-picture shows a placeholder view.

Not done yet: the window's playback controls and scrubber, the per-site
snooze, the site attributes that hide controls, a refreshed site
configuration, throwing the window to a corner and keeping it inside the
screen, pinch and two-finger gestures, Document Picture-in-Picture and Google
Meet. Of the mini player: the camera and microphone card of a recording tab,
the animated icon of music sites and the scrolling title.
