import Foundation
import SwiftUI

/// User-selectable layout density controlling vertical/horizontal spacing and card gaps
/// across scrollable content surfaces.
public enum UIDensity: String, CaseIterable, Sendable, Identifiable {
    case crate
    case studio
    case lounge

    public static let storageKey = "rush.uiDensity"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .crate: "Crate (Compact)"
        case .studio: "Studio (Default)"
        case .lounge: "Lounge (Comfortable)"
        }
    }

    public var name: LocalizedStringKey {
        LocalizedStringKey(title)
    }

    public var shortName: LocalizedStringKey {
        switch self {
        case .crate: "Crate"
        case .studio: "Studio"
        case .lounge: "Lounge"
        }
    }

    public var rowVerticalPadding: CGFloat {
        switch self {
        case .crate: 6
        case .studio: 9
        case .lounge: 12
        }
    }

    public var sectionSpacing: CGFloat {
        switch self {
        case .crate: 20
        case .studio: 28
        case .lounge: 36
        }
    }

    public var cardGap: CGFloat {
        switch self {
        case .crate: 10
        case .studio: 14
        case .lounge: 18
        }
    }

    public var listHorizontalPadding: CGFloat {
        switch self {
        case .crate: 12
        case .studio: 16
        case .lounge: 20
        }
    }

    public static func loadInitial(from defaults: UserDefaults = .standard) -> UIDensity {
        if let raw = defaults.string(forKey: storageKey),
           let density = UIDensity(rawValue: raw) {
            return density
        }
        return .studio
    }
}

extension EnvironmentValues {
    @Entry public var uiDensity: UIDensity = .studio
}
