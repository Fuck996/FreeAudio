import SwiftUI

/// Apps playing audio, each with its own level (0–200%), mute and output.
struct AppListSection: View {
    @ObservedObject private var appAudio = AppAudioService.shared
    @ObservedObject private var taps = TapService.shared
    @ObservedObject private var settings = SettingsService.shared
    @ObservedObject private var devices = DeviceService.shared
    @State private var showHidden = false

    var body: some View {
        let hiddenIDs = settings.hiddenApps
        let shownApps = appAudio.apps.filter { !hiddenIDs.contains($0.id) }
        let hiddenApps = appAudio.apps.filter { hiddenIDs.contains($0.id) }
        VStack(alignment: .leading, spacing: 0) {
            Text(L("Uygulamalar", "Apps", "应用程序"))
                .font(.caption2)
                .fontWeight(.semibold)
                .foregroundColor(.secondary)
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .padding(.bottom, 2)

            if taps.state == .needsPermission {
                NoticeRow(
                    icon: "lock.fill", color: .orange,
                    text: L("Uygulama ses düzeyleri için Sistem Sesi Kaydı izni gerekli.",
                            "Per-app volume needs System Audio Recording permission.", "调节单个应用音量需要系统音频录制权限。"),
                    buttonTitle: L("Ayarları Aç", "Open Settings", "打开设置")
                ) { PermissionService.shared.openSystemSettings() }
            } else if taps.state == .stuck {
                NoticeRow(
                    icon: "exclamationmark.triangle.fill", color: .orange,
                    text: L("Ses motoru yanıt vermiyor. Başka bir ses uygulaması çakışıyor olabilir.",
                            "The audio engine isn't responding. Another audio app may be interfering.", "音频引擎无响应，可能与其他音频应用冲突。"),
                    buttonTitle: L("Yeniden Başlat", "Restart", "重启")
                ) { TapService.shared.restartAll() }
            }

            if !taps.conflictingApps.isEmpty, !taps.activeKeys.isEmpty {
                NoticeRow(
                    icon: "exclamationmark.triangle.fill", color: .yellow,
                    text: L("\(taps.conflictingApps.joined(separator: ", ")) çalışıyor; uygulama ses düzeyleriyle çakışabilir.",
                            "\(taps.conflictingApps.joined(separator: ", ")) is running and may interfere with per-app volume.", "\(taps.conflictingApps.joined(separator: ", ")) 正在运行，可能干扰应用音量调节。"),
                    buttonTitle: L("Yeniden Başlat", "Restart", "重启")
                ) { TapService.shared.restartAll() }
            }

            if appAudio.apps.isEmpty {
                Text(L("Ses çalabilecek açık uygulama yok", "No open apps that play sound", "没有可播放声音的已打开应用"))
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
            } else {
                ForEach(shownApps) { app in
                    row(for: app, isHidden: false)
                }
                if shownApps.isEmpty {
                    Text(L("Tüm açık uygulamalar gizli", "All open apps are hidden", "所有已打开应用均已隐藏"))
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                }
            }

            // Hidden apps: collapsed by default, with full controls when expanded.
            if !hiddenApps.isEmpty {
                HiddenAppsRow(count: hiddenApps.count, isExpanded: $showHidden)
                if showHidden {
                    VStack(spacing: 0) {
                        ForEach(hiddenApps) { app in
                            row(for: app, isHidden: true)
                        }
                    }
                    .transition(Disclosure.content)
                }
            }
        }
    }

    /// Rows get plain values (no observed objects), so a slider tick re-renders only its own row.
    private func row(for app: AudioApp, isHidden: Bool) -> AppVolumeRow {
        let setting = settings.appSetting(for: app.id)
        return AppVolumeRow(app: app, setting: setting,
                            routedOutput: RoutedOutput(setting: setting, devices: devices.outputDevices),
                            isHidden: isHidden)
    }
}

/// What an app row shows about the output chosen for the app.
struct RoutedOutput: Equatable, Sendable {
    let name: String
    let symbolName: String
    let isConnected: Bool

    init?(setting: AppSetting, devices: [AudioDevice]) {
        guard let uid = setting.outputDeviceUID else { return nil }
        let device = devices.first { $0.uid == uid }
        name = device?.name ?? setting.outputDeviceName ?? uid
        symbolName = device?.symbolName ?? "speaker.slash"
        isConnected = device != nil
    }
}

/// "Hidden apps (N)": expands to the apps hidden from the list.
struct HiddenAppsRow: View {
    let count: Int
    @Binding var isExpanded: Bool
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "eye.slash")
                .font(.caption)
                .foregroundColor(.secondary)
                .frame(width: 20)
                .accessibilityHidden(true)
            Text(L("Gizli uygulamalar (\(count))", "Hidden apps (\(count))", "隐藏的应用（\(count)）"))
                .font(.caption)
                .foregroundColor(.secondary)
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundColor(.secondary)
                .rotationEffect(.degrees(isExpanded ? 90 : 0))
                .animation(Disclosure.chevron, value: isExpanded)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(Color.primary.opacity(isHovered ? 0.06 : 0))
        .contentShape(Rectangle())
        .onTapGesture {
            isExpanded.toggle()
        }
        .onHover { isHovered = $0 }
        .help(L("Gizlediğiniz uygulamalar; ayarları uygulanmaya devam eder", "Apps you've hidden; their settings still apply", "已隐藏的应用，其设置仍然生效"))
        .accessibilityLabel(L("Gizli uygulamalar, \(count)", "Hidden apps, \(count)", "隐藏的应用，\(count) 个"))
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - NoticeRow

/// A tinted message with one action (permission, engine problems).
struct NoticeRow: View {
    let icon: String
    let color: Color
    let text: String
    let buttonTitle: String
    let action: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .foregroundColor(color)
                .frame(width: 16)
                .accessibilityHidden(true)
            Text(text)
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button(buttonTitle, action: action)
                .buttonStyle(.borderless)
                .font(.caption)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(color.opacity(0.08))
        .cornerRadius(6)
        .padding(.horizontal, 8)
        .padding(.vertical, 2)
    }
}

// MARK: - AppVolumeRow

struct AppVolumeRow: View, Equatable {
    let app: AudioApp
    let setting: AppSetting
    let routedOutput: RoutedOutput?
    let isHidden: Bool
    /// Level in percent, 0–200 (100 = unchanged, in the middle of the slider).
    @State private var localLevel: Double = 100
    @State private var isDragging = false
    @State private var isHovered = false
    @State private var isExpanded = false
    @State private var valueHighlighted = false
    @State private var highlightTask: Task<Void, Never>?

    /// SwiftUI skips `body` when the row's data is unchanged (`@State` isn't compared).
    nonisolated static func == (lhs: AppVolumeRow, rhs: AppVolumeRow) -> Bool {
        lhs.app == rhs.app && lhs.setting == rhs.setting && lhs.routedOutput == rhs.routedOutput && lhs.isHidden == rhs.isHidden
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                HStack(spacing: 6) {
                    Image(nsImage: AppAudioService.shared.icon(for: app))
                        .resizable()
                        .frame(width: 20, height: 20)
                        .opacity(app.isPlaying ? 1 : 0.55)
                        .accessibilityHidden(true)
                    Text(app.name)
                        .font(.body)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if app.isPlaying {
                        Image(systemName: "waveform")
                            .font(.caption2)
                            .foregroundColor(.accentColor)
                            .help(L("Ses çalıyor", "Playing audio", "正在播放音频"))
                            .accessibilityLabel(L("Ses çalıyor", "Playing audio", "正在播放音频"))
                    }
                    if let routedOutput {
                        let name = routedOutput.name
                        Image(systemName: routedOutput.symbolName)
                            .font(.caption2)
                            .foregroundColor(routedOutput.isConnected ? .blue : .secondary)
                            .help(routedOutput.isConnected ? L("Çıkış: \(name)", "Output: \(name)", "输出：\(name)")
                                                           : L("Çıkış: \(name) (bağlı değil, sistem varsayılanı kullanılıyor)", "Output: \(name) (not connected, using the system default)", "输出：\(name)（未连接，使用系统默认设备）"))
                            .accessibilityLabel(L("Çıkış: \(name)", "Output: \(name)", "输出：\(name)"))
                    }
                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    isExpanded.toggle()
                }
                .help(L("Ayrıntılar için tıklayın", "Click for details", "点击查看详情"))

                // Hide/Show and Reset appear while the pointer is over the row.
                if isHovered {
                    AppRowActions(app: app, isDefault: setting.isDefault, isHidden: isHidden)
                        .transition(.opacity)
                }

                Button {
                    SettingsService.shared.updateAppSetting(app.id, name: app.name) { $0.muted.toggle() }
                } label: {
                    Image(systemName: setting.muted ? "speaker.slash.fill" : "speaker.fill")
                        .font(.caption)
                        .foregroundColor(setting.muted ? .red : .secondary)
                        .frame(width: 16)
                }
                .buttonStyle(.plain)
                .help(setting.muted ? L("\(app.name) sesini aç", "Unmute \(app.name)", "取消 \(app.name) 静音") : L("\(app.name) sesini kapat", "Mute \(app.name)", "将 \(app.name) 静音"))
                .accessibilityLabel(setting.muted ? L("Sesi aç", "Unmute", "取消静音") : L("Sesi kapat", "Mute", "静音"))

                VolumeSlider(percent: $localLevel, range: 0...VolumeCurve.maxAppPercent, neutralValue: 100) { editing in
                    isDragging = editing
                    if !editing {
                        commit(localLevel)
                        withAnimation(.easeOut(duration: 0.3)) { valueHighlighted = true }
                        highlightTask?.cancel()
                        highlightTask = Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 400_000_000)
                            withAnimation(.easeOut(duration: 0.3)) { valueHighlighted = false }
                        }
                    }
                }
                .controlSize(.small)
                .frame(width: 112)
                .opacity(setting.muted ? 0.5 : 1)
                .onChange(of: localLevel) { _, newValue in
                    // Drags, arrow keys and VoiceOver all land here. Syncing from the model sets
                    // its own value, which is no change.
                    if abs(newValue - setting.level) >= 0.05 { commit(newValue) }
                }
                .accessibilityLabel(L("\(app.name) ses düzeyi", "\(app.name) volume", "\(app.name) 音量"))
                .accessibilityValue("\(Int(localLevel.rounded()))%")
                .help(L("\(app.name) ses düzeyi: %100 değişmeden, %200'e kadar yükseltir",
                        "\(app.name) volume: 100% is unchanged, up to 200% boosts it", "\(app.name) 音量：100% 保持原音量，最高可增强至 200%"))

                Text("\(Int(localLevel.rounded()))%")
                    .font(.caption)
                    .foregroundColor(valueHighlighted ? .accentColor : .secondary)
                    .frame(width: 36, alignment: .trailing)
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(Color.primary.opacity(isHovered ? 0.06 : 0))
            .onHover { hovering in
                withAnimation(.easeInOut(duration: 0.12)) { isHovered = hovering }
            }

            if isExpanded {
                AppDetailView(app: app, setting: setting)
                    .transition(Disclosure.content)
            }
        }
        .onAppear { localLevel = setting.level }
        .onChange(of: setting.level) { _, newValue in
            if !isDragging, abs(newValue - localLevel) >= 0.5 { localLevel = newValue }
        }
        .contextMenu {
            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(app.bundleID ?? app.name, forType: .string)
            } label: {
                Label(L("Paket kimliğini kopyala", "Copy Bundle ID", "复制应用标识符"), systemImage: "doc.on.doc")
            }
            Button {
                SettingsService.shared.resetAppSetting(app.id)
            } label: {
                Label(L("Varsayılana döndür", "Reset to Default", "恢复默认设置"), systemImage: "arrow.counterclockwise")
            }
            .disabled(setting.isDefault)
            Divider()
            if isHidden {
                Button {
                    SettingsService.shared.setHidden(false, app: app.id)
                } label: {
                    Label(L("Göster", "Show", "显示"), systemImage: "eye")
                }
            } else {
                Button {
                    SettingsService.shared.setHidden(true, app: app.id)
                } label: {
                    Label(L("Gizle", "Hide", "隐藏"), systemImage: "eye.slash")
                }
            }
        }
    }

    private func commit(_ value: Double) {
        SettingsService.shared.updateAppSetting(app.id, name: app.name) { setting in
            setting.level = value
            // Moving the slider unmutes, like the system volume.
            if setting.muted, value > 0 { setting.muted = false }
        }
    }
}

// MARK: - AppRowActions

/// Small icon buttons shown on a hovered app row: Hide (or Show for a hidden app) and, when the app
/// has non-default settings, Reset.
struct AppRowActions: View {
    let app: AudioApp
    let isDefault: Bool
    let isHidden: Bool

    var body: some View {
        HStack(spacing: 4) {
            if !isDefault {
                RowIconButton(systemName: "arrow.counterclockwise",
                              help: L("Varsayılana döndür (%100, sessiz değil, sistem çıkışı)", "Reset to default (100%, unmuted, system output)", "恢复默认设置（100%，取消静音，系统默认输出）")) {
                    SettingsService.shared.resetAppSetting(app.id)
                }
            }
            RowIconButton(systemName: isHidden ? "eye" : "eye.slash",
                          help: isHidden ? L("Listede göster", "Show in the list", "在列表中显示")
                                         : L("Listeden gizle (ayarları uygulanmaya devam eder)", "Hide from the list (its settings still apply)", "从列表中隐藏（设置仍然生效）")) {
                SettingsService.shared.setHidden(!isHidden, app: app.id)
            }
        }
    }
}

/// A small borderless icon button that highlights on hover.
struct RowIconButton: View {
    let systemName: String
    let help: String
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(isHovered ? .primary : .secondary)
                .frame(width: 18, height: 18)
                .background(RoundedRectangle(cornerRadius: 4).fill(Color.primary.opacity(isHovered ? 0.1 : 0)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(help)
        .accessibilityLabel(help)
    }
}

// MARK: - AppDetailView

/// Expanded panel under an app row: output device, engine status and reset.
struct AppDetailView: View {
    let app: AudioApp
    let setting: AppSetting
    @ObservedObject private var taps = TapService.shared
    @ObservedObject private var devices = DeviceService.shared

    private var routedDeviceMissing: Bool {
        guard let uid = setting.outputDeviceUID else { return false }
        return !devices.outputDevices.contains { $0.uid == uid }
    }

    private var status: (text: String, color: Color) {
        if taps.failedKeys.contains(app.id) {
            return (L("Ses yakalanamadı; birazdan yeniden denenecek", "Couldn't capture audio; will retry shortly", "无法捕获音频，稍后重试"), .orange)
        }
        if setting.isDefault {
            return (L("Varsayılan: FreeAudio bu uygulamaya dokunmuyor", "Default: FreeAudio leaves this app alone", "默认：FreeAudio 不处理此应用的音频"), .secondary)
        }
        if routedDeviceMissing {
            let name = setting.outputDeviceName ?? L("Seçilen aygıt", "The chosen device", "所选设备")
            return (L("\(name) bağlı değil; sistem varsayılanından çalıyor", "\(name) isn't connected; playing on the system default", "\(name) 未连接，正在使用系统默认输出"), .orange)
        }
        if taps.activeKeys.contains(app.id) {
            return (setting.muted ? L("Sessize alındı", "Muted", "已静音") : L("Ses FreeAudio üzerinden ayarlanıyor", "Volume is controlled by FreeAudio", "音量由 FreeAudio 控制"), .green)
        }
        return (L("Bekliyor", "Waiting", "等待中"), .secondary)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(L("Çıkış", "Output", "输出"))
                    .font(.caption)
                Spacer(minLength: 8)
                Picker("", selection: Binding<String>(
                    get: { setting.outputDeviceUID ?? "" },
                    set: { uid in
                        let name = devices.outputDevices.first { $0.uid == uid }?.name
                        SettingsService.shared.updateAppSetting(app.id, name: app.name) { setting in
                            setting.outputDeviceUID = uid.isEmpty ? nil : uid
                            setting.outputDeviceName = uid.isEmpty ? nil : name
                        }
                    }
                )) {
                    Text(L("Sistem varsayılanı", "System default", "系统默认")).tag("")
                    Divider()
                    ForEach(devices.outputDevices) { device in
                        Text(device.name).tag(device.uid)
                    }
                    if routedDeviceMissing, let uid = setting.outputDeviceUID {
                        Text(L("\(setting.outputDeviceName ?? uid) (bağlı değil)", "\(setting.outputDeviceName ?? uid) (not connected)", "\(setting.outputDeviceName ?? uid)（未连接）")).tag(uid)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .controlSize(.small)
                .fixedSize()
                .help(L("Bu uygulamanın sesini başka bir çıkışa gönderin; aygıt bağlı değilken sistem varsayılanı kullanılır",
                        "Send this app's audio to another output; while that device isn't connected the system default is used", "将此应用的音频发送至其他输出设备；设备未连接时使用系统默认输出"))
            }

            HStack(spacing: 4) {
                Circle()
                    .fill(status.color)
                    .frame(width: 5, height: 5)
                    .accessibilityHidden(true)
                Text(status.text)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .lineLimit(2)
                Spacer(minLength: 4)
                Button(L("Sıfırla", "Reset", "重置")) {
                    SettingsService.shared.resetAppSetting(app.id)
                }
                .buttonStyle(.borderless)
                .font(.caption)
                .disabled(setting.isDefault)
                .help(L("Ses düzeyini, sessizi ve çıkışı varsayılana döndür", "Reset volume, mute and output to default", "将音量、静音状态和输出恢复为默认设置"))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.4))
        .cornerRadius(6)
        .padding(.leading, 32)
        .padding(.trailing, 8)
        .padding(.bottom, 4)
    }
}
