import Foundation

/// User-tagged flavor extraction, single-select. Drives the colored pill on
/// shot cards and the History filter.
enum Extraction: String, CaseIterable, Codable, Identifiable {
    case sour = "Sour"
    case perfect = "Perfect"
    case bitter = "Bitter"

    var id: String { rawValue }
}

/// Bean roast level. Surfaced as a colored pip on `PSRoastBadge`.
enum Roast: String, CaseIterable, Codable, Identifiable {
    case light = "Light"
    case medium = "Medium"
    case dark = "Dark"

    var id: String { rawValue }
}

/// Bean processing method. `.other` reveals an inline "Specify" text field
/// that writes to `Bean.processOther`.
enum BeanProcess: String, CaseIterable, Codable, Identifiable {
    case washed = "Washed"
    case natural = "Natural"
    case honey = "Honey"
    case wetHulled = "Wet Hulled"
    case other = "Other"

    var id: String { rawValue }
}

/// How a `Shot` was brewed. Every entry logged before pour over existed is
/// espresso (`Shot.methodRaw` defaults to "espresso"). The UI calls espresso
/// entries "shots" and pour over entries "brews". See DESIGN.md §4.2.
nonisolated enum BrewMethod: String, Codable, CaseIterable, Identifiable, Sendable {
    case espresso
    case pourOver

    var id: String { rawValue }

    var label: String {
        switch self {
        case .espresso: return "Espresso"
        case .pourOver: return "Pour Over"
        }
    }

    /// "shot" / "brew", for copy such as "Save shot" or "3 brews".
    var entryNoun: String {
        switch self {
        case .espresso: return "shot"
        case .pourOver: return "brew"
        }
    }
}

/// Discriminator for `Equipment` (one model serves espresso machines,
/// grinders and pour over brewers). Carries kind-specific copy used by the
/// add/edit forms and the Hardware tab. Grinders serve both brew methods.
enum EquipmentKind: String, Codable, CaseIterable, Identifiable {
    case machine
    case grinder
    case brewer

    var id: String { rawValue }

    var singular: String {
        switch self {
        case .machine: return "Machine"
        case .grinder: return "Grinder"
        case .brewer:  return "Brewer"
        }
    }

    var addLabel: String { "Add \(singular)" }
    var defaultName: String { "New \(singular)" }

    var sectionTitle: String {
        switch self {
        case .machine: return "Espresso Machines"
        case .grinder: return "Grinders"
        case .brewer:  return "Pour Over Brewers"
        }
    }

    var examplePlaceholder: String {
        switch self {
        case .machine: return "Flair Pro 3 Updated"
        case .grinder: return "J-Ultra"
        case .brewer:  return "Stagg [XF] Dripper"
        }
    }

    var exampleBrandPlaceholder: String {
        switch self {
        case .machine: return "Flair Espresso"
        case .grinder: return "1Zpresso"
        case .brewer:  return "Fellow"
        }
    }
}

/// Closed set of tasting-note tags, multi-select. Persisted as lowercase raw
/// values; `Shot.tags` decodes via `compactMap`, so unknown raw values from
/// older tag-set versions are silently dropped instead of crashing.
enum TastingTag: String, CaseIterable, Codable, Identifiable {
    case chocolate
    case caramel
    case fruity
    case citrus
    case floral
    case nutty
    case smoky
    case earthy

    var id: String { rawValue }

    var label: String { rawValue.capitalized }
}

/// Sort options for the History tab.
enum SortOrder: String, CaseIterable, Identifiable {
    case newest, oldest, highest, lowest

    var id: String { rawValue }
    var label: String {
        switch self {
        case .newest:  return "Newest first"
        case .oldest:  return "Oldest first"
        case .highest: return "Highest rated"
        case .lowest:  return "Lowest rated"
        }
    }
}
