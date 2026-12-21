import SwiftUI
import HaLowCore

struct SettingsEditor: View {
    @ObservedObject var model: BridgeModel
    let device: MAC
    let interface: String
    @State private var field = Setting.ssid
    @State private var original = ""
    @State private var draft = ""
    @State private var confirming = false
    @State private var working = false
    @State private var result: String?
    @State private var verified = false

    private func reset(_ setting: Setting) {
        field = setting
        original = setting.parse(model.reading(setting.query)) ?? ""
        draft = original
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Edit bridge settings").font(.title2.bold())
            Text("\(device.text)  ·  \(interface)").font(.system(.callout, design: .monospaced))
                .foregroundStyle(.secondary)
            Divider()
            if working {
                ProgressView("Checking the original value, applying and reading back…")
                    .progressViewStyle(.linear)
            } else if let result {
                Label(verified ? "Verified on bridge" : "Change not verified",
                      systemImage: verified ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(verified ? Color.teal : Color.orange).font(.headline)
                Text(result).textSelection(.enabled)
            } else {
                Picker("Setting", selection: Binding(get: { field }, set: reset)) {
                    ForEach(model.editable, id: \.self) { item in Text(item.rawValue).tag(item) }
                }.pickerStyle(.segmented).labelsHidden()
                LabeledContent("Current value", value: field.label(original))
                if field == .ssid {
                    TextField("New network name", text: $draft).textFieldStyle(.roundedBorder)
                    Text("Use 1–32 letters (A–Z, a–z), digits, dots, underscores or hyphens.")
                        .font(.caption).foregroundStyle(field.valid(draft) ? Color.secondary : Color.orange)
                } else {
                    Picker("New value", selection: $draft) {
                        ForEach(field.options, id: \.self) { value in Text(field.label(value)).tag(value) }
                    }
                }
                Label("Experimental legacy commands", systemImage: "exclamationmark.triangle")
                    .font(.headline).foregroundStyle(.orange)
                Text("Use a trusted wired connection. Only this bridge will change. The radio link may drop until both ends have compatible settings. Keep one receiver and one transmitter.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Divider()
            HStack {
                Spacer()
                Button(result == nil ? "Cancel" : "Done") { model.editing = false }
                    .keyboardShortcut(.cancelAction).disabled(working)
                if result == nil && !working {
                    Button("Review Change…") { confirming = true }
                        .buttonStyle(.borderedProminent)
                        .disabled(!field.valid(draft) || original == draft || original.isEmpty || model.isBusy)
                }
            }
        }
        .padding(24).frame(width: 480).fixedSize(horizontal: false, vertical: true)
        .interactiveDismissDisabled(working)
        .onAppear { if let first = model.editable.first { reset(first) } }
        .alert("Apply to \(device.text)?", isPresented: $confirming) {
            Button("Cancel", role: .cancel) {}
            Button("Apply Change", role: .destructive) {
                working = true
                Task {
                    do {
                        try await model.apply(field, old: original, new: draft, device: device, interface: interface)
                        verified = true
                        result = "\(field.rawValue) now reads \(field.label(draft)). Persistence after restart is unverified."
                    } catch { result = error.localizedDescription }
                    working = false
                }
            }
        } message: {
            Text("\(field.rawValue) on \(interface)\n\(field.label(original)) → \(field.label(draft))\n\nThis may disconnect the radio link. There is no automatic rollback.")
        }
    }
}
