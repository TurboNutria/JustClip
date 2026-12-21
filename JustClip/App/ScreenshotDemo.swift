#if DEBUG
import Foundation
import JustClipDomain
#if os(macOS)
import AppKit
#endif
import PencilKit

/// Demo content for App Store screenshots: a fictional road trip to Marseille.
///
/// Launch with `-ScreenshotDemo` to run on a memory-only store filled with these pages
/// (nothing is saved, synced, indexed or shown in widgets). Add `-ScreenshotPage <slug>`
/// to open a specific page (`trip`, `hike`, `links`, `budget`), or `none` for the list.
/// Debug builds only.
@MainActor
enum ScreenshotDemo {
    static var isEnabled: Bool {
        ProcessInfo.processInfo.arguments.contains("-ScreenshotDemo")
    }

    /// The `-ScreenshotPage` argument, if any.
    static var requestedPage: String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-ScreenshotPage"), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }

    #if os(macOS)
    /// Mac App Store screenshots are 2880 x 1800: a 1440 x 900 pt window on a Retina display.
    static func sizeWindowWhenLaunched() {
        NotificationCenter.default.addObserver(forName: NSApplication.didFinishLaunchingNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { sizeWindow(attempt: 0) }
        }
    }

    /// The window can appear a while after launch (or only on reopen), so keep looking.
    private static func sizeWindow(attempt: Int) {
        guard attempt < 60 else { return }
        guard let window = NSApp.windows.first(where: { $0.isVisible && $0.canBecomeMain }),
              let screen = window.screen ?? NSScreen.main else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                MainActor.assumeIsolated { sizeWindow(attempt: attempt + 1) }
            }
            return
        }
        let size = CGSize(width: 1440, height: 900)
        let visible = screen.visibleFrame
        window.setFrame(CGRect(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2,
                               width: size.width, height: size.height), display: true)
        NSApp.activate()
    }
    #endif

    /// Fills the repository and returns the page to open (nil for the list).
    static func seed(_ repository: any PageRepository) -> Page.ID? {
        let now = Date.now
        func ago(_ minutes: Double) -> Date { now.addingTimeInterval(-minutes * 60) }

        let tripID = UUID()
        let hikeID = UUID()
        let linksID = UUID()
        let budgetID = UUID()
        let routeDrawing = Drawing(pageID: tripID, strokeData: ScreenshotSketches.route().dataRepresentation(), height: 230)
        let hikeDrawing = Drawing(pageID: hikeID, strokeData: ScreenshotSketches.calanques().dataRepresentation(), height: 250)

        let trip = Page(id: tripID, body: """
        # Road trip to Marseille
        Lyon → Avignon → Marseille, **3 days**, leaving Friday at 8

        ## Before we go
        - [x] Book the flat near the Vieux-Port
        - [x] Check the tyres and oil
        - [ ] Download offline maps
        - [ ] Fill the cooler with snacks
        - [ ] Charge the dashcam

        ## The route
        \(DrawingReference.markdown(for: routeDrawing.id))

        ## Stops
        - Coffee in **Valence**
        - Lunch in Avignon, by the Palais des Papes
        - Sunset swim in the *Calanques*

        Flat: https://maps.apple.com/?q=Vieux-Port+Marseille

        > Leave before 8 to beat the traffic on the A7.
        """, sortKey: 1, color: .orange, isPinned: true, createdAt: ago(60 * 24 * 6), modifiedAt: ago(2))

        let hike = Page(id: hikeID, body: """
        # Calanques hike
        Sormiou → Morgiou, about **3 hours** there and back

        \(DrawingReference.markdown(for: hikeDrawing.id))

        - [x] Water, 2 litres each
        - [x] Hiking shoes
        - [ ] Sunscreen and hats
        - [ ] Swimsuits!

        The trails close on hot, windy days. Check before going:
        https://www.calanques-parcnational.fr
        """, sortKey: 2, color: .blue, createdAt: ago(60 * 24 * 4), modifiedAt: ago(26))

        let links = Page(id: linksID, body: """
        # Pasted from the group chat
        Everything everyone sent, in one place.

        https://www.marseille-tourisme.com
        https://www.calanques-parcnational.fr
        [Château d’If boat tickets](https://www.chateau-if.fr)
        [Le Panier street art walk](https://maps.apple.com/?q=Le+Panier+Marseille)

        Flat check-in from 4 pm
        12 Quai du Port, 13002 Marseille
        Door code `4821B`
        Wi-Fi password `soleil-et-mer`

        Dinner Saturday, 8 pm at Chez Mireille, table for 3
        > “Get the panisse and the grilled sardines, trust me” — Léa

        - [ ] Send Léa the parking info
        """, sortKey: 3, color: .purple, createdAt: ago(60 * 24 * 3), modifiedAt: ago(60 * 3))

        let budget = Page(id: budgetID, body: """
        # Trip budget
        Split three ways, settle up on **Sunday**.

        ## On the road
        - Fuel, there and back: **€86**
        - Motorway tolls: **€48**
        - Parking near the port: *€15 a day*

        ## In Marseille
        - Bouillabaisse at the port, *worth it*
        - Navettes from the Four des Navettes
        - Market at Noailles

        > Never skip the panisse. — Claire

        Running total: `€412`
        """, sortKey: 4, color: .green, createdAt: ago(60 * 24 * 2), modifiedAt: ago(60 * 20))

        let playlist = Page(body: """
        # Playlist for the drive
        - Summer songs, windows down
        - French pop for the A7
        - Something calm for the coast road
        """, sortKey: 5, color: .yellow, createdAt: ago(60 * 24 * 7), modifiedAt: ago(60 * 26))

        let postcards = Page(body: """
        # Postcards to send
        - [ ] Grandma
        - [ ] The office
        - [x] Sam and Jo
        """, sortKey: 6, color: .pink, createdAt: ago(60 * 24 * 8), modifiedAt: ago(60 * 24 * 2))

        let words = Page(body: """
        # French for the trip
        - *Une table pour trois, s’il vous plaît*
        - *On peut payer séparément ?*
        - *Où est la plage la plus proche ?*
        """, sortKey: 7, color: .teal, createdAt: ago(60 * 24 * 9), modifiedAt: ago(60 * 24 * 3))

        for page in [trip, hike, links, budget, playlist, postcards, words] {
            try? repository.save(page)
        }
        try? repository.save(routeDrawing)
        try? repository.save(hikeDrawing)

        switch requestedPage {
        case "none": return nil
        case "hike": return hikeID
        case "links": return linksID
        case "budget": return budgetID
        default: return tripID
        }
    }
}
#endif
