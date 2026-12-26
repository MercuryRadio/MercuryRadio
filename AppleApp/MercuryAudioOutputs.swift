#if os(iOS)
import AVKit
import SwiftUI
import UIKit

/// Apple's audio picker handles local, connected Bluetooth, and AirPlay routes.
/// It owns discovery and route changes; Mercury never changes system output itself.
struct IOSAirPlayButton: UIViewRepresentable {
    var onPresentationChange: (Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onPresentationChange: onPresentationChange) }
    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.tintColor = .white
        picker.activeTintColor = .systemBlue
        picker.prioritizesVideoDevices = false
        picker.delegate = context.coordinator
        picker.accessibilityLabel = "Audio output and AirPlay"
        picker.accessibilityHint = "Choose speakers, headphones, or an AirPlay device"
        return picker
    }
    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {
        context.coordinator.onPresentationChange = onPresentationChange
    }
    final class Coordinator: NSObject, AVRoutePickerViewDelegate {
        var onPresentationChange: (Bool) -> Void
        init(onPresentationChange: @escaping (Bool) -> Void) { self.onPresentationChange = onPresentationChange }
        func routePickerViewWillBeginPresentingRoutes(_ routePickerView: AVRoutePickerView) { onPresentationChange(true) }
        func routePickerViewDidEndPresentingRoutes(_ routePickerView: AVRoutePickerView) { onPresentationChange(false) }
    }
}
#endif
