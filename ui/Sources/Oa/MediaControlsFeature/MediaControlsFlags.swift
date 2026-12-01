import Foundation

/// Arc's remote flags for the mini player, as user defaults under Arc's names. Each default is what Arc 1.175.0 had
/// on the author's Mac: the recording tabs' mini player on, the scrolling title off.
enum MediaControlsFlags {
    static var miniPlayerMarqueeTitleEnabled: Bool {
        UserDefaults.standard.bool(forKey: "miniPlayerMarqueeTitleEnabled")
    }

    static var mediaTrayForRecordingTabsEnabled: Bool {
        UserDefaults.standard.object(forKey: "mediaTrayForRecordingTabsEnabled") as? Bool ?? true
    }
}
