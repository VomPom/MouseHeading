import AppKit
import SwiftUI

struct MenuPanel: View {
    @ObservedObject var model: AppModel
    @State private var confirmingClear = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("转头跳屏")
                .font(.headline)
            Text(model.status)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if let angles = model.angleText {
                Text(angles)
                    .font(.system(.callout, design: .monospaced))
            }

            Toggle("转头时跳转光标", isOn: Binding(
                get: { model.hoppingEnabled },
                set: { model.setHopping($0) }
            ))
            .disabled(model.calibration == nil)

            VStack(spacing: 8) {
                Button("校准各块屏幕…", action: model.beginFullWizard)
                    .frame(maxWidth: .infinity)
                Button("对正前方定零点", action: model.beginRezero)
                    .frame(maxWidth: .infinity)
                    .disabled(model.calibration == nil || !model.sample.connected)
            }
            .buttonStyle(.bordered)

            if let calibration = model.calibration, !calibration.poses.isEmpty {
                Divider()
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(calibration.poses, id: \.displayID) { pose in
                        HStack {
                            Text(model.phrases[pose.displayID] ?? "屏幕")
                                .lineLimit(1)
                            Spacer(minLength: 8)
                            Text("\(AngleFormat.signed(pose.yaw)) / \(AngleFormat.signed(pose.pitch))")
                                .font(.system(.caption, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                Button("清除校准", role: .destructive) {
                    confirmingClear = true
                }
                .buttonStyle(.borderless)
                .font(.callout)
            }

            if !model.accessibilityTrusted {
                Button("允许辅助功能…", action: model.requestAccessibility)
                    .buttonStyle(.borderless)
                    .font(.callout)
            }

            Divider()
            Button("退出") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
                .buttonStyle(.borderless)
        }
        .padding(14)
        .frame(width: 300, alignment: .leading)
        .onAppear { model.refreshAccessibility() }
        .alert("清除校准？", isPresented: $confirmingClear) {
            Button("清除", role: .destructive, action: model.clearCalibration)
            Button("取消", role: .cancel) {}
        } message: {
            Text("各块屏幕的角度都会删掉，下次要重新逐块校准。")
        }
    }
}
