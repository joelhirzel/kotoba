import Foundation

/// Nothing moves by itself while the tests take pictures to compare: no plants in the wind, no clouds, no blinking.
/// Only in debug builds, and only when the app is started with `-debug.still`.
enum Still {
    static let isOn: Bool = {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "debug.still")
        #else
        false
        #endif
    }()
}
