import Foundation

/// User-tagged flavor extraction, single-select. Drives the colored pill on
/// shot cards and the History filter.
nonisolated enum Extraction: String, CaseIterable, Codable, Identifiable, Sendable {
    case sour = "Sour"
    case perfect = "Perfect"
    case bitter = "Bitter"

    var id: String { rawValue }

    /// The name on screen. The raw value is the stored (and exported) form
    /// and never changes; this can.
    var label: String {
        switch self {
        case .sour: "Sour"
        case .perfect: "Perfect"
        case .bitter: "Bitter"
        }
    }
}

/// Bean roast level. Surfaced as a colored pip on `PSRoastBadge`.
nonisolated enum Roast: String, CaseIterable, Codable, Identifiable, Sendable {
    case light = "Light"
    case medium = "Medium"
    case dark = "Dark"

    var id: String { rawValue }

    /// The name on screen. The raw value is the stored form and never
    /// changes; this can.
    var label: String {
        switch self {
        case .light: "Light"
        case .medium: "Medium"
        case .dark: "Dark"
        }
    }
}

/// Bean processing method. `.other` reveals an inline "Specify" text field
/// that writes to `Bean.processOther`.
nonisolated enum BeanProcess: String, CaseIterable, Codable, Identifiable, Sendable {
    case washed = "Washed"
    case natural = "Natural"
    case honey = "Honey"
    case wetHulled = "Wet Hulled"
    case other = "Other"

    var id: String { rawValue }

    /// The name on screen. The raw value is the stored form and never
    /// changes; this can.
    var label: String {
        switch self {
        case .washed: "Washed"
        case .natural: "Natural"
        case .honey: "Honey"
        case .wetHulled: "Wet Hulled"
        case .other: "Other"
        }
    }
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

    /// The brew ratio's x in 1:x: output over dose, where the output is the
    /// yield for espresso (1:2) and the total water for pour over (1:16);
    /// 0 without a dose. The one formula for entries, drafts, the CSV
    /// export and every screen that shows a ratio.
    func ratio(dose: Double, yield: Double, water: Double) -> Double {
        guard dose > 0 else { return 0 }
        return (self == .pourOver ? water : yield) / dose
    }

    /// "shot" / "brew", for copy such as "Save shot" or "3 brews".
    var entryNoun: String {
        switch self {
        case .espresso: return "shot"
        case .pourOver: return "brew"
        }
    }

    /// How many entries of each method, in words: "7 shots", "6 brews", or
    /// "7 shots and 6 brews" (`joiner` goes between the two). A method with
    /// none is left out, so a bag of brews never reads "0 shots"; with
    /// nothing at all it is "0 shots". The Bean page, History and About all
    /// count with it (upper-cased where they need it).
    static func entryCounts(shots: Int, brews: Int, joiner: String = " and ") -> String {
        func count(_ n: Int, _ method: BrewMethod) -> String {
            "\(n) \(method.entryNoun)\(n == 1 ? "" : "s")"
        }
        var parts: [String] = []
        if shots > 0 { parts.append(count(shots, .espresso)) }
        if brews > 0 { parts.append(count(brews, .pourOver)) }
        return parts.isEmpty ? count(0, .espresso) : parts.joined(separator: joiner)
    }
}

/// Discriminator for `Equipment` (one model serves espresso machines,
/// grinders and pour over brewers). Carries kind-specific copy used by the
/// add/edit forms and the Hardware tab. Grinders serve both brew methods.
nonisolated enum EquipmentKind: String, Codable, CaseIterable, Identifiable, Sendable {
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
nonisolated enum TastingTag: String, CaseIterable, Codable, Identifiable, Sendable {
    case chocolate
    case caramel
    case fruity
    case citrus
    case floral
    case nutty
    case smoky
    case earthy
    case berry
    case sweet
    case teaLike = "tealike"

    var id: String { rawValue }

    var label: String {
        self == .teaLike ? "Tea-like" : rawValue.capitalized
    }
}

/// How strong a pour over brew tasted, single-select and optional. Separate
/// from `Extraction` (sour / bitter) because a brew can be well extracted
/// and still too thin or too heavy. Pour over only; see DESIGN.md §7.
nonisolated enum BrewStrength: String, CaseIterable, Codable, Identifiable, Sendable {
    case thin = "Thin"
    case right = "Right"
    case heavy = "Heavy"

    var id: String { rawValue }

    /// The name on screen. The raw value is the stored (and exported) form
    /// and never changes; this can.
    var label: String {
        switch self {
        case .thin: "Thin"
        case .right: "Right"
        case .heavy: "Heavy"
        }
    }
}

/// Sort options for the History tab. Not `SortOrder`, which would hide
/// Foundation's (`@Query(order:)` uses it).
nonisolated enum HistorySort: String, CaseIterable, Identifiable, Sendable {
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
