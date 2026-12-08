import SwiftUI

struct CalibrationView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(model.wizardTitle)
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)

            ScreenDiagram(
                screens: model.displays,
                phrases: model.phrases,
                highlight: model.highlightedDisplay,
                captured: Set(model.wizard?.captured.map(\.displayID) ?? []),
                selectable: model.canChooseZero,
                onSelect: model.chooseZero
            )
            .frame(height: 190)

            Text(model.wizard?.instruction ?? "")
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)

            readout

            if let hint = model.wizard?.hint, !hint.isEmpty {
                Text(hint)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if model.showHoldProgress {
                ProgressView(value: model.holdProgress)
                    .accessibilityLabel("停稳进度")
            }

            HStack {
                Button("取消", action: model.cancelWizard)
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button(model.primaryTitle, action: model.primaryAction)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!model.primaryEnabled)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            }
        }
        .padding(20)
        .frame(width: 460, alignment: .leading)
    }

    private var readout: some View {
        HStack(spacing: 12) {
            if model.sample.connected, model.sample.calibrated {
                Text("左右 \(AngleFormat.signed(model.sample.yaw))")
                Text("上下 \(AngleFormat.signed(model.sample.pitch))")
            } else if model.sample.connected {
                Text("已连上耳机")
            } else {
                Text("没有头部数据")
            }
            Spacer()
            Text(stillLabel)
                .foregroundStyle(.secondary)
        }
        .font(.system(.body, design: .monospaced))
        .accessibilityElement(children: .combine)
    }

    private var stillLabel: String {
        guard model.sample.timestamp != nil else { return "等待" }
        return model.sample.rotationSpeed <= HeadTuning.stillSpeed ? "稳定" : "转动中"
    }
}

private struct ScreenDiagram: View {
    var screens: [LayoutScreen]
    var phrases: [UInt32: String]
    var highlight: UInt32?
    var captured: Set<UInt32>
    var selectable: Bool
    var onSelect: (UInt32) -> Void

    var body: some View {
        GeometryReader { geo in
            let placed = Geometry.diagramRects(screens: screens, in: geo.size)
            ZStack(alignment: .topLeading) {
                ForEach(placed) { item in
                    diagramItem(item)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .contain)
    }

    private func diagramItem(_ item: DiagramRect) -> some View {
        let title = phrases[item.id] ?? "屏幕"
        let selected = item.id == highlight
        return RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(selected ? Color.accentColor : Color.primary.opacity(0.08))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Color.primary.opacity(selected ? 0 : 0.18), lineWidth: 1)
            )
            .overlay {
                VStack(spacing: 4) {
                    if captured.contains(item.id) {
                        Image(systemName: "checkmark")
                            .font(.caption.weight(.bold))
                    }
                    Text(title)
                        .font(.caption)
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .minimumScaleFactor(0.6)
                }
                .foregroundStyle(selected ? Color.white : Color.primary)
                .padding(6)
            }
            .frame(width: max(item.rect.width, 1), height: max(item.rect.height, 1))
            .contentShape(Rectangle())
            .offset(x: item.rect.minX, y: item.rect.minY)
            .onTapGesture {
                if selectable { onSelect(item.id) }
            }
            .accessibilityAddTraits(selectable ? .isButton : [])
            .accessibilityLabel(selectable && !selected ? "把\(title)设为正前方" : title)
    }
}
