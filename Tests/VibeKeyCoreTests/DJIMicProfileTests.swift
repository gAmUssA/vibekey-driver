import Foundation
import Testing
@testable import VibeKeyCore

struct DJIMicProfileTests {
    @Test func legacyShortcutStaysImmediateUntilExtraTapsAreMapped() throws {
        var profiles = DJIMicProfiles(shortcut: "f18")
        #expect(profiles.current[.single] == "f18")
        #expect(!profiles.current.hasMultipleTaps)
        #expect(profiles.current[.double].isEmpty)
        profiles.set("cmd+z", for: .double)
        profiles.set("cmd+shift+z", for: .triple)
        #expect(profiles.current.hasMultipleTaps)
        #expect(profiles.current[.double] == "cmd+z")
        #expect(profiles.current[.triple] == "shift+cmd+z")
        let data = try PropertyListEncoder().encode(profiles)
        let restored = try PropertyListDecoder().decode(DJIMicProfiles.self, from: data)
        #expect(restored == profiles)
    }

    @Test func unknownSchemaOrInvalidProfileSelectionDoesNotLoad() throws {
        let data = try PropertyListEncoder().encode(DJIMicProfiles(shortcut: "f19"))
        let object = try PropertyListSerialization.propertyList(from: data, format: nil)
        let profiles = try #require(object as? [String: Any])
        for field in ["schema_version", "selected"] {
            var bad = profiles
            bad[field] = 99
            let stored = try PropertyListSerialization.data(fromPropertyList: bad, format: .binary, options: 0)
            #expect(throws: DecodingError.self) {
                try PropertyListDecoder().decode(DJIMicProfiles.self, from: stored)
            }
        }
    }

    @Test func duplicatingAndRenamingPreserveTheOriginal() {
        var profiles = DJIMicProfiles(shortcut: "f19")
        let initial = profiles.current
        #expect(profiles.canUseName(" \n") == false)
        #expect(!profiles.canUseName(initial.name.uppercased()))
        #expect(!profiles.canUseName("Work\nOther"))
        profiles.duplicate(as: " Work ")
        #expect(profiles.current.name == "Work")
        #expect(profiles.current[.single] == "f19")
        profiles.set("ctrl+option+d", for: .single)
        profiles.rename(to: "Writing")
        profiles.select(initial.name)
        #expect(profiles.current == initial)
        profiles.select("Writing")
        #expect(profiles.current[.single] == "ctrl+option+d")
        profiles.deleteCurrent()
        #expect(profiles.current == initial)
    }

    @Test func invalidEditsNeverClearTheLastProfileOrPrimaryKey() {
        var profiles = DJIMicProfiles(shortcut: "f14")
        let count = profiles.items.count
        profiles.duplicate(as: "  ")
        profiles.rename(to: " ")
        profiles.select("missing")
        profiles.set("", for: .single)
        profiles.set("cmd++z", for: .double)
        #expect(profiles.current[.single] == "f14")
        #expect(profiles.current[.double].isEmpty)
        #expect(profiles.items.count == count)
        for _ in 0...count { profiles.deleteCurrent() }
        #expect(profiles.items.count == 1)
    }

    @Test func shortBurstsOnlyResolveOnce() {
        var burst = DJITapSequence()
        #expect(burst.tap(at: 1) == nil)
        #expect(burst.finish(at: 1.3) == nil)
        #expect(burst.finish(at: 1.85) == .single)
        #expect(burst.finish(at: 1.86) == nil)
        #expect(burst.tap(at: 2) == nil)
        #expect(burst.tap(at: 2.6) == nil)
        #expect(burst.finish(at: 3.5) == .double)
        #expect(burst.tap(at: 4) == nil)
        #expect(burst.tap(at: 4.5) == nil)
        #expect(burst.tap(at: 5) == .triple)
        #expect(burst.deadline == nil)
    }

    @Test func lateTimerCannotSendAnOldKey() {
        var burst = DJITapSequence()
        #expect(burst.tap(at: 1) == nil)
        #expect(burst.finish(at: 2.2) == nil)
        #expect(burst.deadline == nil)
    }
}
