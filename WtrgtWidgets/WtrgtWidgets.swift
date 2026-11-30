import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit
import WtrgtKit

@main
struct WtrgtWidgets: WidgetBundle {
    var body: some Widget {
        StartCaptureControl()
        ProcessingLiveActivityWidget()
    }
}

struct StartCaptureControl: ControlWidget {
    static let kind = "com.willcraig.wtrgt.start-capture"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: StartCaptureIntent()) {
                Label("Scan", systemImage: "text.viewfinder")
            }
        }
        .displayName("Start capture")
        .description("Open wtrgt and point the camera at a document.")
    }
}

struct ProcessingLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ProcessingActivityAttributes.self) { context in
            VStack(alignment: .leading, spacing: 6) {
                Text("wtrgt")
                    .font(.caption.weight(.semibold))
                Text(context.attributes.title)
                    .font(.headline)
                    .lineLimit(1)
                ProgressView(value: context.state.fraction)
                Text(context.state.statusLine)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding()
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text("wtrgt")
                        .font(.caption.weight(.semibold))
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(context.state.statusLine)
                        .font(.caption)
                        .lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    ProgressView(value: context.state.fraction)
                }
            } compactLeading: {
                Image(systemName: "text.viewfinder")
            } compactTrailing: {
                Text(liveActivityPercent(context.state.fraction))
                    .font(.caption.monospacedDigit())
            } minimal: {
                Image(systemName: "text.viewfinder")
            }
        }
    }
}

private func liveActivityPercent(_ fraction: Double) -> String {
    let value = Int((min(1, max(0, fraction)) * 100).rounded())
    return "\(value)%"
}
