// Adapted from Codenotch, Copyright (c) 2026 Vinz, MIT License.
// See ThirdPartyNotices.txt.
import AppKit
import SwiftUI

private struct DockSessionRow: View {
    let target: GaugedockModel.Target
    let selected: Bool
    let subtitle: String
    let pick: () -> Void
    @State private var hovered = false
    @Environment(\.dockTheme) private var theme

    var body: some View {
        Button(action: {}) {
            HStack(spacing: 8) {
                Image(systemName: "checkmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(theme.ink)
                    .opacity(selected ? 1 : 0)
                    .frame(width: 12)
                VStack(alignment: .leading, spacing: 1) {
                    Text(target.name)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(theme.ink.opacity(0.92))
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.system(size: 10.5))
                        .foregroundStyle(theme.ink.opacity(0.45))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                if target.state == .busy {
                    ClaudeSpinnerGlyph(active: true, size: 11)
                }
            }
            .padding(.horizontal, 8)
            .frame(height: DockSessionRows.rowHeight)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(theme.ink.opacity(hovered ? 0.1 : selected ? 0.05 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .highPriorityGesture(TapGesture().onEnded(pick))
        .onHover { hovered = $0 }
        .animation(.easeOut(duration: 0.1), value: hovered)
    }
}

/// Every session, grouped by repository and branch, inside the pill above
/// its row — the arrow's list, grown upward like the slash commands.
struct DockSessionRows: View {
    @ObservedObject var model: GaugedockModel
    @Environment(\.dockTheme) private var theme

    static let rowHeight: CGFloat = 36
    static let headerHeight: CGFloat = 20

    /// What the list adds to the pill's height, up to the room there is;
    /// past that it scrolls.
    static func height(groups: [(title: String, targets: [GaugedockModel.Target])]) -> CGFloat {
        let rows = groups.reduce(0) { $0 + $1.targets.count }
        let natural = CGFloat(groups.count) * headerHeight + CGFloat(rows) * rowHeight + DockSlashRows.inset + 4
        return min(natural, GaugedockController.roomAbove - 6)
    }

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(model.groups, id: \.title) { group in
                    Text(group.title)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(theme.ink.opacity(0.4))
                        .lineLimit(1)
                        .padding(.horizontal, 10)
                        .frame(height: Self.headerHeight, alignment: .bottomLeading)
                    ForEach(group.targets) { target in
                        DockSessionRow(target: target, selected: target.id == model.selected?.id,
                                       subtitle: model.subtitle(for: target)) {
                            model.pick(target.id)
                        }
                    }
                }
            }
        }
        .scrollIndicators(.never)
    }
}
