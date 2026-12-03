# Downloads

Ody implementation notes. The [UI architecture](../../architecture/ui/README.md)
describes the broader intended responsibilities.

Chromium downloads the files, as it does in Arc: its own delegate picks the
name and folder, writes the `.crdownload` file and renames it, quarantines the
result, keeps the history per profile, asks before a site downloads several
files at once through the permission prompt, and badges the Dock icon. Ody adds
nothing to that path and replaces none of it. What it adds is the list.

Core has one downloads object per profile, as ArcCore has per browser context:
an observer of every item of the profile's download manager, which reports the
downloads Chromium's history brought back, then each one created, updated and
removed, each as a snapshot of what ArcCore's download item reads: the item's
GUID, state, bytes received and expected, speed, seconds left (−1 while there is
no estimate), target path, source URL and its registrable domain, start time,
whether it is paused, done or resumable, and the page that started it. The
source URL is ArcCore's: the address that page shows while it is open, else
the file's own. It pauses, resumes, cancels and
removes by GUID. Every event is posted, as ArcCore posts its delegate's. This
Chromium loads the history only when a download UI asks for it, so the object
asks when it starts, as Chrome's bubble and downloads page do. ArcCore's hook
for the file name is left out: Arc's app answers it at once with the default.

DevKit carries that on the profile's `BrowserContext` as `downloads`, an
observable list of `Download` values kept current by those events, never
polled, with Arc's statuses: not started until Chromium has chosen the file,
in progress, paused, finished, failed for an interrupted download, cancelled.
Beside the list it has `events`, a stream per caller shaped as ADK's download
manager sends them: `initialized`, `create`, `update`, `failed`, `cancel` and
`paused`. A Little window's tray is built from it.
Opening, revealing, copying and trashing a file stay in the app, as in Arc. The
stub engine's pages have "Download a file" and "Download a file that fails",
which run for fifteen seconds and leave a small text file in a temporary folder.

## The Library

The sidebar's bottom row starts with the Library button, left of the Spaces.
While downloads run it carries a white disc with a blue arrow and one ring for
all of them, as Arc's does; its symbol is Ody's own. Hovering it shows Arc's
flyout with the four most recent items from the enabled sources. The newest is
at the bottom. Finished downloads show a Quick Look thumbnail or file icon,
name and age. A running download shows its own progress ring, "32.6/94.4 MB ·
1m 1s" and an ✕ that cancels it. Cancelled and failed downloads show
"Cancelled · from ‹site›" or "Failed to Download" without an icon. A finished one whose file is gone is left out, as in Arc. A
finished row drags out as a file.

Right-click or Control-click the Library button to choose which sources appear in
the flyout. Ody only includes captures saved to its Library and downloads started
in Ody, wherever the download is saved. Both sources start enabled. The selection
applies across windows and persists across launches.
Right-click a saved capture to copy the image, send it via iMessage or AirDrop,
or delete it. Captures saved with a full source URL also offer Open Source URL
and Copy Source URL.

A click on the button, or Window ▸ View Downloads…, opens the Library over the
sidebar with the page still showing beside it; the menu item then reads Hide
Downloads. Its Downloads section is 417 pt wide, as Arc's. How the Library
comes in, and its Spaces section, are in
[Sidebar motion](../sidebar-motion/README.md).
The list merges every profile's downloads, newest first, under Today,
Yesterday, N days ago, 1 week ago and N weeks ago. A row has the thumbnail or
icon, the name and Arc's line under it: "‹Kind› from ‹site›" with Arc's type
words (Image, Disk Image, PDF, Video, Movie, Audio, Zip Archive, Archive) and
"Download" for the rest, "50.8/94.4 MB · 45s" with the ring while it runs,
"Opening… (24%)" once it is set to open, "Paused · from ‹site›", "Failed to
Download" and "Cancelled" greyed; nothing while the size is unknown. The site
is the registrable domain of the source URL: the site of the page the
download was started from while that page is open, so a file a page on
example.com links to on a CDN reads "from example.com", and the file's own
site once the page has gone or after a relaunch. A source that is a bare
address, such as 127.0.0.1, isn't named, as in Arc. What was cancelled, failed or lost its file before the
Library opened isn't listed; one that ends so while it shows stays until the
next time, as in Arc. "Search Downloads…" narrows the list by name, and Filter
opens "Filter Downloads…" with a chip per profile. An empty list reads
"Nothing here yet!".

A click on a finished row previews the file over the window, behind Arc's
black scrim at 70%: a panel 0.8 of the window less 50 pt each way, with 16 pt
continuous corners. An image shows as itself and anything else in Quick Look's
compact view, 16 pt in, over Arc's body: the file at a fifth of the panel,
blurred and scaled up seven times over black, so it takes the file's colours
in light and dark alike. Its 46 pt strip has close, previous and next, the name
and age, a menu with Send via iMessage, AirDrop and Show in Finder, and
"Open in ‹App›", on a system material, Ody's own: Arc's is unknown. A click on a running row makes
it open in its app when it finishes, as in Arc. A row's "…" button and its
context menu have Arc's items: Open ‹Kind›, Copy ‹Kind›, Show in Finder, Cancel
Download while it runs, Hide from Ody, and Move to Trash once it is finished;
‹Kind› falls back to the file's extension. A cancelled or failed row keeps the
first three disabled. Hide removes the row and Chromium's record and leaves the
file; Move to Trash removes all three. Copy puts the file on the pasteboard as
Finder does; what else Arc puts there is unknown. The flyout's rows have Arc's
shorter menus: Cancel Download for a running one; Copy, Send via iMessage,
AirDrop, Open in ‹App›, Show in Finder, Hide from Ody and Move to Trash for a
finished one; none for a cancelled or failed one. No pause, resume or retry
anywhere, as in Arc, though the engine can.

## Quitting

Quitting with downloads running asks first, with Arc's words: "Downloads in
progress", "There are downloads in progress. Closing the application will
cancel them.", Close Ody on Return and Keep browsing on Esc. It comes after the
"Quit Ody?" warning when that is on and alone when it is off, and before any
page's "Leave site?". Arc draws its own panel over the key window; Ody's is a
sheet there. Closing a window never asks, and its downloads keep running. On
Close Ody, Chromium cancels the downloads and deletes their partial files, Ody's
own: Arc leaves the `.crdownload` file behind.

## Where files go

Settings ▸ Profiles has Arc's "Download location" for each profile: the folder,
Other… to choose one, and Ask every time. They are Chromium's
`download.default_directory`, `savefile.default_directory` and
`download.prompt_for_download` for the profile, read and set through Core and
DevKit as ArcCore's preferences are. With Ask every time, Chromium shows its
Save panel as a sheet on the page's window; cancelling it leaves no row and no
file.

## Not there yet

The download's flight into the Library button, the Library's other sections,
Arc's renaming of finished files, the shortcuts (⇧⌘J, ⇧⌘L) and anything for a
download Chromium holds as dangerous or insecure: as in Arc, such a download
stays in progress and only `chrome://downloads` can keep or discard it.
