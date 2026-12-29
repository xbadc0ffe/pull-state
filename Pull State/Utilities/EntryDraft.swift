// EntryDraft.swift
//
// One entry being logged, as plain values. Both ways of logging fill it in:
// the guided flow (starting from a `PourOverPlan` / `EspressoPlan`, times from
// a `BrewTimeline`) and the Manual Log form (typed values). It is the only
// code that turns an entry into a `Shot`, so the two can never store a field
// differently. Unit-tested in `EntryDraftTests`.
import Foundation

/// The values of one shot or brew before it is saved. Times are seconds;
/// nil means "not recorded". `temp` is Celsius. Espresso uses `yield`, the
/// pressures, the paper filter and the two timer values; pour over uses the
/// bloom, the pours and the brew time; the rest is shared. Equatable so a
/// form can tell whether anything changed since it opened.
struct EntryDraft: Equatable {
    var method: BrewMethod
    var date: Date
    var grind: String
    var dose: Double
    /// Celsius.
    var temp: Double

    // Espresso
    var yield: Double
    var pressure: Double
    var preInfPressure: Double
    var usedPaperFilter: Bool
    var preInfusion: Double?
    var pullTime: Double?

    // Pour over
    var bloomWater: Double?
    var bloomTime: Double?
    /// Cumulative weights (bloom included) and end times, one per pour. The
    /// last pour's end is `brewTime`, and its own `endTime` isn't saved.
    var pours: [PourStep]
    /// When the last pour had drained: the end of the brew.
    var brewTime: Double?

    // Rating
    var rating: Int
    var extraction: Extraction?
    /// Pour over only; ignored for espresso.
    var strength: BrewStrength?
    var tags: Set<TastingTag>
    var notes: String
    var photoData: Data?

    /// An empty entry: zero numbers, nothing recorded, unrated, dated now.
    init(method: BrewMethod) {
        self.method = method
        self.date = .now
        self.grind = ""
        self.dose = 0
        self.temp = 0
        self.yield = 0
        self.pressure = 0
        self.preInfPressure = 0
        self.usedPaperFilter = false
        self.preInfusion = nil
        self.pullTime = nil
        self.bloomWater = nil
        self.bloomTime = nil
        self.pours = []
        self.brewTime = nil
        self.rating = 0
        self.extraction = nil
        self.strength = nil
        self.tags = []
        self.notes = ""
        self.photoData = nil
    }

    /// A pour over entry pre-filled with the plan's numbers. The pours get
    /// the plan's weights; every time stays unrecorded until the timer (or
    /// the user) supplies it.
    static func from(plan: PourOverPlan) -> EntryDraft {
        var d = EntryDraft(method: .pourOver)
        d.grind = plan.grind ?? ""
        d.dose = plan.dose
        d.temp = plan.temp
        d.bloomWater = plan.bloomWater
        d.pours = plan.pours.map { PourStep(weight: $0.weight, endTime: nil) }
        return d
    }

    /// An espresso entry pre-filled with the plan's numbers; the timer values
    /// stay unrecorded.
    static func from(plan: EspressoPlan) -> EntryDraft {
        var d = EntryDraft(method: .espresso)
        d.grind = plan.grind ?? ""
        d.dose = plan.dose
        d.yield = plan.yield
        d.temp = plan.temp
        d.pressure = plan.pullPressure
        d.preInfPressure = plan.preInfPressure
        return d
    }

    /// Pour over: total water, the last pour's weight (0 with no pours).
    var water: Double { pours.last?.weight ?? 0 }

    /// Pour over: a corrected scale reading for pour `index`. The readings
    /// stay in order (`PourWeights`): later pours below it rise to it,
    /// earlier pours and the bloom water above it come down to it. The
    /// guided flow and Manual Log both set weights through here.
    mutating func setPourWeight(_ grams: Double, at index: Int) {
        let result = PourWeights.setting(pour: index, to: grams, bloomWater: bloomWater, pours: pours)
        bloomWater = result.bloomWater
        pours = result.pours
    }

    /// Pour over: a corrected bloom water; pours below it rise to it. Nil
    /// means "not recorded" and leaves the pours alone.
    mutating func setBloomWater(_ grams: Double?) {
        bloomWater = grams
        if let grams { pours = PourWeights.setting(bloomWater: grams, pours: pours) }
    }

    /// Pour over: when pour `index` ended, seconds from the start; the last
    /// one ends with the brew (`PourEditing.shownTimes`).
    func pourTime(at index: Int) -> Double? {
        let shown = PourEditing.shownTimes(pours, brewTime: brewTime)
        return shown.indices.contains(index) ? shown[index].endTime : nil
    }

    /// Pour over: a typed end time for pour `index`; the last pour's is the
    /// brew's end.
    mutating func setPourTime(_ time: Double?, at index: Int) {
        guard pours.indices.contains(index) else { return }
        if index == pours.count - 1 {
            brewTime = time
            pours[index].endTime = nil
        } else {
            pours[index].endTime = time
        }
    }

    /// Yield / dose for espresso, water / dose for pour over
    /// (`BrewMethod.ratio`); 0 with no dose.
    var ratio: Double { method.ratio(dose: dose, yield: yield, water: water) }

    /// Copies the timer's times in, rounded to 0.1 s; a time the timeline
    /// hasn't recorded (or an undone tap) becomes nil. A timeline of the
    /// other method is ignored. For pour over the pours are matched to the
    /// timeline's pour count: extra pours are dropped, missing ones repeat
    /// the last weight.
    mutating func apply(timeline: BrewTimeline) {
        guard timeline.method == method else { return }
        switch method {
        case .espresso:
            preInfusion = timeline.preInfusion.map(Self.tenth)
            pullTime = timeline.pullTime.map(Self.tenth)
        case .pourOver:
            bloomTime = timeline.bloomTime.map(Self.tenth)
            brewTime = timeline.brewTime.map(Self.tenth)
            let ends = timeline.pourEndTimes
            if pours.count > ends.count {
                pours.removeLast(pours.count - ends.count)
            }
            while pours.count < ends.count {
                pours.append(PourStep(weight: pours.last?.weight ?? bloomWater ?? 0))
            }
            for i in pours.indices {
                pours[i].endTime = ends[i].map(Self.tenth)
            }
        }
    }

    /// The `Shot` this entry saves as; not inserted or saved. Espresso stores
    /// 0 in the pour over fields and has no brewer or strength; pour over
    /// stores 0 in yield, the pressures and the espresso times and has no
    /// machine or paper filter, and its last pour has no end time of its own
    /// (it ends at `brewTime`). The grind is trimmed and times are kept to
    /// 0.1 s.
    func makeShot(bean: Bean, machine: Equipment?, grinder: Equipment?, brewer: Equipment?) -> Shot {
        let orderedTags = TastingTag.allCases.filter(tags.contains)
        switch method {
        case .espresso:
            return Shot(
                date: date,
                bean: bean,
                machine: machine,
                grinder: grinder,
                method: .espresso,
                grindSetting: trimmedGrind,
                dose: dose,
                yield: yield,
                waterTemp: temp,
                pressure: pressure,
                preInfPressure: preInfPressure,
                preInfusion: Self.tenth(preInfusion ?? 0),
                pull: Self.tenth(pullTime ?? 0),
                extraction: extraction,
                tags: orderedTags,
                rating: rating,
                notes: notes,
                usedPaperFilter: usedPaperFilter,
                photoData: photoData
            )
        case .pourOver:
            return Shot(
                date: date,
                bean: bean,
                grinder: grinder,
                brewer: brewer,
                method: .pourOver,
                grindSetting: trimmedGrind,
                dose: dose,
                yield: 0,
                waterTemp: temp,
                pressure: 0,
                preInfPressure: 0,
                preInfusion: 0,
                pull: 0,
                extraction: extraction,
                strength: strength,
                tags: orderedTags,
                rating: rating,
                notes: notes,
                water: water,
                bloomWater: bloomWater,
                bloomTime: bloomTime.map(Self.tenth),
                pourCount: pours.isEmpty ? nil : pours.count,
                pours: pours.enumerated().map { i, pour in
                    PourStep(weight: pour.weight, endTime: i < pours.count - 1 ? pour.endTime.map(Self.tenth) : nil)
                },
                brewTime: finishTime,
                photoData: photoData
            )
        }
    }

    /// Writes only the rating part (rating, extraction, strength, tasting
    /// notes, notes, photo) onto an entry that is already saved: the rate
    /// page comes after Save. Strength is only kept for a pour over.
    func applyRating(to shot: Shot) {
        shot.rating = rating
        shot.extraction = extraction
        shot.strength = shot.method == .pourOver ? strength : nil
        shot.tags = TastingTag.allCases.filter(tags.contains)
        shot.notes = notes
        shot.photoData = photoData
    }

    /// The values the post-save "Save recipe?" / "Adjust recipe?" prompt
    /// compares with the bean's recipe.
    var promptPayload: RecipePromptPayload {
        switch method {
        case .espresso:
            return .espresso(RecipePromptValues(
                dose: dose,
                yield: yield,
                temp: temp,
                pressure: pressure,
                grind: trimmedGrind,
                preInfusion: Self.tenth(preInfusion ?? 0),
                preInfusionUsed: preInfusion != nil,
                pullTime: Self.tenth(pullTime ?? 0),
                pullTimeUsed: pullTime != nil
            ))
        case .pourOver:
            return .pourOver(PourOverPromptValues(
                dose: dose,
                water: water,
                temp: temp,
                grind: trimmedGrind,
                bloomWater: bloomWater,
                bloomTime: bloomTime.map(Self.tenth),
                pours: pours.isEmpty ? nil : pours.count,
                brewTime: finishTime,
                pourWeights: pours.map(\.weight),
                pourTimes: promptPourTimes
            ))
        }
    }

    /// The pour end times a recipe can take. The brew doesn't know when the
    /// last pour ended and its drain began, so that is one suggested pour
    /// length after the pour before it, at most the brew's end.
    private var promptPourTimes: [Double?] {
        var times = pours.map { $0.endTime.map(Self.tenth) }
        guard let last = times.indices.last, let finish = finishTime else { return times }
        let before = last == 0 ? bloomTime.map(Self.tenth) : times[last - 1]
        times[last] = before.map { min($0 + BrewDefaults.PourOver.pourLength, finish) }
        return times
    }

    /// Pour over: when the last pour had drained, as saved. Also covers a
    /// last pour whose time was typed while another pour came after it.
    private var finishTime: Double? {
        pours.isEmpty ? brewTime.map(Self.tenth) : pourTime(at: pours.count - 1).map(Self.tenth)
    }

    private var trimmedGrind: String {
        grind.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Times are stored to 0.1 s, the precision the guided timer shows.
    private static func tenth(_ seconds: Double) -> Double {
        (seconds * 10).rounded() / 10
    }
}
