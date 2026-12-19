import Foundation
import Observation

/// Learning state of one card — same fields as the web app (times in ms since 1970).
struct CardState: Codable, Equatable {
    var box: Int
    var due: Double
    var seen: Bool
    var t: Double?     // when last answered (used to merge devices)
}

/// ⭐ Difficult word: starred or not, and when that last changed (latest change wins when merging).
struct FavState: Codable, Equatable {
    var on: Bool
    var t: Double
}

/// File format shared with the web app's "Send progress" / "Load progress".
struct ProgressFile: Codable {
    var app: String = "pt-vocab"
    var v: Int = 1
    var exported: Double
    var progress: [String: CardState]
    var favorites: [String: FavState]? = nil
}

/// Spaced repetition (Leitner boxes) + saving + iCloud sync between devices.
@MainActor
@Observable
final class ProgressStore {
    /// Days until the next review, per box. Box 0 = new.
    static let intervals: [Double] = [0, 1, 3, 7, 16, 35, 90]
    static var maxBox: Int { intervals.count - 1 }
    static let learnBatch = 10
    private static let day: Double = 24 * 60 * 60 * 1000
    private static let key = "progress-v1"
    private static let favKey = "favorites-v1"
    /// When progress was last reset (ms). Older progress from iCloud or another device is ignored,
    /// so a reset on one device isn't undone by the next sync.
    private static let resetKey = "progress-reset-at"
    /// A starred word never waits longer than this many days.
    static let favMaxDays: Double = 3

    private(set) var states: [String: CardState] = [:]
    private(set) var favorites: [String: FavState] = [:]
    /// Bumped on every change so views refresh their numbers.
    private(set) var revision = 0
    private var resetAt: Double = 0

    private let cloud = NSUbiquitousKeyValueStore.default
    /// Card ids that moved to another deck (old -> new); see `useRenames`.
    private var renames: [String: String] = [:]

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let s = try? JSONDecoder().decode([String: CardState].self, from: data) {
            states = s
        }
        if let data = UserDefaults.standard.data(forKey: Self.favKey),
           let f = try? JSONDecoder().decode([String: FavState].self, from: data) {
            favorites = f
        }
        resetAt = UserDefaults.standard.double(forKey: Self.resetKey)
        NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: cloud, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.pullFromCloud()
                self?.pullFavoritesFromCloud()
            }
        }
        cloud.synchronize()
        pullFromCloud()
        pullFavoritesFromCloud()
    }

    nonisolated static func now() -> Double { Date().timeIntervalSince1970 * 1000 }

    // MARK: SRS

    func state(_ id: String) -> CardState { states[id] ?? CardState(box: 0, due: 0, seen: false) }
    func isNew(_ id: String) -> Bool { !state(id).seen }
    func isLearned(_ id: String) -> Bool { state(id).box >= 2 }
    func isDue(_ id: String, now: Double = ProgressStore.now()) -> Bool {
        let s = state(id)
        return s.seen && s.due <= now
    }

    func rate(_ id: String, correct: Bool) {
        let s = state(id)
        let box = correct ? min(Self.maxBox, s.box + 1) : 1
        let now = Self.now()
        var days = Self.intervals[box]
        if isFavorite(id) { days = min(days, Self.favMaxDays) }   // ⭐ words come back sooner
        states[id] = CardState(box: box, due: now + days * Self.day, seen: true, t: now)
        save()
    }

    struct Stats { var due = 0, learned = 0, new = 0, total = 0 }

    func stats(_ cards: [Card]) -> Stats {
        _ = revision
        let now = Self.now()
        var s = Stats(total: cards.count)
        for c in cards {
            if isNew(c.id) { s.new += 1; continue }
            if isLearned(c.id) { s.learned += 1 }
            if isDue(c.id, now: now) { s.due += 1 }
        }
        return s
    }

    /// Due reviews (shuffled) + up to 10 new words — exactly like the web app.
    func learnQueue(_ cards: [Card]) -> [Card] {
        let now = Self.now()
        let due = cards.filter { isDue($0.id, now: now) }
        let new = cards.filter { isNew($0.id) }.prefix(Self.learnBatch)
        // ⭐ starred reviews first, then the others, then new words
        return due.filter { isFavorite($0.id) }.shuffled() + due.filter { !isFavorite($0.id) }.shuffled() + new
    }

    func resetAll() {
        resetAt = Self.now()
        UserDefaults.standard.set(resetAt, forKey: Self.resetKey)
        cloud.set(resetAt, forKey: Self.resetKey)
        states = [:]
        save()                 // uploads the empty progress to iCloud
        cloud.synchronize()
    }

    /// Progress answered before the last reset (or with no time at all) doesn't count any more.
    private func afterReset(_ s: CardState) -> Bool { resetAt == 0 || (s.t ?? 0) >= resetAt }

    /// Another device reset its progress later than we did: drop our old progress too.
    private func applyRemoteReset() {
        let remote = cloud.double(forKey: Self.resetKey)
        guard remote > resetAt else { return }
        resetAt = remote
        UserDefaults.standard.set(resetAt, forKey: Self.resetKey)
        let kept = states.filter { afterReset($0.value) }
        if kept.count != states.count {
            states = kept
            save(pushToCloud: false)
        }
    }

    // MARK: ⭐ Difficult words

    func isFavorite(_ id: String) -> Bool { favorites[id]?.on == true }

    func favoriteCards(_ cards: [Card]) -> [Card] {
        _ = revision
        return cards.filter { isFavorite($0.id) }
    }

    func toggleFavorite(_ id: String) {
        let on = !isFavorite(id)
        let now = Self.now()
        favorites[id] = FavState(on: on, t: now)
        saveFavorites()
        // Starring a word scheduled far ahead brings it forward.
        if on, var s = states[id], s.seen, s.due > now + Self.favMaxDays * Self.day {
            s.due = now
            s.t = now
            states[id] = s
            save()
        }
    }

    /// Merge stars from another device. Returns how many words changed.
    @discardableResult
    func mergeFavorites(_ incoming: [String: FavState], pushToCloud: Bool = true) -> Int {
        var changed = 0
        for (id0, f) in incoming where f.t.isFinite {
            let id = renames[id0] ?? id0
            if let mine = favorites[id], mine.t >= f.t { continue }
            if isFavorite(id) != f.on { changed += 1 }
            favorites[id] = f
        }
        saveFavorites(pushToCloud: pushToCloud)
        return changed
    }

    private func saveFavorites(pushToCloud: Bool = true) {
        revision += 1
        if let data = try? JSONEncoder().encode(favorites) {
            UserDefaults.standard.set(data, forKey: Self.favKey)
            if pushToCloud { cloud.set(data, forKey: Self.favKey) }
        }
    }

    private func pullFavoritesFromCloud() {
        guard let data = cloud.data(forKey: Self.favKey),
              let remote = try? JSONDecoder().decode([String: FavState].self, from: data) else {
            if !favorites.isEmpty, let d = try? JSONEncoder().encode(favorites) { cloud.set(d, forKey: Self.favKey) }
            return
        }
        mergeFavorites(remote, pushToCloud: false)
        if let d = try? JSONEncoder().encode(favorites), d != data { cloud.set(d, forKey: Self.favKey) }
    }

    // MARK: Saving + merging

    private func save(pushToCloud: Bool = true) {
        revision += 1
        if let data = try? JSONEncoder().encode(states) {
            UserDefaults.standard.set(data, forKey: Self.key)
            if pushToCloud { cloud.set(data, forKey: Self.key) }
        }
    }

    /// Words moved to another deck keep their progress: re-key saved states (old id -> new id).
    func useRenames(_ map: [String: String]) {
        guard !map.isEmpty else { return }
        renames = map
        guard states.keys.contains(where: { map[$0] != nil }) else { return }
        states = renamed(states)
        save()
    }

    private func renamed(_ incoming: [String: CardState]) -> [String: CardState] {
        guard !renames.isEmpty else { return incoming }
        var out: [String: CardState] = [:]
        for (id, s) in incoming {
            let n = renames[id] ?? id
            if Self.wins(s, over: out[n]) { out[n] = s }
        }
        return out
    }

    /// Is `b` (from elsewhere) newer/better than `a` (this device)?
    private static func wins(_ b: CardState, over a: CardState?) -> Bool {
        guard let a else { return true }
        switch (b.t, a.t) {
        case let (bt?, at?): return bt > at                          // latest answer wins
        case (nil, nil): return b.box > a.box || (b.box == a.box && b.due > a.due)
        default: return b.box != a.box ? b.box > a.box : b.t != nil
        }
    }

    private static func valid(_ s: CardState) -> Bool {
        s.box >= 0 && s.box <= maxBox && s.due.isFinite
    }

    /// Merge another device's progress in. Returns how many words changed.
    @discardableResult
    func merge(_ incoming: [String: CardState], pushToCloud: Bool = true) -> Int {
        var changed = 0
        for (id, s) in renamed(incoming) where Self.valid(s) && Self.wins(s, over: states[id]) {
            states[id] = s
            changed += 1
        }
        if changed > 0 { save(pushToCloud: pushToCloud) }
        return changed
    }

    // MARK: iCloud (automatic sync between iPhone, iPad and Mac)

    private func pullFromCloud() {
        applyRemoteReset()
        guard let data = cloud.data(forKey: Self.key),
              let remote = try? JSONDecoder().decode([String: CardState].self, from: data) else {
            // Nothing in iCloud yet: upload what this device has.
            if !states.isEmpty, let d = try? JSONEncoder().encode(states) { cloud.set(d, forKey: Self.key) }
            return
        }
        merge(remote.filter { afterReset($0.value) }, pushToCloud: false)
        // Upload the combined result so every device ends up the same.
        if let d = try? JSONEncoder().encode(states), d != data { cloud.set(d, forKey: Self.key) }
    }

    // MARK: Progress files (compatible with the web app)

    func exportFile() throws -> URL {
        let file = ProgressFile(exported: Self.now(), progress: states, favorites: favorites)
        let enc = JSONEncoder()
        enc.outputFormatting = [.sortedKeys]
        let day = ISO8601DateFormatter.string(from: Date(), timeZone: .current, formatOptions: [.withFullDate])
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("portugues-progress-\(day).json")
        try enc.encode(file).write(to: url, options: .atomic)
        return url
    }

    enum ImportError: LocalizedError {
        case notAProgressFile
        var errorDescription: String? {
            "That isn't a progress file from this app. Pick the “portugues-progress-….json” file."
        }
    }

    /// Load a progress file (from this app or the web app). Returns words changed.
    func importFile(_ url: URL) throws -> (changed: Int, exported: Date?) {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        guard let raw = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              raw["app"] as? String == "pt-vocab",
              let prog = raw["progress"] as? [String: Any] else { throw ImportError.notAProgressFile }
        // Decode entry by entry so one odd entry can't spoil the whole file.
        var incoming: [String: CardState] = [:]
        for (id, value) in prog {
            guard let d = try? JSONSerialization.data(withJSONObject: value),
                  let s = try? JSONDecoder().decode(CardState.self, from: d) else { continue }
            incoming[id] = s
        }
        var favs: [String: FavState] = [:]
        for (id, value) in (raw["favorites"] as? [String: Any]) ?? [:] {
            guard let d = try? JSONSerialization.data(withJSONObject: value),
                  let f = try? JSONDecoder().decode(FavState.self, from: d) else { continue }
            favs[id] = f
        }
        let exported = (raw["exported"] as? Double).map { Date(timeIntervalSince1970: $0 / 1000) }
        return (merge(incoming) + mergeFavorites(favs), exported)
    }
}
