import SwiftUI

/// The part of the day, for the greeting on Today and the sky over the garden.
enum Daypart: String {
    case morning, day, evening

    static var now: Daypart {
        #if DEBUG
        // To look at all three in the simulator:
        // xcrun simctl spawn booted defaults write com.joelhirzel.kotoba debug.daypart evening
        if let forced = UserDefaults.standard.string(forKey: "debug.daypart").flatMap(Daypart.init) {
            return forced
        }
        #endif
        switch Calendar.current.component(.hour, from: .now) {
        case 4..<11: return .morning
        case 11..<18: return .day
        default: return .evening
        }
    }
}
