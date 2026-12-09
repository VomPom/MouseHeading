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
                redo: model.redoIDs,
                onSelect: model.pickDiagram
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
                    .accessibilityLabel(Copy.holdProgress())
            }

            HStack {
                Button(Copy.cancel(), action: model.cancelWizard)
                    .keyboardShortcut(.cancelAction)
                if model.canRedo {
                    Button(Copy.redoPrevious(), action: model.redoPrevious)
                }
                Spacer()
                if model.showsVerifySave {
                    Button(Copy.saveCalibration(), action: model.saveVerified)
                }
                Button(model.primaryTitle, action: model.primaryAction)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!model.primaryEnabled)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            }
        }
        .padding(20)
        .frame(width: 520, alignment: .leading)
    }

    private var readout: some View {
        HStack(spacing: 12) {
            if model.sample.connected, model.sample.calibrated {
                Text(Copy.yaw(AngleFormat.signed(model.sample.yaw)))
                Text(Copy.pitch(AngleFormat.signed(model.sample.pitch)))
            } else if model.sample.connected {
                Text(Copy.headphonesConnected())
            } else {
                Text(Copy.noHeadData())
            }
            Spacer()
            Text(stillLabel)
                .foregroundStyle(.secondary)
        }
        .font(.system(.body, design: .monospaced))
        .accessibilityElement(children: .combine)
    }

    private var stillLabel: String {
        guard model.sample.timestamp != nil else { return Copy.waiting() }
        return model.sample.rotationSpeed <= HeadTuning.stillSpeed ? Copy.steady() : Copy.turning()
    }
}

struct CrosshairView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(.regularMaterial)
                    .frame(width: 120, height: 120)
                Circle()
                    .stroke(Color.primary.opacity(0.28), lineWidth: 8)
                    .frame(width: 96, height: 96)
                Circle()
                    .trim(from: 0, to: model.holdProgress)
                    .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 96, height: 96)
                Circle()
                    .fill(Color.accentColor)
                    .frame(width: 8, height: 8)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Copy.holdProgress())
            .accessibilityValue("\(Int(model.holdProgress * 100))%")

            Text(model.crosshairTitle)
                .font(.caption.weight(.medium))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(.regularMaterial, in: Capsule())

            Button(Copy.record(), action: model.primaryAction)
                .disabled(!model.primaryEnabled)
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
        }
        .padding(12)
        .frame(width: 200, height: 248)
        .background {
            Button(Copy.cancel(), action: model.cancelWizard)
                .keyboardShortcut(.cancelAction)
                .opacity(0)
                .frame(width: 1, height: 1)
                .accessibilityHidden(true)
        }
    }
}

private struct ScreenDiagram: View {
    var screens: [LayoutScreen]
    var phrases: [UInt32: String]
    var highlight: UInt32?
    var captured: Set<UInt32>
    var selectable: Bool
    var redo: Set<UInt32>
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
        let title = phrases[item.id] ?? Copy.screenWord()
        let selected = item.id == highlight
        let canRedo = redo.contains(item.id)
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
                if selectable || canRedo { onSelect(item.id) }
            }
            .accessibilityAddTraits((selectable || canRedo) ? .isButton : [])
            .accessibilityLabel(diagramLabel(title: title, selected: selected, canRedo: canRedo))
    }

    private func diagramLabel(title: String, selected: Bool, canRedo: Bool) -> String {
        if selectable, !selected { return Copy.setAsFront(title) }
        if canRedo, !selected { return Copy.redoDisplay(title) }
        return title
    }
}
