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
                    ForEach(calibration.poses, id: \.displayID) { pose in
                        HStack {
                            Text(model.phrases[pose.displayID] ?? Copy.screenWord())
                                .lineLimit(1)
                            Spacer(minLength: 8)
                            Text("\(AngleFormat.signed(pose.yaw)) / \(AngleFormat.signed(pose.pitch))")
                                .font(.system(.caption, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                Button(Copy.clearCalibration(), role: .destructive) {
                    confirmingClear = true
                }
                .buttonStyle(.borderless)
                .font(.callout)
            }

            if !model.accessibilityTrusted {
                Button(Copy.allowAccessibility(), action: model.requestAccessibility)
                    .buttonStyle(.borderless)
                    .font(.callout)
            }

            Divider()
            HStack {
                Text(Copy.language())
                Spacer(minLength: 8)
                Picker(Copy.language(), selection: Binding(
                    get: { model.languagePreference },
                    set: { model.setLanguage($0) }
                )) {
                    ForEach(Copy.Preference.allCases, id: \.self) { preference in
                        Text(preference.title).tag(preference)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .fixedSize()
            }

            Divider()
            Button(Copy.quit()) { NSApp.terminate(nil) }
                .keyboardShortcut("q")
                .buttonStyle(.borderless)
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
