import AnimCursorCore

/// The characters that ship with the app. Raw values are saved in preferences.
/// The order matches `Character` in the shader.
public enum Toy: String, CaseIterable, Sendable {
    case mochi, snow, anya, biscuit, mali, puff, twinkle

    public var name: String { rawValue.capitalized }

    public var shape: Shape {
        switch self {
        case .mochi, .snow, .anya, .mali: .cat
        case .biscuit: .dog
        case .puff: .cloud
        case .twinkle: .star
        }
    }
}

public enum Look: String, CaseIterable, Sendable {
    case softToy, cartoon
}
