import Foundation
import Testing
@testable import VibeKeyCore

struct DJISelectorTests {
    @Test func legacyProfilesMigrateByBindingWithoutRenamingOrChangingSelection() throws {
        let legacy: [String: Any] = [
            "schema_version": 1, "selected": 1,
            "items": [
                ["name": "Voice", "single": "f18", "double": "", "triple": ""],
                ["name": "Work", "single": "cmd+d", "double": "", "triple": "f12"]
            ]
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: legacy, format: .binary, options: 0)
        var profiles = try PropertyListDecoder().decode(DJIMicProfiles.self, from: data)
        #expect(profiles.current.name == "Work")
        #expect(profiles.current.mode == .multiTap)
        #expect(profiles.current[.triple] == "f12")
        profiles.select("Voice")
        #expect(profiles.current.mode == .dictationOnly)
        #expect(profiles.current[.single] == "f18")
        let upgraded = try PropertyListEncoder().encode(profiles)
        let object = try PropertyListSerialization.propertyList(from: upgraded, format: nil)
        #expect((object as? [String: Any])?["schema_version"] as? Int == 2)
    }

    @Test func modeChangesKeepCustomKeysSeparateAndRememberTiming() throws {
        var profiles = DJIMicProfiles(shortcut: "ctrl+option+d")
        profiles.set("f12", for: .double)
        profiles.set("f15", for: .triple)
        profiles.setMode(.timedSelector)
        #expect(profiles.current.actions == [.single, .send, .undo])
        #expect(profiles.current[.send] == "return")
        #expect(profiles.current[.undo] == "cmd+z")
        profiles.set("cmd+return", for: .send)
        profiles.configureSelector {
            $0.order = .undoDictateSend
            $0.pace = .relaxed
            $0.tint = .purple
        }
        profiles.setMode(.dictationOnly)
        #expect(profiles.current.actions == [.single])
        #expect(!profiles.current.hasMultipleTaps)
        profiles.setMode(.multiTap)
        #expect(profiles.current.actions == [.single, .double, .triple])
        #expect(profiles.current[.double] == "f12")
        #expect(profiles.current[.triple] == "f15")
        profiles.setMode(.timedSelector)
        let encoded = try PropertyListEncoder().encode(profiles)
        let copy = try PropertyListDecoder().decode(DJIMicProfiles.self, from: encoded)
        #expect(copy.current.actions == [.undo, .single, .send])
        #expect(copy.current[.single] == "ctrl+option+d")
        #expect(copy.current[.send] == "cmd+return")
        #expect(copy.current.selector.pace == .relaxed)
        #expect(copy.current.selector.tint == .purple)
    }

    @Test func bareReturnIsOnlyAvailableForTheConfirmedSendAction() {
        for action in DJIAction.allCases {
            #expect(DJIMicProfile.shortcut("enter", for: action) == (action == .send ? "return" : nil))
            #expect(DJIMicProfile.shortcut("x", for: action) == nil)
        }
        var profiles = DJIMicProfiles(shortcut: "f13")
        profiles.setMode(.timedSelector)
        profiles.set("", for: .send)
        profiles.set("return", for: .undo)
        #expect(profiles.current[.send] == "return")
        #expect(profiles.current[.undo] == "cmd+z")
    }

    @Test func selectorUsesOnlyThreeVisibleBeatsAndExpiresWithoutAnAction() {
        for pace in DJISelectorPace.allCases {
            for order in DJIBeatOrder.allCases {
                let settings = DJISelectorSettings(order: order, pace: pace)
                let selector = DJISelector(start: 10, settings: settings)
                let first = 10 + DJISelector.leadIn
                #expect(selector.phase(at: 10) == .preparing)
                #expect(selector.nextChange(after: 10) == first)
                #expect(Set(order.actions) == [.single, .send, .undo])
                for (index, action) in order.actions.enumerated() {
                    let start = first + Double(index) * pace.seconds
                    #expect(selector.phase(at: start) == .highlight(action))
                    #expect(selector.phase(at: start + pace.seconds - 0.001) == .highlight(action))
                    #expect(selector.nextChange(after: start) == first + Double(index + 1) * pace.seconds)
                }
                #expect(selector.phase(at: first + 3 * pace.seconds) == .expired)
                #expect(selector.nextChange(after: first + 3 * pace.seconds) == nil)
            }
        }
    }
}
