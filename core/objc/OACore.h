#ifndef OA_OBJC_OACORE_H_
#define OA_OBJC_OACORE_H_

// OaCore's Objective-C API: the only symbols the app uses. Every call happens
// on the main thread, which is Chromium's UI thread.

#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

@class OAPage;

typedef NS_ENUM(NSInteger, OAPageOpenDisposition) {
  OAPageOpenDispositionForegroundTab,
  OAPageOpenDispositionBackgroundTab,
  OAPageOpenDispositionNewWindow,
  OAPageOpenDispositionPopup,
  OAPageOpenDispositionSplitView,
};

typedef NS_ENUM(NSInteger, OAPageSecurityLevel) {
  OAPageSecurityLevelNeutral,
  OAPageSecurityLevelSecure,
  OAPageSecurityLevelWarning,
  OAPageSecurityLevelDangerous,
};

typedef NS_ENUM(NSInteger, OAPageNavigationResult) {
  OAPageNavigationResultNone,
  OAPageNavigationResultLoaded,
  OAPageNavigationResultFailed,
};

typedef NS_ENUM(NSInteger, OAPageRendererExit) {
  OAPageRendererExitNormal,
  OAPageRendererExitAbnormal,
  OAPageRendererExitKilled,
  OAPageRendererExitCrashed,
  OAPageRendererExitStillRunning,
  OAPageRendererExitLaunchFailed,
  OAPageRendererExitOutOfMemory,
  OAPageRendererExitEvictedForMemory,
};

typedef NS_ENUM(NSInteger, OAPageMediaSessionStatus) {
  OAPageMediaSessionStatusNone,
  OAPageMediaSessionStatusActive,
  OAPageMediaSessionStatusDucking,
  OAPageMediaSessionStatusSuspended,
  OAPageMediaSessionStatusInactive,
};

typedef NS_ENUM(NSInteger, OAPageMediaContentType) {
  OAPageMediaContentTypeUnknown,
  OAPageMediaContentTypeAudioOnly,
  OAPageMediaContentTypeVideoOnly,
  OAPageMediaContentTypeAudioVideo,
};

typedef NS_ENUM(NSInteger, OAPagePictureInPictureEvent) {
  OAPagePictureInPictureEventCreated,
  OAPagePictureInPictureEventShow,
  OAPagePictureInPictureEventHide,
  OAPagePictureInPictureEventClose,
  OAPagePictureInPictureEventResolutionChanged,
  OAPagePictureInPictureEventDestroyed,
  OAPagePictureInPictureEventPlaybackStateChanged,
  OAPagePictureInPictureEventPlayPauseVisibilityChanged,
};

typedef NS_ENUM(NSInteger, OAPageDialogKind) {
  OAPageDialogKindAlert,
  OAPageDialogKindConfirm,
  OAPageDialogKindPrompt,
  OAPageDialogKindBeforeUnload,
};

@interface OAPageDialog : NSObject
@property(nonatomic, readonly) OAPageDialogKind kind;
@property(nonatomic, readonly) NSString* title;
@property(nonatomic, readonly) NSString* message;
@property(nonatomic, readonly) NSString* defaultText;
@property(nonatomic, readonly, getter=isReload) BOOL reload;
@property(nonatomic, readonly) BOOL offersSuppression;
- (instancetype)init NS_UNAVAILABLE;
- (void)acceptWithText:(nullable NSString*)text suppress:(BOOL)suppress;
- (void)cancelWithSuppress:(BOOL)suppress;
@end

typedef NS_ENUM(NSInteger, OAPagePermissionResponse) {
  OAPagePermissionResponseAllow,
  OAPagePermissionResponseAllowThisTime,
  OAPagePermissionResponseDeny,
  OAPagePermissionResponseDismiss,
};

@interface OAPagePermissionRequest : NSObject
@property(nonatomic, readonly) NSString* nameOrOrigin;
@property(nonatomic, readonly) BOOL nameIsOrigin;
// `oa::PermissionKind` values, in Chromium's order for the merged request.
@property(nonatomic, readonly) NSArray<NSNumber*>* kinds;
- (instancetype)init NS_UNAVAILABLE;
- (void)respond:(OAPagePermissionResponse)response;
@end

typedef NS_ENUM(NSInteger, OAPageExtensionRequestKind) {
  OAPageExtensionRequestKindInstall,
  OAPageExtensionRequestKindUninstall,
};

// Chrome asking before it installs or removes an extension, as ArcCore's two
// consent calls on the page.
@interface OAPageExtensionRequest : NSObject
@property(nonatomic, readonly) OAPageExtensionRequestKind kind;
@property(nonatomic, readonly) NSString* extensionIdentifier;
@property(nonatomic, readonly) NSString* name;
// Nil for an uninstall.
@property(nonatomic, readonly, nullable) NSImage* icon;
// Chrome's permission warnings, one line each.
@property(nonatomic, readonly) NSArray<NSString*>* permissions;
- (instancetype)init NS_UNAVAILABLE;
// Once; a request released unanswered is declined.
- (void)respond:(BOOL)accepted;
@end

// A WebUI dialog Chrome shows over the page, such as print preview, as
// ArcCore's ArcWebDialog. `view` is the engine's until the dialog closes.
// As ArcCore's ArcMediaPosition, in seconds, read when it was asked for.
@interface OAPageMediaPosition : NSObject
@property(nonatomic, readonly) double currentTime;
// Infinite for a live stream.
@property(nonatomic, readonly) double duration;
@property(nonatomic, readonly) double playbackRate;
@property(nonatomic, readonly) BOOL endOfMedia;
- (instancetype)init NS_UNAVAILABLE;
@end

@interface OAPageWebDialog : NSObject
@property(nonatomic, readonly) NSString* title;
@property(nonatomic, readonly) NSString* accessibleTitle;
@property(nonatomic, readonly) NSSize preferredSize;
@property(nonatomic, readonly) NSSize minimumSize;
@property(nonatomic, readonly) NSView* view;
- (instancetype)init NS_UNAVAILABLE;
@end

typedef NS_ENUM(NSInteger, OAPageDevToolsDisplay) {
  OAPageDevToolsDisplayUndocked,
  OAPageDevToolsDisplayLeft,
  OAPageDevToolsDisplayRight,
  OAPageDevToolsDisplayBottom,
};

@class OAPageDevTools;

@protocol OAPageDevToolsDelegate <NSObject>
// As ArcCore's webContentsDevTools:displayAs:, as the frontend opens and
// whenever its dock side changes.
- (void)devTools:(OAPageDevTools*)devTools
       displayAs:(OAPageDevToolsDisplay)display;
- (void)devToolsDidClose:(OAPageDevTools*)devTools;
// As ArcCore's webContentsDevToolsNeedsFocus:.
- (void)devToolsNeedsFocus:(OAPageDevTools*)devTools;
@end

// A page's DevTools, as ArcCore's ArcWebContentsDevTools.
@interface OAPageDevTools : NSObject
@property(nonatomic, weak, nullable) id<OAPageDevToolsDelegate> delegate;
// The frontend's view, from the first display until closed.
@property(nonatomic, readonly, nullable) NSView* view;
- (instancetype)init NS_UNAVAILABLE;
- (void)open;
- (void)openInspectView;
- (void)openConsoleView;
- (void)openNetworkView;
- (void)close;
// Once its view is in a window.
- (void)focus;
// Empty while closed.
- (void)currentPanelWithCompletion:(void (^)(NSString* panel))completion;
@end

@protocol OAPageDelegate <NSObject>
- (void)pageDidChangeState:(OAPage*)page;
- (void)page:(OAPage*)page didChangeStatusText:(NSString*)text;
// `openedPage` has no delegate yet; releasing it drops the page.
- (void)page:(OAPage*)page
    didOpenPage:(OAPage*)openedPage
      targetURL:(nullable NSURL*)targetURL
    disposition:(OAPageOpenDisposition)disposition
         byPage:(BOOL)byPage;
- (void)pageWantsActivation:(OAPage*)page;
// The page menu's Open Link in Incognito Window, as ArcCore's.
- (void)page:(OAPage*)page openLinkInIncognitoWindow:(NSURL*)url;
// The page menu's Open Link in Little Oa, as ArcCore's.
- (void)page:(OAPage*)page openLinkInLittleWindow:(NSURL*)url;
- (void)page:(OAPage*)page rendererGone:(OAPageRendererExit)exit;
- (void)pageRendererReady:(OAPage*)page;
- (void)page:(OAPage*)page didRequestDialog:(OAPageDialog*)dialog;
- (void)page:(OAPage*)page didDismissDialog:(OAPageDialog*)dialog;
- (void)page:(OAPage*)page
    didRequestPermission:(OAPagePermissionRequest*)request;
- (void)page:(OAPage*)page
    didClosePermissionRequest:(OAPagePermissionRequest*)request;
- (void)page:(OAPage*)page didRequestExtension:(OAPageExtensionRequest*)request;
- (void)page:(OAPage*)page
    didCloseExtensionRequest:(OAPageExtensionRequest*)request;
// `view` comes with Created and draws the page's picture-in-picture video,
// the engine's until Destroyed. `rect` is the video element's bounds in the
// page for Created and holds the video's natural size for ResolutionChanged.
// `value` is 0 playing, 1 paused, 2 end of video for PlaybackStateChanged, and
// 1 when Chromium would show its play button for PlayPauseVisibilityChanged.
- (void)page:(OAPage*)page
    pictureInPicture:(OAPagePictureInPictureEvent)event
                view:(nullable NSView*)view
                rect:(NSRect)rect
               value:(NSInteger)value;
// As ArcCore's webContents:showWebUIDialog: and
// webContents:didCloseWebUIDialog:.
- (void)page:(OAPage*)page didShowWebDialog:(OAPageWebDialog*)dialog;
- (void)page:(OAPage*)page didCloseWebDialog:(OAPageWebDialog*)dialog;
// Every thumbnail Chrome makes of the page, as ArcCore's
// webContents:thumbnailReady:, at one pixel a point.
- (void)page:(OAPage*)page thumbnailReady:(NSImage*)thumbnail;
// A raw key down the page consumed, as ArcCore's
// webContents:didConsumeKey:withModifierFlags:underlyingEventType:.
- (void)page:(OAPage*)page
        didConsumeKey:(unsigned short)keyCode
    withModifierFlags:(NSEventModifierFlags)modifierFlags;
// Each result of the page's find, as ArcCore's ArcFindResult: -1 for what
// Chrome doesn't know yet.
- (void)page:(OAPage*)page
        didFindMatches:(int)numberOfMatches
    activeMatchOrdinal:(int)activeMatchOrdinal;
- (void)pageDidCancelClose:(OAPage*)page;
// `sessionID` is -1 when Chrome kept no record of the tab.
- (void)page:(OAPage*)page didCloseWithSessionID:(int32_t)sessionID;
@end

typedef NS_ENUM(NSInteger, OAStyleSheetResult) {
  OAStyleSheetResultInserted,
  OAStyleSheetResultFrameGone,
  OAStyleSheetResultRendererCrashed,
  OAStyleSheetResultDisconnected,
  OAStyleSheetResultTimedOut,
};

@interface OAPage : NSObject
@property(nonatomic, weak, nullable) id<OAPageDelegate> delegate;
// Nil once the page is closed or dropped.
@property(nonatomic, readonly, nullable) NSView* view;
@property(nonatomic, readonly, nullable) NSURL* url;
@property(nonatomic, readonly) NSString* title;
@property(nonatomic, readonly, getter=isLoading) BOOL loading;
@property(nonatomic, readonly) double loadProgress;
// Chrome's session ID of the page's tab, kept while the page lives.
@property(nonatomic, readonly) int32_t tabSessionID;
// The app profile whose context the page was made in.
@property(nonatomic, readonly) NSString* profileID;
@property(nonatomic, readonly) BOOL canGoBack;
@property(nonatomic, readonly) BOOL canGoForward;
// Nil until Chromium's favicon driver has an icon for the page.
@property(nonatomic, readonly, nullable) NSImage* favicon;
@property(nonatomic, readonly) OAPageSecurityLevel securityLevel;
@property(nonatomic, readonly, nullable) NSString* fullscreenOrigin;
- (void)exitFullscreen;
// In sRGB; nil until the page's first frame.
@property(nonatomic, readonly, nullable) NSColor* rootBackgroundColor;
@property(nonatomic, readonly, getter=isReadyToDisplay) BOOL readyToDisplay;
@property(nonatomic, readonly) OAPageNavigationResult navigationResult;
@property(nonatomic, readonly, getter=isCameraOn) BOOL cameraOn;
@property(nonatomic, readonly, getter=isMicrophoneOn) BOOL microphoneOn;
// The page captures the camera and the microphone, as Chrome's media recording
// alert.
@property(nonatomic, readonly, getter=isRecording) BOOL recording;
@property(nonatomic, readonly, getter=isAudible) BOOL audible;
// Kept until the page is set, as ADK's initiallyMuted.
@property(nonatomic, getter=isMuted) BOOL muted;
@property(nonatomic, readonly) BOOL hasFocus;
// As ArcCore's cached selectedText; empty when the user selected nothing.
@property(nonatomic, readonly) NSString* selectedText;
// As ADK's zoomLevel, a factor; kept for the page's host in its profile.
@property(nonatomic) float zoomFactor;
@property(nonatomic, readonly, getter=isPageScaled) BOOL pageScaled;
// None while the page has no media session.
@property(nonatomic, readonly) OAPageMediaSessionStatus mediaSessionStatus;
@property(nonatomic, readonly) OAPageMediaContentType mediaContentType;
@property(nonatomic, readonly) BOOL mediaSessionHasNextTrack;
@property(nonatomic, readonly) BOOL mediaSessionHasPreviousTrack;
// The page muted its player.
@property(nonatomic, readonly, getter=isMediaSessionMuted)
    BOOL mediaSessionMuted;
// The page's players' own volume, in [0, 1]; setting it changes it as the
// page's script would.
@property(nonatomic) double mediaSessionVolume;
// What the page declares through its session: it handles the toggle, and it
// reports the device active.
@property(nonatomic, readonly) BOOL mediaSessionCanToggleMicrophone;
@property(nonatomic, readonly) BOOL mediaSessionCanToggleCamera;
@property(nonatomic, readonly, getter=isMediaSessionMicrophoneOn)
    BOOL mediaSessionMicrophoneOn;
@property(nonatomic, readonly, getter=isMediaSessionCameraOn)
    BOOL mediaSessionCameraOn;
// Nil while the session's media has reported no position.
@property(nonatomic, readonly, nullable)
    OAPageMediaPosition* mediaSessionPosition;
// Links to another host open a new page instead of navigating this one.
@property(nonatomic) BOOL keepsAddress;
@property(nonatomic, readonly) OAPageDevTools* devTools;
- (instancetype)init NS_UNAVAILABLE;
- (void)loadURL:(NSURL*)url;
- (void)goBack;
- (void)goForward;
- (void)reload;
- (void)reloadBypassingCache;
- (void)resetZoomAndScaleFactors;
- (void)savePage;
- (void)print;
- (void)stopLoading;
- (void)activate;
// As ArcCore's find:forward:matchCase:findMatch:, never case-sensitive.
- (void)findText:(NSString*)text
         forward:(BOOL)forward
       findMatch:(BOOL)findMatch;
- (void)stopFinding;
- (void)moveToWindowWithIdentifier:(NSString*)identifier;
- (nullable OAPage*)clonePage;
@property(nonatomic, readonly) NSArray<NSString*>* frameIDs;
- (void)insertStyleSheet:(NSString*)css
                 inFrame:(NSString*)frameID
              completion:(void (^)(OAStyleSheetResult result))completion;
// Nil while the page has nothing drawn, for example when no window shows it.
- (void)snapshotWithCompletion:(void (^)(NSImage* _Nullable image))completion;
// As adding and removing an observer of ArcCore's thumbnails generator: while
// observed, the delegate gets every thumbnail Chrome makes of the page.
- (void)startObservingThumbnails;
- (void)stopObservingThumbnails;
// As ArcCore's requestThumbnail:, which does nothing unobserved.
- (void)requestThumbnail;
// NO when the engine refuses: the page has a picture-in-picture video already,
// or no media session that can enter picture-in-picture.
- (BOOL)requestPictureInPicture;
// NO when the page has no picture-in-picture video.
- (BOOL)exitPictureInPictureAndPause:(BOOL)pause;
// The page's media session, as ADK's calls of these names.
- (void)playMediaSession;
- (void)pauseMediaSession;
- (void)playNextMediaSessionTrack;
- (void)playPreviousMediaSessionTrack;
// As ArcCore's seekTo:.
- (void)seekMediaSessionToSeconds:(int64_t)seconds;
// The page's own handlers run, as ADK's toggleMicrophone and toggleCamera.
- (void)toggleMediaSessionMicrophone;
- (void)toggleMediaSessionCamera;
- (void)close;
- (void)drop;
@end

typedef NS_ENUM(NSInteger, OADownloadState) {
  OADownloadStateInProgress,
  OADownloadStateComplete,
  OADownloadStateCancelled,
  OADownloadStateInterrupted,
};

// A download at the time of an event, as ArcCore's ArcDownloadItem reads it.
@interface OADownload : NSObject
@property(nonatomic, readonly) NSString* identifier;
@property(nonatomic, readonly) OADownloadState state;
@property(nonatomic, readonly) int64_t receivedBytes;
// 0 while the size is unknown.
@property(nonatomic, readonly) int64_t totalBytes;
@property(nonatomic, readonly) int64_t bytesPerSecond;
// -1 while Chromium has no estimate.
@property(nonatomic, readonly) int64_t remainingSeconds;
// Nil until Chromium has chosen where the file goes.
@property(nonatomic, readonly, nullable) NSURL* targetFileURL;
// The address the page that started it shows, while that page is open, else
// the file's.
@property(nonatomic, readonly, nullable) NSURL* sourceURL;
// The registrable domain of `sourceURL`; nil for an address without one, as an
// IP.
@property(nonatomic, readonly, nullable) NSString* sourceDomain;
@property(nonatomic, readonly) NSDate* startTime;
@property(nonatomic, readonly, getter=isPaused) BOOL paused;
@property(nonatomic, readonly, getter=isDone) BOOL done;
@property(nonatomic, readonly) BOOL canResume;
// The page that started it, while that page is open.
@property(nonatomic, readonly, weak, nullable) OAPage* page;
- (instancetype)init NS_UNAVAILABLE;
@end

@protocol OADownloadsDelegate <NSObject>
// With the downloads Chromium's history brought back; for an incognito
// context, each time Chromium makes it, with none.
- (void)downloadsDidInitialize:(NSArray<OADownload*>*)downloads;
- (void)downloadWasCreated:(OADownload*)download;
- (void)downloadWasUpdated:(OADownload*)download;
- (void)downloadWasRemovedWithIdentifier:(NSString*)identifier;
@end

// A browser context's downloads, as ArcCore's ArcBrowserContextDownloads.
@interface OADownloads : NSObject
// Setting it the first time loads the profile and starts the events.
@property(nonatomic, weak, nullable) id<OADownloadsDelegate> delegate;
- (instancetype)init NS_UNAVAILABLE;
- (void)pauseDownloadWithIdentifier:(NSString*)identifier;
- (void)resumeDownloadWithIdentifier:(NSString*)identifier;
// Deletes the partial file.
- (void)cancelDownloadWithIdentifier:(NSString*)identifier;
// From Chromium's history too, cancelling it first if it runs; a finished
// file stays.
- (void)removeDownloadWithIdentifier:(NSString*)identifier;
@end

// `type` is an `oa::SiteSettingType`, `value` an `oa::SiteSettingValue`.
@interface OASiteSetting : NSObject
@property(nonatomic, readonly) NSInteger type;
@property(nonatomic, readonly) NSInteger value;
- (instancetype)init NS_UNAVAILABLE;
@end

@interface OAHistoryEntry : NSObject
@property(nonatomic, readonly) NSString* url;
@property(nonatomic, readonly) NSString* title;
@property(nonatomic, readonly) NSDate* visitTime;
- (instancetype)init NS_UNAVAILABLE;
@end

// One of Chromium's search engines, as ArcCore's ArcSearchEngine.
@interface OASearchEngine : NSObject
@property(nonatomic, readonly) NSString* name;
@property(nonatomic, readonly) NSString* keyword;
// Chromium's URL template, with {searchTerms}.
@property(nonatomic, readonly) NSString* url;
@property(nonatomic, readonly, nullable) NSURL* faviconURL;
@property(nonatomic, readonly, getter=isPrepopulated) BOOL prepopulated;
@property(nonatomic, readonly, getter=isActive) BOOL active;
- (instancetype)init NS_UNAVAILABLE;
@end

@class OAPreferences;

@protocol OAPreferencesDelegate <NSObject>
// Once the profile has loaded, then after each change from anywhere.
- (void)preferencesDidChange:(OAPreferences*)preferences;
@end

// A profile's preferences, as ArcCore's ArcBrowserContextPreferences.
@interface OAPreferences : NSObject
// Setting it the first time loads the profile and starts the events.
@property(nonatomic, weak, nullable) id<OAPreferencesDelegate> delegate;
// Where downloads go and a Save panel starts, read from the profile. Nil
// until it has loaded.
@property(nonatomic, copy, nullable) NSURL* downloadDirectory;
// Chromium asks where to save each download.
@property(nonatomic) BOOL asksWhereToSaveDownloads;
// Every engine but Chromium's starter packs, as ArcCore's getSearchEngines;
// nil until loaded.
@property(nonatomic, readonly, nullable)
    NSArray<OASearchEngine*>* searchEngines;
@property(nonatomic, readonly, nullable) OASearchEngine* defaultSearchEngine;
// Chrome's search.suggest_enabled.
@property(nonatomic) BOOL searchSuggestEnabled;
- (instancetype)init NS_UNAVAILABLE;
// As the user's choice, as Chrome's settings page sets it.
- (void)setDefaultSearchEngineWithKeyword:(NSString*)keyword;
// As ArcCore's addSearchEngine:, once the profile's engines have loaded; an
// engine with the same keyword stays as it is.
- (void)addSearchEngineWithName:(NSString*)name
                        keyword:(NSString*)keyword
                            url:(NSString*)url
                     faviconURL:(nullable NSURL*)faviconURL;
@end

// A Chromium omnibox match, as ArcCore's ArcAutocompleteMatch.
@interface OAAutocompleteMatch : NSObject
// Chromium's match type string, such as "history-url".
@property(nonatomic, readonly) NSString* type;
// Chromium's provider name, such as "HistoryURL".
@property(nonatomic, readonly) NSString* provider;
@property(nonatomic, readonly) NSString* contents;
@property(nonatomic, readonly) NSString* matchDescription;
@property(nonatomic, readonly, nullable) NSURL* destinationURL;
@property(nonatomic, readonly) NSString* fillIntoEdit;
@property(nonatomic, readonly) NSString* inlineAutocompletion;
@property(nonatomic, readonly) NSString* keyword;
@property(nonatomic, readonly) NSInteger relevance;
@property(nonatomic, readonly) BOOL allowedToBeDefault;
@property(nonatomic, readonly, getter=isDeletable) BOOL deletable;
@property(nonatomic, readonly) BOOL swapsContentsAndDescription;
@property(nonatomic, readonly, getter=isFromKeyword) BOOL fromKeyword;
@property(nonatomic, readonly, getter=isFromPrevious) BOOL fromPrevious;
// Chromium's additional info, such as "typed count" and "visit count".
@property(nonatomic, readonly)
    NSDictionary<NSString*, NSString*>* additionalInfo;
- (instancetype)init NS_UNAVAILABLE;
@end

// As ArcCore's ArcAutocompleteResult.
@interface OAAutocompleteResult : NSObject
// Chromium's combined result, in its order; it holds at most 8 matches.
@property(nonatomic, readonly) NSArray<OAAutocompleteMatch*>* combinedMatches;
// Every provider's own matches, provider by provider.
@property(nonatomic, readonly)
    NSArray<OAAutocompleteMatch*>* perProviderMatches;
- (instancetype)init NS_UNAVAILABLE;
@end

// Chromium's omnibox in one profile, as ArcCore's ArcBrowser runs it.
@interface OAAutocomplete : NSObject
- (instancetype)init NS_UNAVAILABLE;
// Replaces a running query; before the profile has loaded, the last start
// waits for it. `cursorPosition` is in UTF-16 code units. `completion` runs at
// least once and again as providers answer, until the next start.
- (void)startWithText:(NSString*)text
               cursorPosition:(NSUInteger)cursorPosition
    preventInlineAutocomplete:(BOOL)preventInlineAutocomplete
                   startFresh:(BOOL)startFresh
                      keyword:(nullable NSString*)keyword
                   currentURL:(nullable NSURL*)currentURL
                   completion:(void (^)(OAAutocompleteResult* result,
                                        BOOL done))completion;
- (void)stop;
- (void)deleteMatch:(OAAutocompleteMatch*)match;
@end

// An installed extension, as ArcCore's ArcExtensionInfo.
@interface OAExtension : NSObject
@property(nonatomic, readonly) NSString* identifier;
@property(nonatomic, readonly) NSString* name;
@property(nonatomic, readonly) NSString* extensionDescription;
@property(nonatomic, readonly) NSString* version;
@property(nonatomic, readonly, getter=isEnabled) BOOL enabled;
@property(nonatomic, readonly) BOOL hasAction;
@property(nonatomic, readonly, getter=isFromWebstore) BOOL fromWebstore;
- (instancetype)init NS_UNAVAILABLE;
@end

@protocol OAExtensionsDelegate <NSObject>
// Once, when the profile's extension system is ready.
- (void)extensionsDidInitialize:(NSArray<OAExtension*>*)extensions;
// Also for an update, which replaces the one with its identifier.
- (void)extensionWasInstalled:(OAExtension*)extension;
- (void)extensionWasUninstalledWithIdentifier:(NSString*)identifier;
- (void)extensionWasEnabled:(OAExtension*)extension;
- (void)extensionWasDisabled:(OAExtension*)extension;
@end

// A profile's extensions, as ArcCore's ArcBrowserContextExtensions.
@interface OAExtensions : NSObject
// Setting it the first time loads the profile and starts the events.
@property(nonatomic, weak, nullable) id<OAExtensionsDelegate> delegate;
- (instancetype)init NS_UNAVAILABLE;
- (void)installJSONFormatter;
- (void)setExtensionWithIdentifier:(NSString*)identifier enabled:(BOOL)enabled;
// Without asking; Chromium's own removal paths ask through the page.
- (void)uninstallExtensionWithIdentifier:(NSString*)identifier;
@end

// An extension's toolbar action for a window's active page, as ArcCore's
// ArcExtensionToolbarAction.
@interface OAExtensionToolbarAction : NSObject
@property(nonatomic, readonly) NSString* identifier;
@property(nonatomic, readonly) NSString* accessibleName;
@property(nonatomic, readonly) NSString* tooltip;
// With the badge drawn in.
@property(nonatomic, readonly, nullable) NSImage* icon;
@property(nonatomic, readonly, getter=isEnabled) BOOL enabled;
// Among Chrome's pinned extensions; -1 when it isn't pinned.
@property(nonatomic, readonly) NSInteger pinnedPosition;
- (instancetype)init NS_UNAVAILABLE;
@end

@class OABrowser;

@protocol OABrowserDelegate <NSObject>
// The whole list, after any of it changed and when the active page did.
- (void)browser:(OABrowser*)browser
    didUpdateExtensionToolbarActions:
        (NSArray<OAExtensionToolbarAction*>*)actions;
// An action's popup page has loaded. The engine keeps `view` until the popup
// closes; one popup shows at a time.
- (void)browser:(OABrowser*)browser
    didOpenExtensionPopup:(NSString*)extensionIdentifier
                     view:(NSView*)view
                     size:(NSSize)size;
- (void)browser:(OABrowser*)browser didResizeExtensionPopup:(NSSize)size;
- (void)browserDidCloseExtensionPopup:(OABrowser*)browser;
// Chromium put `page` in the window itself, as an extension's
// chrome.tabs.create does. It has no delegate yet; releasing it drops it.
- (void)browser:(OABrowser*)browser
    didOpenPage:(OAPage*)page
         active:(BOOL)active;
// As ADK's onReceivedRestoredWebContents: once the session restore the window
// waited for is over, the pages Chrome restored into its Browser, each beside
// its tab's session ID in the last session. None is a batch too. They have no
// delegate yet; releasing one drops it.
- (void)browser:(OABrowser*)browser
    didRestorePages:(NSArray<OAPage*>*)pages
     lastSessionIDs:(NSArray<NSNumber*>*)lastSessionIDs;
@end

// One window's side in one profile, as ArcCore's ArcBrowser.
@interface OABrowser : NSObject
- (instancetype)init NS_UNAVAILABLE;
// As a click on its toolbar button, for the window's active page.
- (void)executeExtensionAction:(NSString*)identifier;
- (void)setExtension:(NSString*)identifier pinned:(BOOL)pinned;
// Chrome's menu for the action, at the mouse.
- (void)showExtensionContextMenu:(NSString*)identifier;
- (void)focusExtensionPopup;
- (void)closeExtensionPopup;
@end

// A profile as Chromium lists it, loaded or not, as ArcCore's browser context
// attributes. Chromium keeps the name; the app stores none.
@interface OAProfileAttributes : NSObject
@property(nonatomic, readonly) NSString* identifier;
@property(nonatomic, readonly) NSString* name;
- (instancetype)init NS_UNAVAILABLE;
@end

@interface OAProfile : NSObject
@property(nonatomic, readonly) OADownloads* downloads;
@property(nonatomic, readonly) OAPreferences* preferences;
@property(nonatomic, readonly) OAExtensions* extensions;
- (instancetype)init NS_UNAVAILABLE;
// Nil until the profile has loaded.
- (nullable NSArray<OASiteSetting*>*)changedSiteSettingsForURL:(NSURL*)url;
- (void)setSiteSetting:(NSInteger)type to:(NSInteger)value forURL:(NSURL*)url;
- (void)loadDocumentAtURL:(NSURL*)url
               completion:(void (^)(NSString* finalURL,
                                    NSInteger status,
                                    NSData* _Nullable body))completion;
// Chromium's history text search, newest first, as ArcCore's history query
// options ask it. Loads the profile if needed.
- (void)queryHistoryWithSearchText:(NSString*)searchText
                        maxResults:(NSInteger)maxResults
                        completion:(void (^)(NSArray<OAHistoryEntry*>* entries))
                                       completion;
// The 16 pt icon the favicon service keeps for a page, nil when it has none.
- (void)faviconForPageURL:(NSString*)url
               completion:(void (^)(NSImage* _Nullable image))completion;
// Loads the profile if needed. ArcCore keeps one per window.
- (OAAutocomplete*)makeAutocomplete;
// Loads the profile if needed and reports to `delegate`, held weakly, until
// the result is released. The app keeps one per window and profile. A little
// window's is a `popup`, as ADK's.
- (OABrowser*)browserInWindow:(NSString*)windowIdentifier
                        popup:(BOOL)popup
                     delegate:(id<OABrowserDelegate>)delegate;
// Creates a page in the window's Browser for this profile, loading the profile
// first if needed. The page starts in the background with nothing loaded, or
// with the history of a closed page's `sessionID` (not -1) and `restored`;
// `completion` gets nil if it can't be created.
- (void)createPageInWindow:(NSString*)windowIdentifier
        restoringSessionID:(int32_t)sessionID
                  delegate:(nullable id<OAPageDelegate>)delegate
                completion:
                    (void (^)(OAPage* _Nullable page, BOOL restored))completion;
// Chrome's local profile name, as ArcCore's setUserVisibleName:.
- (void)setUserVisibleName:(NSString*)name;
@end

@interface OAEngine : NSObject
- (void)setBlockLists:(NSArray<NSString*>*)lists
           completion:(void (^)(BOOL success))completion;
- (void)setAdBlockExcludedHosts:(NSArray<NSString*>*)hosts;
- (instancetype)init NS_UNAVAILABLE;
// The profile's own context, or its incognito one, as ArcCore's
// getBrowserContext:type:. An incognito one shares its profile's preferences
// and extensions, and has downloads of its own, as ArcCore's
// ArcBrowserContext.downloads.
- (OAProfile*)profileWithIdentifier:(NSString*)identifier
                          incognito:(BOOL)incognito;
// In Chromium's order, as ArcCore's availableBrowserContextAttributes.
- (NSArray<OAProfileAttributes*>*)availableProfileAttributes;
// `completion` gets the new profile's identifier once it has loaded, or nil.
- (void)createProfileWithName:(NSString*)name
                   completion:
                       (void (^)(NSString* _Nullable identifier))completion;
// Lets go of the profile, then has Chrome delete it and its directory. YES if
// the deletion is scheduled. The app drops what it holds of the profile first.
- (BOOL)deleteProfileWithIdentifier:(NSString*)identifier;
// Binds the window once; a later call for the same identifier is ignored.
- (void)attachWindow:(NSWindow*)window withIdentifier:(NSString*)identifier;
// Drops the window's pages; its Browsers then close.
- (void)closeWindowWithIdentifier:(NSString*)identifier;
// Asks each page's beforeunload handler in tab strip order; every page stays.
- (void)askToLeaveWindowWithIdentifier:(NSString*)identifier
                            completion:(void (^)(BOOL leave))completion;
// Whether a profile's first Browser restores its last session, as ArcCore's
// feature for Arc's restore switch. Off until set.
- (void)setRestoresLastSession:(BOOL)restores;
// The app's windows of the last launch are back: a Browser restored for a
// window that isn't is closed.
- (void)finishedRestoringWindows;
// Saves and closes each profile's session on quit, as Chrome's quit does.
- (void)saveSessionsForQuit;
// As ArcCore's shutdown: unload handlers run, what quitting must keep is
// written, then `completion` runs.
- (void)shutDownForQuit:(void (^)(void))completion;
@end

NS_ASSUME_NONNULL_END

typedef void (*OACoreReadyCallback)(void* _Nullable context,
                                    void* _Nonnull engine);

extern "C" __attribute__((visibility("default"))) int OACoreMain(
    int argc,
    const char* _Nullable* _Nonnull argv,
    OACoreReadyCallback _Nonnull ready,
    void* _Nullable context);

#endif  // OA_OBJC_OACORE_H_
