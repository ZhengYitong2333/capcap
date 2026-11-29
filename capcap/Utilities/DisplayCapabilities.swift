import AppKit

enum DisplayCapabilities {
    static var supportsHistoryPanelNotch: Bool {
        NSScreen.screens.contains(where: screenSupportsHistoryPanelNotch)
    }

    private static func screenSupportsHistoryPanelNotch(_ screen: NSScreen) -> Bool {
        let displayID = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        return supportsHistoryPanelNotch(
            isMirrored: displayID.map { CGDisplayIsInMirrorSet($0.uint32Value) != 0 } ?? false,
            safeAreaTop: screen.safeAreaInsets.top,
            leftArea: screen.auxiliaryTopLeftArea,
            rightArea: screen.auxiliaryTopRightArea
        )
    }

    static func supportsHistoryPanelNotch(isMirrored: Bool, safeAreaTop: CGFloat,
                                          leftArea: NSRect?, rightArea: NSRect?) -> Bool {
        // AirPlay can expose only the mirror master, with no camera housing.
        // The history controller draws its regular external-display strip there.
        isMirrored || (safeAreaTop > 0 && leftArea?.isEmpty == false && rightArea?.isEmpty == false)
    }
}
