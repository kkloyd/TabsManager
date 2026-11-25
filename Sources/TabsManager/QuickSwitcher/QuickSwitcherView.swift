import SwiftUI
import TabsManagerCore

struct QuickSwitcherView: View {
    @Bindable var state: QuickSwitcherState
    let model: AppModel
    /// Same as pressing Return.
    let activate: () -> Void
    @FocusState private var isQueryFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            searchRow
            Divider()
            resultList
            Divider()
            footer
        }
        .frame(width: QuickSwitcherController.size.width, height: QuickSwitcherController.size.height)
        .background(.regularMaterial)
        .ignoresSafeArea()
        .task {
            await Task.yield()
            isQueryFocused = true
        }
        .onChange(of: model.openTabs) { state.reload() }
        .onChange(of: model.archivedTabs) { state.reload() }
    }

    private var searchRow: some View {
        HStack(spacing: Design.standardSpacing) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField(state.mode == .open ? "Search open tabs…" : "Search shelf…", text: $state.query)
                .textFieldStyle(.plain)
                .font(.title2)
                .focused($isQueryFocused)
            Button(state.mode == .open ? "Open Tabs ⇥" : "Tab Shelf ⇥", action: state.toggleMode)
                .help("Switch between open tabs and the shelf (Tab)")
        }
        .padding(Design.standardSpacing)
    }

    @ViewBuilder
    private var resultList: some View {
        if state.results.isEmpty {
            ContentUnavailableView(
                state.query.isEmpty ? "Nothing here yet" : "No matching tabs",
                systemImage: "magnifyingglass"
            )
            .frame(maxHeight: .infinity)
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(state.results) { item in
                            row(item).id(item.id)
                        }
                    }
                    .padding(Design.compactSpacing)
                }
                .onChange(of: state.selectedID) {
                    if let id = state.selectedID { proxy.scrollTo(id) }
                }
            }
        }
    }

    private func row(_ item: QuickSwitcherItem) -> some View {
        let isSelected = item.id == state.selectedID
        return HStack(spacing: Design.standardSpacing) {
            Text(item.browser.displayName)
                .font(.callout)
                .lineLimit(1)
                .frame(width: 110, alignment: .leading)
                .opacity(0.7)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.displayTitle).lineLimit(1)
                Text(item.url.absoluteString)
                    .font(.callout)
                    .lineLimit(1)
                    .opacity(0.7)
            }
            Spacer()
            if item.isActive {
                Image(systemName: "circle.fill")
                    .font(.caption2)
                    .foregroundStyle(.green)
                    .accessibilityLabel("Active Tab")
            }
        }
        .padding(.horizontal, Design.compactSpacing)
        .padding(.vertical, 5)
        .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
        .background(isSelected ? Color.accentColor : Color.clear, in: .rect(cornerRadius: 6))
        .contentShape(.rect)
        .onTapGesture { state.selectedID = item.id }
        .simultaneousGesture(TapGesture(count: 2).onEnded {
            state.selectedID = item.id
            activate()
        })
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var footer: some View {
        HStack {
            Text(state.mode == .open
                ? "↩ Show   ⌘↩ Save   ⌥↩ Hibernate   ⇧⌘C Copy URL   ⇥ Shelf   esc Close"
                : "↩ Restore   ⌘↩ Open & Remove   ⇧⌘C Copy URL   ⇥ Open Tabs   esc Close")
                .foregroundStyle(.secondary)
            Spacer()
            if let flash = state.flash {
                Text(flash).bold()
            }
        }
        .font(.callout)
        .padding(.horizontal, Design.standardSpacing)
        .padding(.vertical, Design.compactSpacing)
    }
}
