import SwiftUI

extension WebUntisChangeKind {
    var tint: Color {
        switch self {
        case .cancelled: return .red
        case .substitution: return .blue
        case .roomChange: return .orange
        case .teacherChange: return .indigo
        case .shift: return .purple
        case .added: return .green
        case .exam: return .pink
        case .other: return .secondary
        }
    }
}

extension WebUntisConnectionStatus {
    var tint: Color {
        switch self {
        case .notConfigured: return .secondary
        case .ready: return .green
        case .syncing: return .indigo
        case .failed: return .red
        }
    }
}

/// Kompakte Zeile für eine Vertretung – im Dashboard und in der Übersicht.
struct WebUntisChangeLine: View {
    var change: WebUntisChange
    var compact = false

    var body: some View {
        HStack(alignment: .top, spacing: SWSpacing.xs) {
            Image(systemName: change.kind.symbol)
                .font(.system(size: compact ? 10 : 11, weight: .semibold))
                .foregroundStyle(change.kind.tint)
                .frame(width: compact ? 14 : 18, height: compact ? 14 : 18)
                .background(change.kind.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 4, style: .continuous))

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text(change.headline)
                        .font(compact ? SWFont.caption : SWFont.bodyStrong)
                        .lineLimit(compact ? 1 : 2)
                    if change.isNew {
                        SWBadge(text: "Neu", tint: .pink, filled: true)
                    }
                }
                let detail = change.detail
                if !detail.isEmpty {
                    Text(detail)
                        .font(SWFont.tiny)
                        .foregroundStyle(.secondary)
                        .lineLimit(compact ? 1 : 2)
                }
            }
            Spacer(minLength: 4)
            Text(compact ? DateKit.time(change.startMinutes) : change.timeRange)
                .font(SWFont.monoSmall)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }
}
