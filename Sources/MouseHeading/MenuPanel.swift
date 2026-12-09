import AppKit
import SwiftUI

struct MenuPanel: View {
    @ObservedObject var model: AppModel
    @State private var confirmingClear = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(Copy.appName())
                .font(.headline)
            Text(model.status)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if let angles = model.angleText {
                Text(angles)
                    .font(.system(.callout, design: .monospaced))
            }

            Toggle(Copy.hoppingToggle(), isOn: Binding(
                get: { model.hoppingEnabled },
                set: { model.setHopping($0) }
            ))
            .disabled(model.calibration == nil)

            VStack(spacing: 8) {
                Button(Copy.calibrateDisplays(), action: model.beginFullWizard)
                    .frame(maxWidth: .infinity)
                Button(Copy.setFrontZero(), action: model.beginRezero)
                    .frame(maxWidth: .infinity)
                    .disabled(model.calibration == nil || !model.sample.connected)
            }
            .buttonStyle(.bordered)

            if let calibration = model.calibration, !calibration.poses.isEmpty {
                Divider()
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(calibration.poses.filter { pose in model.displays.contains { $0.id == pose.displayID } }, id: \.displayID) { pose in
                        HStack {
                            Text(model.phrases[pose.displayID] ?? Copy.screenWord())
                                .font(.callout)
                                .lineLimit(1)
                            Spacer(minLength: 8)
                            Text("\(AngleFormat.signed(pose.yaw)) / \(AngleFormat.signed(pose.pitch))")
                                .font(.system(.caption, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                Button(Copy.clearCalibration()) {
                    confirmingClear = true
                }
                .buttonStyle(MenuTextButtonStyle(font: .body))
            }

            if !model.accessibilityTrusted {
                Button(Copy.allowAccessibility(), action: model.requestAccessibility)
                    .buttonStyle(MenuTextButtonStyle(font: .body))
            }

            Divider()
            HStack {
                Text(Copy.language())
                Spacer(minLength: 8)
                Menu {
                    ForEach(Copy.Preference.allCases, id: \.self) { preference in
                        Button {
                            model.setLanguage(preference)
                        } label: {
                            if preference == model.languagePreference {
                                Label(preference.title, systemImage: "checkmark")
                            } else {
                                Text(preference.title)
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(model.languagePreference.title)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.blue)
                .fixedSize()
            }

            Divider()
            Button(Copy.quit()) { NSApp.terminate(nil) }
                .keyboardShortcut("q")
                .buttonStyle(MenuTextButtonStyle())
        }
        .padding(14)
        .frame(width: 360, alignment: .leading)
        .onAppear { model.refreshAccessibility() }
        .alert(Copy.clearCalibrationTitle(), isPresented: $confirmingClear) {
            Button(Copy.clear(), role: .destructive, action: model.clearCalibration)
            Button(Copy.cancel(), role: .cancel) {}
        } message: {
            Text(Copy.clearCalibrationMessage())
        }
    }
}

/// 菜单里的文字按钮。可用时用主文字色，深色菜单里就是白字。
private struct MenuTextButtonStyle: ButtonStyle {
    var font: Font = .callout

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(font)
            .foregroundStyle(Color.primary)
            .opacity(configuration.isPressed ? 0.55 : 1)
    }
}
