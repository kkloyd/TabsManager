enum AppSection: String, CaseIterable, Identifiable {
    case active
    case archived

    var id: Self { self }

    var title: String {
        switch self {
        case .active: "Open Tabs"
        case .archived: "Tab Shelf"
        }
    }

    var systemImage: String {
        switch self {
        case .active: "rectangle.stack"
        case .archived: "archivebox"
        }
    }
}
