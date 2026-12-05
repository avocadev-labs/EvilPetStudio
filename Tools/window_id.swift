// Prints the CGWindowID of the first on-screen window owned by a process name, for
// `screencapture -l <id>` (captures only that window). Usage: swift Tools/window_id.swift EvilPetStudio
import CoreGraphics
import Foundation

let arguments = Array(CommandLine.arguments.dropFirst())
let owner = arguments.first ?? "EvilPetStudio"
let title = arguments.count > 1 ? arguments[1] : nil
let windows = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []
let match = windows.first {
    ($0[kCGWindowOwnerName as String] as? String) == owner && ($0[kCGWindowLayer as String] as? Int) == 0
        && (title == nil || ($0[kCGWindowName as String] as? String) == title)
        && (($0[kCGWindowBounds as String] as? [String: Double])?["Width"] ?? 0) > 200
}
if let id = match?[kCGWindowNumber as String] as? Int {
    print(id)
} else {
    exit(1)
}
