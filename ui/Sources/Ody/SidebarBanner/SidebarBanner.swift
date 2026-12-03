import SwiftUI

/// Arc's `SidebarBanner`, with the one banner Ody has.
enum SidebarBanner {
    enum Content: Equatable {
        case updateAvailableV2(UpdateAvailableV2State)
    }

    struct UpdateAvailableV2State: Equatable {
        var title: String
        var primaryButtonTitle: String
        var autoUpdateEnabled: Bool
        var autoUpdateFeatureEnabled: Bool
    }
}

struct SidebarBannerView: View {
    let softwareUpdate: SoftwareUpdate

    var body: some View {
        if case .updateAvailableV2(let state) = softwareUpdate.sidebarBanner {
            UpdateAvailableBanner(
                state: state, primaryAction: softwareUpdate.performUpdate,
                toggleAutoUpdateAction: { softwareUpdate.autoUpdatesEnabled.toggle() })
        }
    }
}
