import SwiftUI

struct MacBrowserSidebar: View {
    @EnvironmentObject private var panels: PandoraPanels

    var body: some View {
        VStack(spacing: 0) {
            Picker("Browse", selection: $panels.sidebarTab) {
                ForEach(PandoraPanels.SidebarTab.allCases) { tab in
                    Text(tab.title).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(12)
            // Keep both lists mounted so switching tabs retains their selection,
            // scroll position, and any in-progress station editing.
            ZStack {
                StationsPanelView()
                    .opacity(panels.sidebarTab == .stations ? 1 : 0)
                    .allowsHitTesting(panels.sidebarTab == .stations)
                    .accessibilityHidden(panels.sidebarTab != .stations)
                MacHistorySidebar()
                    .opacity(panels.sidebarTab == .history ? 1 : 0)
                    .allowsHitTesting(panels.sidebarTab == .history)
                    .accessibilityHidden(panels.sidebarTab != .history)
            }
        }
    }
}
