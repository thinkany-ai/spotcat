import AppKit
import ServiceManagement
import SwiftUI

// MARK: - 通用

struct GeneralSettingsView: View {
    @ObservedObject var store: SettingsStore
    let recorder: ShortcutRecorderModel

    var body: some View {
        Form {
            Section(L10n.t("settings.section.appearance")) {
                Picker(L10n.t("settings.appearance"), selection: $store.appearance) {
                    Text(L10n.t("settings.followSystem")).tag(SettingsStore.followSystem)
                    Text(L10n.t("settings.appearance.light")).tag("light")
                    Text(L10n.t("settings.appearance.dark")).tag("dark")
                }
                .pickerStyle(.segmented)

                Picker(L10n.t("settings.language"), selection: $store.language) {
                    Text(L10n.t("settings.followSystem")).tag(SettingsStore.followSystem)
                    Text(verbatim: "简体中文").tag("zh-Hans")
                    Text(verbatim: "English").tag("en")
                }
            }

            Section(L10n.t("settings.section.startup")) {
                Toggle(L10n.t("settings.launchAtLogin"), isOn: Binding(
                    get: { store.launchAtLogin },
                    set: { store.setLaunchAtLogin($0) }
                ))

                if store.launchAtLoginStatus == .requiresApproval {
                    HStack {
                        Text(L10n.t("settings.requiresApproval"))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(L10n.t("settings.openSystemSettings")) {
                            SMAppService.openSystemSettingsLoginItems()
                        }
                    }
                }

                if let error = store.launchAtLoginError {
                    Text(error).font(.callout).foregroundStyle(.red)
                }

                LabeledContent(L10n.t("settings.shortcut.open")) {
                    HStack(spacing: 6) {
                        if !store.isAutomaticShortcut {
                            Button {
                                store.useAutomaticShortcut()
                            } label: {
                                Image(systemName: "arrow.counterclockwise")
                            }
                            .buttonStyle(.borderless)
                            .help(L10n.t("settings.shortcut.reset", Shortcut.default.displayString))
                        }
                        ShortcutRecorder(store: store, model: recorder)
                    }
                }

                if let error = store.shortcutError {
                    Text(error).font(.callout).foregroundStyle(.red)
                } else if store.isAutomaticShortcut, let owner = store.defaultShortcutOwner {
                    HStack {
                        Text(L10n.t("settings.shortcut.defaultTaken", Shortcut.default.displayString, owner.name, store.shortcut.displayString))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Spacer()
                        if owner != .spotcat {
                            Button(L10n.t("settings.shortcut.useDefault", Shortcut.default.displayString)) {
                                (NSApp.delegate as? AppDelegate)?.showDefaultShortcutPrompt(owner: owner, allowSuppress: false)
                            }
                        }
                    }
                }
            }

            Section {
                Toggle(L10n.t("settings.results.recents"), isOn: $store.showRecents)
                Toggle(L10n.t("settings.results.suggestions"), isOn: $store.showSuggestions)
                LabeledContent {
                    Button(L10n.t("settings.results.clear"), action: store.clearUsageHistory)
                } label: {
                    Text(L10n.t("settings.results.history"))
                    Text(L10n.t("settings.results.historyHelp"))
                }
            } header: {
                Text(L10n.t("settings.results"))
            }

            if store.showSuggestions {
                SuggestionsSettingsSection(store: store, manager: .shared)
            }

            Section(L10n.t("settings.window")) {
                Toggle(isOn: $store.keepOpen) {
                    Text(L10n.t("settings.keepOpen"))
                    Text(L10n.t("settings.keepOpen.help"))
                }
                LabeledContent {
                    Button(L10n.t("settings.reset")) {
                        NSApp.sendAction(#selector(AppDelegate.resetPosition), to: nil, from: nil)
                    }
                } label: {
                    Text(L10n.t("settings.resetPosition"))
                    Text(L10n.t("settings.resetPosition.help"))
                }
            }
        }
        .formStyle(.grouped)
    }
}

/// 「匹配推荐」里显示哪些条目、按什么顺序
private struct SuggestionsSettingsSection: View {
    @ObservedObject var store: SettingsStore
    @ObservedObject var manager: ExtensionManager

    private struct Entry: Identifiable {
        let id: String
        let title: String
        let subtitle: String?
        let icon: NSImage
    }

    /// 当前可能出现在匹配推荐里的条目（内置扩展或功能已停用的不列出）
    private var entries: [Entry] {
        var all: [Entry] = []
        let enabled = Set(BuiltinExtensions.enabled.map(\.id))
        if enabled.contains("builtin.chat") {
            all.append(Entry(id: SuggestionKey.chat, title: L10n.t("chat.itemTitle"), subtitle: nil,
                             icon: ExtensionIcon.symbolTile("bubble.left.and.bubble.right.fill", color: Theme.accentNSColor)))
        }
        if enabled.contains("builtin.quicklinks"), let engine = store.searchEngine {
            all.append(Entry(id: SuggestionKey.webSearch, title: L10n.t("web.searchWith", engine.name), subtitle: nil,
                             icon: ExtensionIcon.symbolTile("globe", color: .systemTeal)))
        }
        if enabled.contains("builtin.files") {
            let icon = BuiltinCommand.searchFiles.icon
            all.append(Entry(id: SuggestionKey.searchFiles, title: L10n.t("command.searchFiles"), subtitle: nil,
                             icon: ExtensionIcon.symbolTile(icon.symbol, color: icon.color)))
        }
        for feature in manager.allFeatures where feature.hasMatchRules && store.isFeatureEnabled(feature) {
            guard let ext = manager.owner(of: feature) else { continue }
            all.append(Entry(id: feature.id, title: feature.feature.title,
                             subtitle: ext.manifest.name == feature.feature.title ? nil : ext.manifest.name,
                             icon: ExtensionIcon.image(for: ext, feature: feature.feature)))
        }
        let byID = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return store.orderedSuggestionKeys(all.map(\.id)).compactMap { byID[$0] }
    }

    var body: some View {
        let entries = entries
        Section {
            ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                HStack(spacing: 10) {
                    Image(nsImage: entry.icon)
                        .resizable()
                        .frame(width: 20, height: 20)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.title)
                        if let subtitle = entry.subtitle {
                            Text(subtitle).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Button {
                        move(entries, from: index, by: -1)
                    } label: {
                        Image(systemName: "chevron.up")
                    }
                    .buttonStyle(.borderless)
                    .disabled(index == 0)
                    .help(L10n.t("settings.suggestions.moveUp"))
                    Button {
                        move(entries, from: index, by: 1)
                    } label: {
                        Image(systemName: "chevron.down")
                    }
                    .buttonStyle(.borderless)
                    .disabled(index == entries.count - 1)
                    .help(L10n.t("settings.suggestions.moveDown"))
                    Toggle("", isOn: Binding(
                        get: { !store.hiddenSuggestions.contains(entry.id) },
                        set: { visible in
                            if visible { store.hiddenSuggestions.remove(entry.id) } else { store.hiddenSuggestions.insert(entry.id) }
                        }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                }
            }
        } header: {
            HStack {
                Text(L10n.t("section.matches"))
                Spacer()
                Button(L10n.t("settings.reset"), action: store.resetSuggestions)
                    .buttonStyle(.link)
                    .font(.callout)
            }
        } footer: {
            SettingsFooter(L10n.t("settings.suggestions.footer"))
        }
    }

    /// 把当前看到的完整顺序存下来，之后新增的条目排在后面
    private func move(_ entries: [Entry], from index: Int, by offset: Int) {
        var keys = entries.map(\.id)
        let target = index + offset
        guard keys.indices.contains(target) else { return }
        keys.swapAt(index, target)
        // 保留暂时不可用（扩展停用等）的条目原来的位置信息
        store.suggestionOrder = keys + store.suggestionOrder.filter { !keys.contains($0) }
    }
}

// MARK: - 个人资料

struct ProfileSettingsView: View {
    @ObservedObject var store: SettingsStore

    var body: some View {
        Form {
            Section {
                LabeledContent(L10n.t("settings.profile.avatar")) {
                    HStack(spacing: 14) {
                        AvatarView(image: store.avatar, name: store.nickname, size: 56)
                        VStack(alignment: .leading, spacing: 6) {
                            Button(L10n.t("settings.profile.chooseAvatar"), action: chooseAvatar)
                            if store.avatar != nil {
                                Button(L10n.t("settings.profile.removeAvatar"), role: .destructive, action: store.removeAvatar)
                                    .buttonStyle(.link)
                            }
                        }
                    }
                }

                TextField(L10n.t("settings.profile.nickname"), text: $store.nickname,
                          prompt: Text(L10n.t("settings.profile.nicknamePlaceholder")))
            } footer: {
                SettingsFooter(L10n.t("settings.profile.footer"))
            }
        }
        .formStyle(.grouped)
    }

    private func chooseAvatar() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        store.setAvatar(from: url)
    }
}

/// 圆形头像；没有图片时显示昵称首字或默认图标
struct AvatarView: View {
    let image: NSImage?
    let name: String
    let size: CGFloat

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().scaledToFill()
            } else if let initial = name.trimmingCharacters(in: .whitespaces).first {
                Text(String(initial).uppercased())
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.accent)
            } else {
                Image(systemName: "person.crop.circle.fill")
                    .resizable()
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().stroke(Color.primary.opacity(0.08)))
    }
}

// MARK: - 模型

struct ModelsSettingsView: View {
    @ObservedObject var store: SettingsStore
    @ObservedObject var navigation: SettingsNavigation

    var body: some View {
        Form {
            Section {
                if store.models.allModels.isEmpty {
                    LabeledContent(L10n.t("models.default")) {
                        Text(L10n.t("models.noProviders")).foregroundStyle(.secondary)
                    }
                } else {
                    // 和聊天、扩展里的模型菜单同一个样式：模型名称 + 「服务商 id/模型 id」
                    LabeledContent(L10n.t("models.default")) {
                        ModelPopUpButton(selection: $store.models.defaultModel, config: store.models)
                    }
                }
            } footer: {
                SettingsFooter(L10n.t("models.byokHint"))
            }

            Section {
                if store.models.providers.isEmpty {
                    Text(L10n.t("models.empty"))
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 6)
                }
                ForEach(store.models.providers) { provider in
                    ProviderRow(provider: provider,
                                isDefault: store.models.resolvedDefault?.provider.id == provider.id,
                                onEdit: { beginEditing(provider) },
                                onDelete: { store.removeModelProvider(provider.id) })
                }
            } header: {
                HStack {
                    Text(L10n.t("models.providers"))
                    Spacer()
                    Button(action: beginAdding) {
                        Label(L10n.t("models.addProvider"), systemImage: "plus")
                    }
                    .buttonStyle(.borderless)
                }
            }
        }
        .formStyle(.grouped)
        .sheet(isPresented: $navigation.isEditingProvider) {
            ProviderEditor(store: store, navigation: navigation, onCancel: endEditing, onSave: save)
        }
    }

    /// 新服务商先只存在于弹框里，点「添加」才进列表
    private func beginAdding() {
        let preset = ModelsConfig.presets[0]
        let id = store.models.uniqueID(for: preset.id)
        let provider = ModelProvider(id: id, name: preset.label, kind: preset.kind, apiBase: preset.apiBase, apiKey: "", models: [])
        open(SettingsNavigation.ProviderDraft(provider: provider, originalID: nil, providerID: id), models: [preset.model])
    }

    private func beginEditing(_ provider: ModelProvider) {
        open(SettingsNavigation.ProviderDraft(provider: provider, originalID: provider.id, providerID: provider.id), models: provider.models)
    }

    private func open(_ draft: SettingsNavigation.ProviderDraft, models: [ModelEntry]) {
        var draft = draft
        draft.setModels(models)
        navigation.providerDraft = draft
        navigation.providerTest = nil
        navigation.isEditingProvider = true
    }

    private func endEditing() {
        navigation.isEditingProvider = false
        navigation.providerTest = nil
    }

    /// 校验 id、地址和模型；有问题时留在弹框里并显示原因
    private func save() {
        let draft = navigation.providerDraft
        let newID = draft.providerID.trimmingCharacters(in: .whitespaces)
        let others = store.models.providers.filter { $0.id != draft.originalID }
        var provider = draft.provider
        provider.models = draft.entries
        if let problem = ModelsConfig.providerIDProblem(newID, takenBy: others)
            ?? (provider.endpoint == nil ? L10n.t("models.error.baseURL") : nil)
            ?? ModelsConfig.modelsProblem(provider.models) {
            navigation.providerDraft.error = problem
            return
        }
        if provider.name.trimmingCharacters(in: .whitespaces).isEmpty {
            provider.name = provider.endpoint?.host ?? newID
        }

        var config = store.models
        provider.id = newID
        if let originalID = draft.originalID, let index = config.providers.firstIndex(where: { $0.id == originalID }) {
            // 先改 id（记别名、默认模型跟着改），再换成编辑后的内容
            config.renameProvider(originalID, to: newID)
            config.providers[index] = provider
        } else {
            config.providers.append(provider)
        }
        config.normalizeDefault()
        store.models = config
        endEditing()
    }
}

/// 服务商一行：名称、接口格式、默认、未填 Key，下面是 id、地址与模型数量
private struct ProviderRow: View {
    let provider: ModelProvider
    let isDefault: Bool
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            SettingsIconTile(symbol: provider.kind == .anthropic ? "a.circle.fill" : "o.circle.fill",
                             tint: provider.kind == .anthropic ? Color(nsColor: .systemBrown) : Color(nsColor: .systemGreen),
                             size: 28)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(provider.name.isEmpty ? L10n.t("quicklinks.untitled") : provider.name).fontWeight(.medium)
                    tag(L10n.t(provider.kind == .anthropic ? "models.kind.anthropic" : "models.kind.openai"), color: .secondary)
                    if isDefault { tag(L10n.t("models.defaultBadge"), color: .accentColor) }
                    if !provider.hasKey { tag(L10n.t("models.noKey"), color: .orange) }
                }
                Text("\(provider.id) · \(provider.endpoint?.host ?? "—") · \(L10n.t(provider.models.count == 1 ? "models.countOne" : "models.count", provider.models.count))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 12)
            Button(action: onEdit) { Image(systemName: "pencil") }
                .buttonStyle(.borderless)
                .help(L10n.t("quicklinks.edit"))
            Button(action: onDelete) { Image(systemName: "trash") }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .help(L10n.t("quicklinks.delete"))
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture(count: 2, perform: onEdit)
    }

    private func tag(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 4))
            .foregroundStyle(color)
    }
}

/// 展开编辑服务商：预设、接口格式、id 和名称、地址、Key、模型（id + 显示名称）、测试连接
private struct ProviderEditor: View {
    @ObservedObject var store: SettingsStore
    @ObservedObject var navigation: SettingsNavigation
    let onCancel: () -> Void
    let onSave: () -> Void

    private var provider: ModelProvider { navigation.providerDraft.provider }
    private var providerBinding: Binding<ModelProvider> {
        Binding(get: { navigation.providerDraft.provider }, set: { navigation.providerDraft.provider = $0 })
    }

    private static let idWidth: CGFloat = 190

    private var draft: Binding<SettingsNavigation.ProviderDraft> {
        Binding(get: { navigation.providerDraft }, set: { navigation.providerDraft = $0 })
    }

    private var presetID: Binding<String> {
        Binding(
            get: { ModelsConfig.preset(matching: provider)?.id ?? "custom" },
            set: { id in
                guard let preset = ModelsConfig.presets.first(where: { $0.id == id }), id != "custom" else { return }
                navigation.providerDraft.provider.kind = preset.kind
                navigation.providerDraft.provider.name = preset.label
                navigation.providerDraft.provider.apiBase = preset.apiBase
                navigation.providerDraft.setModels([preset.model])
                if navigation.providerDraft.isNew && !navigation.providerDraft.idEdited {
                    navigation.providerDraft.providerID = store.models.uniqueID(for: preset.id)
                }
                navigation.providerDraft.error = nil
                navigation.providerTest = nil
            }
        )
    }

    private var providerID: Binding<String> {
        Binding(get: { navigation.providerDraft.providerID }, set: {
            navigation.providerDraft.providerID = $0
            navigation.providerDraft.idEdited = true
            navigation.providerDraft.error = nil
        })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(L10n.t(navigation.providerDraft.isNew ? "models.addProvider" : "models.editProvider"))
                .font(.headline)
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 10) {
                GridRow {
                    label(L10n.t("models.form.preset"))
                    Picker("", selection: presetID) {
                        ForEach(ModelsConfig.presets, id: \.id) { preset in
                            Text(verbatim: preset.id == "custom" ? L10n.t("models.preset.custom") : preset.label).tag(preset.id)
                        }
                    }
                    .pickerStyle(.menu)
                    .fixedSize()
                }
                GridRow {
                    label(L10n.t("models.form.kind"))
                    Picker("", selection: providerBinding.kind) {
                        Text(L10n.t("models.kind.anthropic")).tag(ModelProvider.Kind.anthropic)
                        Text(L10n.t("models.kind.openai")).tag(ModelProvider.Kind.openai)
                    }
                    .pickerStyle(.segmented)
                    .fixedSize()
                }
                GridRow {
                    label(L10n.t("models.form.provider"))
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            columnHeader("ID").frame(width: Self.idWidth, alignment: .leading)
                            columnHeader(L10n.t("models.form.name"))
                        }
                        HStack(spacing: 8) {
                            TextField("", text: providerID, prompt: Text(verbatim: "openrouter"))
                                .frame(width: Self.idWidth)
                            TextField("", text: providerBinding.name, prompt: Text(L10n.t("models.form.namePlaceholder")))
                        }
                        columnHeader(L10n.t("models.form.idHint"))
                    }
                }
                GridRow {
                    label("Base URL")
                    VStack(alignment: .leading, spacing: 4) {
                        TextField("", text: providerBinding.apiBase, prompt: Text(verbatim: ModelProvider.defaultBase[provider.kind] ?? ""))
                        Text(L10n.t("models.form.endpoint", provider.endpoint?.absoluteString ?? "—"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .textSelection(.enabled)
                    }
                }
                GridRow {
                    label("API Key")
                    SecureField("", text: providerBinding.apiKey, prompt: Text(verbatim: "sk-..."))
                }
                GridRow {
                    label(L10n.t("models.form.models"))
                    modelList
                }
            }
            .textFieldStyle(.roundedBorder)
            // Form 会把空标签的控件按「标签 + 值」右对齐排版，这里显式隐藏标签、左对齐
            .labelsHidden()
            .multilineTextAlignment(.leading)

            HStack(spacing: 10) {
                status
                Spacer(minLength: 12)
                Button(L10n.t("models.test.run"), action: runTest)
                    .disabled(navigation.providerTest == .running)
                Button(L10n.t("models.cancel"), action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button(L10n.t(navigation.providerDraft.isNew ? "models.add" : "quicklinks.done"), action: onSave)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 600)
    }

    /// 一行一个模型：左边 id（发给接口），右边显示名称（可选）
    private var modelList: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                columnHeader("ID").frame(width: Self.idWidth, alignment: .leading)
                columnHeader(L10n.t("models.form.displayName"))
            }
            ForEach(draft.models) { $row in
                HStack(spacing: 8) {
                    TextField("", text: $row.modelID,
                              prompt: Text(verbatim: provider.kind == .anthropic ? "claude-opus-5-5" : "deepseek-v4-flash"))
                        .frame(width: Self.idWidth)
                    TextField("", text: $row.title, prompt: Text(L10n.t("models.form.sameAsID")))
                    Button {
                        navigation.providerDraft.models.removeAll { $0.id == row.id }
                        if navigation.providerDraft.models.isEmpty { navigation.providerDraft.setModels([]) }
                    } label: {
                        Image(systemName: "minus.circle.fill")
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                    .help(L10n.t("models.form.removeModel"))
                }
            }
            Button {
                navigation.providerDraft.models.append(.init(modelID: "", title: ""))
            } label: {
                Label(L10n.t("models.form.addModel"), systemImage: "plus")
            }
            .buttonStyle(.borderless)
            .font(.callout)
        }
        .onChange(of: navigation.providerDraft.models) { _ in navigation.providerDraft.error = nil }
    }

    private func columnHeader(_ text: String) -> some View {
        Text(text).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }

    /// 左侧标签列：右对齐成一列（macOS 表单惯例）
    private func label(_ text: String) -> some View {
        Text(text)
            .foregroundStyle(.secondary)
            .gridColumnAlignment(.trailing)
    }

    @ViewBuilder
    private var status: some View {
        if let error = navigation.providerDraft.error {
            Label(error, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
                .font(.callout)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            switch navigation.providerTest {
            case .running:
                ProgressView().controlSize(.small)
            case .passed(let model):
                Label(L10n.t("models.test.passed", model), systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .font(.callout)
            case .failed(let message):
                Label(message, systemImage: "xmark.octagon.fill")
                    .foregroundStyle(.red)
                    .font(.callout)
                    .lineLimit(2)
                    .textSelection(.enabled)
            case nil:
                EmptyView()
            }
        }
    }

    private func runTest() {
        var candidate = provider
        candidate.models = navigation.providerDraft.entries
        if let problem = (candidate.endpoint == nil ? L10n.t("models.error.baseURL") : nil) ?? ModelsConfig.modelsProblem(candidate.models) {
            navigation.providerDraft.error = problem
            return
        }
        navigation.providerDraft.error = nil
        navigation.providerTest = .running
        Task { @MainActor in
            do {
                _ = try await AIService.shared.test(candidate)
                navigation.providerTest = .passed(candidate.models.first?.displayTitle ?? "")
            } catch {
                navigation.providerTest = .failed(error.localizedDescription)
            }
        }
    }
}

// MARK: - 关于

struct AboutSettingsView: View {
    @ObservedObject var store: SettingsStore
    @ObservedObject var updater: Updater

    private var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
    }

    var body: some View {
        Form {
            Section {
                HStack(spacing: 16) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .frame(width: 72, height: 72)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: AppEnvironment.appName).font(.title2.weight(.semibold))
                        Text(L10n.t("about.version", updater.currentVersion, build))
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                        Text(L10n.t("about.description"))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 8)
            }

            Section(L10n.t("update.section")) {
                AboutRow(symbol: "arrow.triangle.2.circlepath", tint: Color(nsColor: .systemGreen),
                         title: L10n.t("update.title"), subtitle: updateSubtitle) {
                    updateAction
                }
                if case .downloading(let progress) = updater.status {
                    ProgressView(value: progress).tint(Theme.accent)
                }
                if updater.status != .disabled {
                    Toggle(L10n.t("update.auto"), isOn: $store.autoCheckUpdates)
                }
            }

            Section(L10n.t("about.links")) {
                linkRow(L10n.t("about.website"), AppLinks.website, symbol: "globe", tint: Color(nsColor: .systemBlue))
                linkRow(L10n.t("about.source"), AppLinks.repository, symbol: "chevron.left.forwardslash.chevron.right",
                        tint: Color(nsColor: .darkGray))
                linkRow(L10n.t("about.feedback"), AppLinks.issues, symbol: "bubble.left.and.exclamationmark.bubble.right.fill",
                        tint: Color(nsColor: .systemOrange), subtitle: L10n.t("about.feedbackHelp"))
                linkRow(L10n.t("about.changelog"), AppLinks.releases, symbol: "doc.text.fill", tint: Color(nsColor: .systemTeal))
            }

            Section(L10n.t("about.folders")) {
                folderRow(L10n.t("about.extensionsFolder"), url: ExtensionManager.userExtensionsDirectory,
                          symbol: "puzzlepiece.extension.fill", tint: Color(nsColor: .systemIndigo))
                folderRow(L10n.t("about.dataFolder"), url: SettingsStore.dataDirectory,
                          symbol: "folder.fill", tint: Color(nsColor: .systemBlue))
            }
        }
        .formStyle(.grouped)
        .onAppear {
            if updater.status == .idle, !AppEnvironment.isDevelopment { updater.check() }
        }
    }

    private var updateSubtitle: String {
        switch updater.status {
        case .idle: return L10n.t("update.idle", updater.currentVersion)
        case .disabled: return L10n.t("update.disabled")
        case .checking: return L10n.t("update.checking")
        case .upToDate: return L10n.t("update.upToDate")
        case .available(let release): return L10n.t("update.available", release.version)
        case .downloading(let progress): return L10n.t("update.downloading", Int(progress * 100))
        case .installing: return L10n.t("update.installing")
        case .failed(let message): return L10n.t("update.failed", message)
        }
    }

    @ViewBuilder
    private var updateAction: some View {
        switch updater.status {
        case .available(let release):
            HStack(spacing: 8) {
                Button(L10n.t("update.releaseNotes")) { NSWorkspace.shared.open(release.pageURL) }
                    .buttonStyle(.link)
                Button(L10n.t("update.install", release.version)) { updater.install() }
                    .buttonStyle(.borderedProminent)
            }
        case .checking, .downloading, .installing:
            ProgressView().controlSize(.small)
        case .disabled:
            EmptyView()
        default:
            Button(L10n.t("update.check")) { updater.check() }
        }
    }

    private func linkRow(_ title: String, _ url: URL, symbol: String, tint: Color, subtitle: String? = nil) -> some View {
        AboutRow(symbol: symbol, tint: tint, title: title,
                 subtitle: subtitle ?? url.absoluteString.replacingOccurrences(of: "https://", with: "")) {
            Button {
                NSWorkspace.shared.open(url)
            } label: {
                Image(systemName: "arrow.up.forward.square").font(.system(size: 15))
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .help(L10n.t("about.open"))
        }
    }

    private func folderRow(_ title: String, url: URL, symbol: String, tint: Color) -> some View {
        AboutRow(symbol: symbol, tint: tint, title: title,
                 subtitle: url.path.replacingOccurrences(of: NSHomeDirectory(), with: "~")) {
            Button {
                try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
                NSWorkspace.shared.activateFileViewerSelecting([url])
            } label: {
                Image(systemName: "arrow.up.forward.square").font(.system(size: 15))
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .help(L10n.t("about.showInFinder"))
        }
    }
}

/// 关于页的一行：彩色图标、标题、灰色说明，右侧操作
private struct AboutRow<Accessory: View>: View {
    let symbol: String
    let tint: Color
    let title: String
    let subtitle: String
    @ViewBuilder let accessory: () -> Accessory

    var body: some View {
        HStack(spacing: 12) {
            SettingsIconTile(symbol: symbol, tint: tint, size: 28)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
            }
            Spacer(minLength: 12)
            accessory()
        }
        .padding(.vertical, 7)
    }
}

// MARK: - 扩展

struct ExtensionsSettingsView: View {
    enum Page: String, CaseIterable {
        case installed, store
    }

    @ObservedObject var store: SettingsStore
    @ObservedObject var manager: ExtensionManager
    @ObservedObject var navigation: SettingsNavigation
    @ObservedObject var market = ExtensionStore.shared

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                PageTab(title: L10n.t("extensions.page.installed"), count: BuiltinExtensions.all.count + manager.extensions.count,
                        badge: market.updates.count, selected: navigation.extensionsPage == .installed) {
                    navigation.extensionsPage = .installed
                }
                PageTab(title: L10n.t("extensions.page.store"), count: nil, badge: 0,
                        selected: navigation.extensionsPage == .store) {
                    navigation.extensionsPage = .store
                }
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)

            Form {
                switch navigation.extensionsPage {
                case .installed: installed
                case .store: storeList
                }
            }
            .formStyle(.grouped)
        }
        .onAppear {
            manager.reload()
            market.refresh(maxAge: 300)
        }
    }

    @ViewBuilder private var installed: some View {
        let updates = market.updates
        if !updates.isEmpty {
            Section {
                HStack {
                    Label(L10n.t("store.updatesAvailable", updates.count), systemImage: "arrow.down.circle.fill")
                        .foregroundStyle(Color.accentColor)
                    Spacer()
                    Button(L10n.t("store.updateAll")) { market.updateAll() }
                }
            }
        }

        Section {
            ForEach(BuiltinExtensions.all, id: \.id) { ext in
                BuiltinExtensionRow(ext: ext, store: store)
            }
            if manager.extensions.isEmpty {
                HStack {
                    Text(L10n.t("extensions.empty")).foregroundStyle(.secondary)
                    Spacer()
                    Button(L10n.t("extensions.browseStore")) { navigation.extensionsPage = .store }
                }
            }
            // 内置的在前
            ForEach(manager.extensions.filter { $0.source == .builtin } + manager.extensions.filter { $0.source != .builtin }, id: \.id) { ext in
                ExtensionRow(ext: ext, store: store, market: market, navigation: navigation)
            }
        } footer: {
            SettingsFooter(L10n.t("extensions.footer"))
        }

        Section {
            HStack {
                Button(L10n.t("extensions.openFolder")) {
                    let url = ExtensionManager.userExtensionsDirectory
                    try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
                    NSWorkspace.shared.open(url)
                }
                Button(L10n.t("extensions.reload")) {
                    manager.reload()
                    store.onExtensionsChange?()
                }
                Spacer()
                Link(L10n.t("extensions.develop"), destination: AppLinks.extensionsDocs)
            }
        }
    }

    @ViewBuilder private var storeList: some View {
        Section {
            switch market.loadState {
            case .loading where market.entries.isEmpty, .idle:
                HStack { Spacer(); ProgressView().controlSize(.small); Spacer() }
            case .failed(let message) where market.entries.isEmpty:
                HStack {
                    Text(L10n.t("store.loadFailed", message)).foregroundStyle(.secondary)
                    Spacer()
                    Button(L10n.t("store.retry")) { market.refresh() }
                }
            default:
                ForEach(market.entries) { entry in
                    StoreEntryRow(entry: entry, manager: manager, market: market)
                }
            }
        } footer: {
            SettingsFooter(L10n.t("store.footer"))
        }

        Section {
            HStack {
                Button(L10n.t("store.refresh")) { market.refresh() }
                    .disabled(market.loadState == .loading)
                Spacer()
                Link(L10n.t("store.submit"), destination: AppLinks.submitExtension)
                Link(L10n.t("extensions.develop"), destination: AppLinks.extensionsDocs)
            }
        }
    }
}

/// 扩展页顶部的标签：选中时浅色圆角底，可带数量和更新角标
private struct PageTab: View {
    let title: String
    let count: Int?
    /// 有更新的扩展数，大于 0 时显示红点数字
    let badge: Int
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title)
                    .fontWeight(selected ? .semibold : .regular)
                if let count {
                    Text(verbatim: "\(count)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                if badge > 0 {
                    Text(verbatim: "\(badge)")
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .frame(minWidth: 16, minHeight: 16)
                        .background(Color.accentColor, in: Capsule())
                }
            }
            .foregroundStyle(selected ? .primary : .secondary)
            .padding(.horizontal, 12)
            .frame(height: 28)
            .background(selected ? Color.primary.opacity(0.08) : .clear, in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// 插件市场里的一个插件：图标、介绍，安装 / 更新 / 已安装
private struct StoreEntryRow: View {
    let entry: StoreEntry
    @ObservedObject var manager: ExtensionManager
    @ObservedObject var market: ExtensionStore

    private var installed: SpotcatExtension? { manager.extensions.first { $0.id == entry.id } }

    var body: some View {
        HStack(spacing: 12) {
            StoreIcon(entry: entry)
                .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(entry.name.text).font(.body.weight(.medium))
                    Badge(text: L10n.t(entry.official == true ? "extensions.official" : "extensions.community"))
                    Text(verbatim: "v\(entry.version)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if let description = entry.description?.text {
                    Text(description)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                HStack(spacing: 10) {
                    if let features = entry.features, !features.isEmpty {
                        Text(L10n.t(features.count == 1 ? "extensions.feature" : "extensions.features", features.count))
                    }
                    if let author = entry.author {
                        Text(L10n.t("extensions.author", author))
                    }
                    if let permissions = entry.permissions, !permissions.isEmpty {
                        let names = permissions.map { L10n.t("extensions.permission.\($0)") }
                        Text(L10n.t("extensions.permissions", names.joined(separator: L10n.t("extensions.listSeparator"))))
                    }
                    if let homepage = entry.homepage {
                        Link(L10n.t("store.homepage"), destination: homepage)
                    }
                }
                .font(.caption)
                .foregroundStyle(.tertiary)
                if case .failed(let message) = market.tasks[entry.id] {
                    Text(message).font(.caption).foregroundStyle(.red)
                }
            }

            Spacer()
            action
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder private var action: some View {
        switch market.tasks[entry.id] {
        case .downloading(let progress):
            ProgressView(value: progress).frame(width: 60)
        case .installing:
            ProgressView().controlSize(.small)
        default:
            if let installed {
                if installed.source.isStore, Version(entry.version) > Version(installed.manifest.version) {
                    Button(L10n.t("store.update")) { market.install(entry) }
                } else {
                    // 本地 / 开发中的同 id 插件不会被市场覆盖
                    Text(L10n.t(installed.source.isStore ? "store.installed" : "store.installedLocally"))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            } else if !entry.isCompatible {
                Text(L10n.t("store.requiresApp", entry.minAppVersion ?? ""))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                Button(L10n.t("store.install")) { market.install(entry) }
                    .buttonStyle(.borderedProminent)
            }
        }
    }
}

/// 插件目录里的图标："sf:" 图标本地绘制，图片从 CDN 加载
private struct StoreIcon: View {
    let entry: StoreEntry

    var body: some View {
        if let icon = entry.icon, icon.hasPrefix("sf:") {
            Image(nsImage: ExtensionIcon.symbolTile(String(icon.dropFirst(3)), color: NSColor(hex: entry.iconColor) ?? .systemBlue))
                .resizable()
        } else if let icon = entry.icon, let url = URL(string: icon) {
            AsyncImage(url: url) { image in
                image.resizable().scaledToFit()
            } placeholder: {
                RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(0.06))
            }
        } else {
            Image(nsImage: ExtensionIcon.symbolTile("puzzlepiece.extension.fill", color: NSColor(hex: entry.iconColor) ?? .systemBlue))
                .resizable()
        }
    }
}

/// 一个扩展：总开关 + 可展开的功能列表
private struct ExtensionRow: View {
    let ext: SpotcatExtension
    @ObservedObject var store: SettingsStore
    @ObservedObject var market: ExtensionStore
    @ObservedObject var navigation: SettingsNavigation

    private var confirmingUninstall: Binding<Bool> {
        Binding(
            get: { navigation.uninstallingExtension == ext.id },
            set: { if !$0 { navigation.uninstallingExtension = nil } }
        )
    }

    private var enabled: Bool { store.isExtensionEnabled(ext.id) }

    private var isExpanded: Bool { navigation.expandedExtensions.contains(ext.id) }

    var body: some View {
        DisclosureGroup(isExpanded: Binding(
            get: { isExpanded },
            set: { expanded in
                if expanded { navigation.expandedExtensions.insert(ext.id) } else { navigation.expandedExtensions.remove(ext.id) }
            }
        )) {
            ForEach(ext.features, id: \.id) { feature in
                FeatureRow(feature: feature, ext: ext, store: store)
            }
        } label: {
            HStack(spacing: 12) {
                Image(nsImage: ExtensionIcon.image(for: ext))
                    .resizable()
                    .frame(width: 32, height: 32)
                    .opacity(enabled ? 1 : 0.4)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(ext.manifest.name).font(.body.weight(.medium))
                        Badge(text: sourceLabel)
                        Text(verbatim: "v\(ext.manifest.version)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if let description = ext.manifest.description {
                        Text(description)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    HStack(spacing: 10) {
                        Text(L10n.t(ext.features.count == 1 ? "extensions.feature" : "extensions.features", ext.features.count))
                        if let author = ext.manifest.author {
                            Text(L10n.t("extensions.author", author))
                        }
                        if let permissions = ext.manifest.permissions, !permissions.isEmpty {
                            let names = permissions.map { L10n.t("extensions.permission.\($0)") }
                            Text(L10n.t("extensions.permissions", names.joined(separator: L10n.t("extensions.listSeparator"))))
                        }
                        if ext.features.count > 1, !isExpanded {
                            Text(L10n.t("shortcuts.expandHint"))
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    // 只有一个功能时快捷键放在描述下面单独一行，不和名称、开关抢宽度
                    if ext.features.count == 1, let feature = ext.features.first {
                        FeatureShortcutControls(id: feature.id, alignment: .leading)
                            .disabled(!store.isFeatureEnabled(feature))
                            .padding(.top, 4)
                    }
                }
                .layoutPriority(1)

                Spacer()

                if case .downloading(let progress) = market.tasks[ext.id] {
                    ProgressView(value: progress).frame(width: 60)
                } else if market.hasUpdate(ext), let entry = market.entry(id: ext.id) {
                    Button(L10n.t("store.updateTo", entry.version)) { market.install(entry) }
                }

                Menu {
                    Button(L10n.t("extensions.reveal")) {
                        NSWorkspace.shared.activateFileViewerSelecting([ext.directory])
                    }
                    if ext.source != .dev && ext.source != .builtin {
                        Divider()
                        Button(L10n.t("extensions.uninstall"), role: .destructive) { navigation.uninstallingExtension = ext.id }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .foregroundStyle(.secondary)
                .confirmationDialog(L10n.t("extensions.uninstallConfirm", ext.manifest.name), isPresented: confirmingUninstall) {
                    Button(L10n.t("extensions.uninstall"), role: .destructive) { market.uninstall(ext) }
                } message: {
                    Text(L10n.t("extensions.uninstallMessage"))
                }

                Toggle("", isOn: Binding(
                    get: { enabled },
                    set: { store.setExtension(ext.id, enabled: $0) }
                ))
                .toggleStyle(.switch)
                .labelsHidden()
            }
            .padding(.vertical, 4)
        }
    }
}

/// 随 App 内置的原生扩展：只有启用开关，不能卸载
private struct BuiltinExtensionRow: View {
    let ext: BuiltinExtension
    @ObservedObject var store: SettingsStore

    var body: some View {
        let enabled = !ext.canDisable || store.isExtensionEnabled(ext.id)
        let targets = ext.shortcutTargets
        VStack(alignment: .leading, spacing: 8) {
            header(enabled: enabled, inlineTarget: targets.count == 1 ? targets[0].id : nil)
            // 有多个可进入的条目时逐个列出（如 Spotcat 的设置、扩展）
            if targets.count > 1 {
                ForEach(targets, id: \.id) { target in
                    HStack {
                        Text(target.title)
                        Spacer()
                        FeatureShortcutControls(id: target.id)
                    }
                    .padding(.leading, 44)
                    .disabled(!enabled)
                }
            }
        }
        .padding(.vertical, 4)
        // 和可展开的扩展行对齐
        .padding(.leading, 20)
    }

    private func header(enabled: Bool, inlineTarget: String?) -> some View {
        HStack(spacing: 12) {
            Image(nsImage: ExtensionIcon.symbolTile(ext.icon.symbol, color: ext.icon.color))
                .resizable()
                .frame(width: 32, height: 32)
                .opacity(enabled ? 1 : 0.4)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(ext.name).font(.body.weight(.medium))
                    Badge(text: L10n.t("extensions.builtin"))
                }
                Text(ext.description)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                if let inlineTarget {
                    FeatureShortcutControls(id: inlineTarget, alignment: .leading)
                        .disabled(!enabled)
                        .padding(.top, 4)
                }
            }
            .layoutPriority(1)
            Spacer()
            if ext.canDisable {
                Toggle("", isOn: Binding(
                    get: { enabled },
                    set: { store.setExtension(ext.id, enabled: $0) }
                ))
                .toggleStyle(.switch)
                .labelsHidden()
            }
        }
    }
}

private extension ExtensionRow {
    var sourceLabel: String {
        switch ext.source {
        case .store(let official): return L10n.t(official ? "extensions.official" : "extensions.community")
        case .local: return L10n.t("extensions.local")
        case .dev: return L10n.t("extensions.dev")
        case .builtin: return L10n.t("extensions.builtin")
        }
    }
}

private struct FeatureRow: View {
    let feature: ExtensionFeatureRef
    let ext: SpotcatExtension
    @ObservedObject var store: SettingsStore

    var body: some View {
        let extensionEnabled = store.isExtensionEnabled(ext.id)
        HStack(spacing: 10) {
            Image(nsImage: ExtensionIcon.image(for: ext, feature: feature.feature))
                .resizable()
                .frame(width: 20, height: 20)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(feature.feature.title)
                    if feature.hasMatchRules {
                        Badge(text: L10n.t("extensions.matches"))
                    }
                }
                if let keywords = feature.feature.keywords, !keywords.isEmpty {
                    Text(L10n.t("extensions.keywords", keywords.joined(separator: ", ")))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            Spacer()
            // 只有一个功能时快捷键按钮在扩展那一行
            if ext.features.count > 1 {
                FeatureShortcutControls(id: feature.id)
                    .disabled(!store.isFeatureEnabled(feature))
            }
            Toggle("", isOn: Binding(
                get: { store.isFeatureEnabled(feature) },
                set: { store.setFeature(feature.id, enabled: $0) }
            ))
            .toggleStyle(.checkbox)
            .labelsHidden()
            .disabled(!extensionEnabled)
        }
        .opacity(extensionEnabled ? 1 : 0.5)
        .padding(.leading, 30)
    }
}

private struct Badge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(Color.primary.opacity(0.08), in: Capsule())
            .foregroundStyle(.secondary)
    }
}

// MARK: - 快捷链接

struct QuicklinksSettingsView: View {
    @ObservedObject var store: SettingsStore
    @ObservedObject var navigation: SettingsNavigation

    var body: some View {
        Form {
            Section {
                Picker(L10n.t("quicklinks.searchEngine"), selection: $store.defaultSearchEngine) {
                    Text(L10n.t("quicklinks.none")).tag("")
                    ForEach(store.quicklinks.filter(\.acceptsQuery)) { link in
                        Text(verbatim: link.name.isEmpty ? link.keyword : link.name).tag(link.id)
                    }
                }
            } footer: {
                SettingsFooter(L10n.t("quicklinks.searchEngineFooter"))
            }

            Section {
                ForEach($store.quicklinks) { $link in
                    if navigation.editingQuicklink == link.id {
                        QuicklinkEditor(link: $link) { navigation.editingQuicklink = nil }
                    } else {
                        QuicklinkRow(link: link,
                                     onEdit: { navigation.editingQuicklink = link.id },
                                     onDelete: { store.removeQuicklink(link.id) })
                    }
                }
            } header: {
                HStack {
                    Text(L10n.t("settings.tab.quicklinks"))
                    Spacer()
                    Button(L10n.t("quicklinks.reset")) {
                        navigation.editingQuicklink = nil
                        store.resetQuicklinks()
                    }
                    .buttonStyle(.borderless)
                    Button {
                        navigation.editingQuicklink = store.addQuicklink()
                    } label: {
                        Label(L10n.t("quicklinks.add"), systemImage: "plus")
                    }
                    .buttonStyle(.borderless)
                }
            } footer: {
                SettingsFooter(L10n.t("quicklinks.footer"))
            }
        }
        .formStyle(.grouped)
    }
}

/// 列表中的一行：图标、名称、关键词、网址（只读），右侧编辑/删除
private struct QuicklinkRow: View {
    let link: Quicklink
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            QuicklinkIcon(host: link.host)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(link.name.isEmpty ? L10n.t("quicklinks.untitled") : link.name)
                        .fontWeight(.medium)
                    if !link.keyword.isEmpty {
                        Text(link.keyword)
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 4))
                            .foregroundStyle(.secondary)
                    }
                }
                Text(link.url)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 12)
            Button(action: onEdit) {
                Image(systemName: "pencil")
            }
            .buttonStyle(.borderless)
            .help(L10n.t("quicklinks.edit"))
            Button(action: onDelete) {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .help(L10n.t("quicklinks.delete"))
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .onTapGesture(count: 2, perform: onEdit)
    }
}

/// 展开编辑的一行
private struct QuicklinkEditor: View {
    @Binding var link: Quicklink
    let onDone: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                GridRow {
                    Text(L10n.t("quicklinks.name")).foregroundStyle(.secondary)
                    TextField("", text: $link.name, prompt: Text(verbatim: "GitHub"))
                }
                GridRow {
                    Text(L10n.t("quicklinks.keyword")).foregroundStyle(.secondary)
                    TextField("", text: $link.keyword, prompt: Text(verbatim: "gh"))
                        .frame(maxWidth: 140)
                }
                GridRow {
                    Text(L10n.t("quicklinks.url")).foregroundStyle(.secondary)
                    TextField("", text: $link.url, prompt: Text(verbatim: "https://example.com/search?q={query}"))
                }
            }
            .textFieldStyle(.roundedBorder)
            .labelsHidden()

            HStack {
                QuicklinkIcon(host: link.host)
                Text(link.resolvedURL(query: "spotcat")?.absoluteString ?? "")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Button(L10n.t("quicklinks.done"), action: onDone)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(.vertical, 6)
    }
}

private struct QuicklinkIcon: View {
    let host: String?
    @ObservedObject var cache = FaviconCache.shared

    var body: some View {
        Group {
            if let host, let favicon = cache.icon(for: host) {
                Image(nsImage: favicon).resizable()
            } else {
                Image(systemName: "globe").resizable().foregroundStyle(.secondary)
            }
        }
        .frame(width: 16, height: 16)
    }
}
