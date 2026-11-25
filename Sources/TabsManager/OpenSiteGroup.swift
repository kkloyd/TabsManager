import TabsManagerCore

enum OpenGrouping: String, CaseIterable, Identifiable {
    case window
    case website

    var id: Self { self }

    var title: String {
        switch self {
        case .window: "Window"
        case .website: "Website"
        }
    }
}

struct OpenSiteGroup: Identifiable, Equatable {
    let host: String
    let tabs: [OpenTab]

    var id: String { "site-\(host)" }
}
