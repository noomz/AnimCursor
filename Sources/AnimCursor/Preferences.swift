import AnimCursorToys
import Foundation

/// Everything the user can change, saved as it changes.
@MainActor
final class Preferences: ObservableObject {
    static let sizes = 40.0...220.0
    static let defaultActor = Toy.mochi.rawValue

    /// A `CharacterLibrary.Entry.id`.
    @Published var characterID: String { didSet { store.set(characterID, forKey: "character") } }
    /// The second character, or nil to walk alone.
    @Published var friendID: String? { didSet { store.set(friendID, forKey: "friend") } }
    @Published var look: Look { didSet { store.set(look.rawValue, forKey: "look") } }
    /// Height of a character in points.
    @Published var size: Double { didSet { store.set(size, forKey: "size") } }
    @Published var replacesPointer: Bool { didSet { store.set(replacesPointer, forKey: "replacesPointer") } }
    @Published var showsDot: Bool { didSet { store.set(showsDot, forKey: "showsDot") } }
    @Published var leavesPawPrints: Bool { didSet { store.set(leavesPawPrints, forKey: "leavesPawPrints") } }
    /// Seconds without activity.
    @Published var sleepAfter: Double { didSet { store.set(sleepAfter, forKey: "sleepAfter") } }
    @Published var watchesTyping: Bool { didSet { store.set(watchesTyping, forKey: "watchesTyping") } }
    /// Part of `watchesTyping`, so it does nothing while that is off.
    @Published var hopsOffText: Bool { didSet { store.set(hopsOffText, forKey: "hopsOffText") } }
    /// In pictures, recordings and shared screens, whichever app makes them.
    @Published var showsInCaptures: Bool { didSet { store.set(showsInCaptures, forKey: "showsInCaptures") } }
    @Published var isPaused = false

    private let store = UserDefaults.standard

    init() {
        store.register(defaults: ["size": 110.0, "replacesPointer": true, "showsDot": true, "sleepAfter": 30.0, "hopsOffText": true])
        characterID = store.string(forKey: "character") ?? Self.defaultActor
        friendID = store.string(forKey: "friend")
        look = store.string(forKey: "look").flatMap(Look.init) ?? .softToy
        size = min(max(store.double(forKey: "size"), Self.sizes.lowerBound), Self.sizes.upperBound)
        replacesPointer = store.bool(forKey: "replacesPointer")
        showsDot = store.bool(forKey: "showsDot")
        leavesPawPrints = store.bool(forKey: "leavesPawPrints")
        sleepAfter = max(5, store.double(forKey: "sleepAfter"))
        hopsOffText = store.bool(forKey: "hopsOffText")
        watchesTyping = store.bool(forKey: "watchesTyping")
        showsInCaptures = store.bool(forKey: "showsInCaptures")
    }
}
