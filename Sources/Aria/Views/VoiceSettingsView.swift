import AVFoundation
import SwiftUI

/// Settings panel — three sections: AI, Voice, Reading.
struct VoiceSettingsView: View {
    @EnvironmentObject var appState: AppState
    @State private var prefs         = VoicePreferencesStore.shared.current
    @AppStorage("oralis.talkOver") private var talkOver = true
    @AppStorage(AppState.userNameKey) private var userName = ""
    @State private var perVoiceTick = 0
    @State private var showsAllVoices = false
    @State private var elevenLabsKey: String = UserDefaults.standard.string(forKey: "oralis.elevenLabsAPIKey") ?? ""
    @State private var voices        = OralisVoice.allVoices(for: VoicePreferencesStore.shared.current.language)
    @State private var selectedVoiceID: String = VoicePreferencesStore.shared.current.voiceIdentifier
    @State private var previewText   = "Hello! I'm Oralis, your voice-first assistant."
    @State private var isPreviewing  = false
    @State private var filterQuality: FilterQuality = .all
    @State private var anthropicKey: String = UserDefaults.standard.string(forKey: "oralis.anthropicAPIKey") ?? ""
    @State private var anthropicWorkspace: String = UserDefaults.standard.string(forKey: "oralis.anthropicWorkspaceID") ?? ""
    @State private var keySaved      = false

    enum FilterQuality: String, CaseIterable, Identifiable {
        case all = "All", premium = "Premium", enhanced = "Enhanced", standard = "Standard"
        var id: String { rawValue }
    }

    var filteredVoices: [OralisVoice] {
        switch filterQuality {
        case .all:      return voices
        case .premium:  return voices.filter { $0.quality == .premium }
        case .enhanced: return voices.filter { $0.quality == .enhanced }
        case .standard: return voices.filter { $0.quality == .default }
        }
    }

    var body: some View {
        FocusScrollView {
            VStack(alignment: .leading, spacing: 0) {

                // ── 1. Voice Preview (top — hear before you configure) ──
                sectionHeader("Voice Preview", icon: "play.circle.fill")
                previewPanel
                    .padding(.horizontal, 24)
                    .padding(.bottom, 24)

                sectionDivider

                // ── 2. Voice Options ───────────────────────────────────
                sectionHeader("Voice Options", icon: "waveform.circle.fill")
                VStack(alignment: .leading, spacing: 20) {
                    languageSection
                    if SpeechService.elevenLabsEnabled || perVoiceTick < 0 {
                        // Two menus instead of a long list: far fewer keyboard stops.
                        voiceAndPersonalitySection
                    } else {
                        voicePickerSection
                        voicePersonalitiesSection
                    }
                    voiceAdjustmentsSection
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24)

                sectionDivider

                // ── 3. Reading Settings ────────────────────────────────
                sectionHeader("Reading Settings", icon: "book.fill")
                readingSettingsSection
                    .padding(.horizontal, 24)
                    .padding(.bottom, 24)

                sectionDivider

                // ── 4. AI (Anthropic) ──────────────────────────────────
                sectionHeader("AI — Anthropic", icon: "sparkles")
                aiKeySection
                    .padding(.horizontal, 24)
                    .padding(.bottom, 24)
            }
        }
        .onDisappear { save() }
    }

    // MARK: - Section chrome

    private func sectionHeader(_ title: String, icon: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .foregroundStyle(Color.accentColor)
                .font(.body.weight(.semibold))
                .accessibilityHidden(true)
            Text(title)
                .font(.title3.weight(.bold))
                .accessibilityAddTraits(.isHeader)
        }
        .padding(.horizontal, 24)
        .padding(.top, 24)
        .padding(.bottom, 12)
    }

    private var sectionDivider: some View {
        Rectangle()
            .fill(Color.secondary.opacity(0.12))
            .frame(height: 1)
    }

    // MARK: - 1. Voice Preview

    private var previewPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Type a sentence and press Play to hear how the current voice sounds.")
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                TextField("Type something to hear…", text: $previewText)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityLabel("Preview text — type any sentence to hear it spoken")
                        .followsFocus()

                Button(action: togglePreview) {
                    Label(isPreviewing ? "Stop" : "Play",
                          systemImage: isPreviewing ? "stop.fill" : "play.fill")
                }
                .buttonStyle(.borderedProminent)
                .keyReachable(togglePreview)
                .accessibilityLabel(isPreviewing ? "Stop preview" : "Play voice preview")
            }
        }
        .onReceive(appState.speech.$isSpeaking) { speaking in
            if !speaking { isPreviewing = false }
        }
    }

    private func togglePreview() {
        if isPreviewing {
            appState.speech.stopSpeaking()
            isPreviewing = false
        } else {
            isPreviewing = true
            appState.speech.speak(previewText, prefs: prefs)
        }
    }

    // MARK: - 2a. Language

    private var languageSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Language")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Text("Sets both the listening language and the voice accent.")
                .font(.caption)
                .foregroundStyle(.secondary)

            KeyPopUp("Language", selection: Binding(get: { prefs.language }, set: pickLanguage),
                     items: SupportedLanguage.all.map { ($0.id, "\($0.flag) \($0.name)") })
                .fixedSize()
                .followsFocus()
        }
    }

    private func pickLanguage(_ id: String) {
        prefs.language = id
        voices = OralisVoice.allVoices(for: id)
        if !voices.isEmpty && !voices.contains(where: { $0.id == selectedVoiceID }) {
            selectedVoiceID = voices.first?.id ?? ""
            prefs.voiceIdentifier = selectedVoiceID
        }
        save()
    }

    // MARK: - 2b. ElevenLabs

    private let elevenLabsVoices: [(id: String, name: String, description: String)] = [
        ("21m00Tcm4TlvDq8ikWAM", "Rachel",  "Calm · Natural · Female"),
        ("EXAVITQu4vr4xnSDxMaL", "Bella",   "Soft · Friendly · Female"),
        ("AZnzlk1XvdvUeBnXmlld", "Domi",    "Confident · Strong · Female"),
        ("MF3mGyEYCl7XYWbV9V6O", "Elli",    "Warm · Expressive · Female"),
        ("ErXwobaYiN019PkySvjV", "Antoni",  "Natural · Well-rounded · Male"),
        ("TxGEqnHWrfWFTfGW9XjX", "Josh",    "Deep · Young · Male"),
        ("VR6AewLTigWG4xSOukaG", "Arnold",  "Crisp · Authoritative · Male"),
        ("pNInz6obpgDQGcFmaJgB", "Adam",    "Deep · US · Male"),
        ("yoZ06aMxZJJ28mfd3POQ", "Sam",     "Raspy · Casual · Male"),
    ]

    private var elevenLabsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("ElevenLabs AI Voice")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Text("ACTIVE")
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Color.green.opacity(0.15))
                    .foregroundStyle(.green)
                    .clipShape(Capsule())
            }

            Toggle("Use ElevenLabs voice", isOn: $prefs.useElevenLabs)
                .onChange(of: prefs.useElevenLabs) { _, _ in save() }

            if prefs.useElevenLabs {
                Menu {
                    ForEach(elevenLabsVoices, id: \.id) { voice in
                        Button {
                            prefs.elevenLabsVoiceID = voice.id
                            Personality.restore(for: &prefs)
                            perVoiceTick += 1
                            save()
                            previewElevenLabs(voice.id)
                        } label: {
                            HStack {
                                Text("\(voice.name) — \(voice.description)")
                                if prefs.elevenLabsVoiceID == voice.id { Image(systemName: "checkmark") }
                            }
                        }
                    }
                } label: {
                    let sel = elevenLabsVoices.first(where: { $0.id == prefs.elevenLabsVoiceID })
                    menuPickerLabel(sel?.name ?? "Choose a voice", subtitle: sel?.description)
                }
                .accessibilityLabel("ElevenLabs voice: \(elevenLabsVoices.first(where: { $0.id == prefs.elevenLabsVoiceID })?.name ?? "none")")
            }
        }
    }

    // MARK: - 2c. Apple voice picker

    private var voicePickerSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Apple Voice")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                KeyPopUp("Filter voices by quality", selection: $filterQuality,
                         items: FilterQuality.allCases.map { ($0, $0.rawValue) })
                    .fixedSize()
                    .followsFocus()
            }

            KeyPopUp("Apple voice", selection: Binding(get: { selectedVoiceID }, set: pickAppleVoice),
                     items: filteredVoices.map { ($0.id, $0.name) })
                .fixedSize()
                .followsFocus()

            Button(action: openVoiceDownloads) {
                Label("Download more voices in System Settings…", systemImage: "arrow.down.circle")
                    .font(.callout)
            }
            .buttonStyle(.plain)
            .keyReachable(openVoiceDownloads)
            .foregroundStyle(Color.accentColor)
        }
    }

    private func pickAppleVoice(_ id: String) {
        selectedVoiceID = id
        prefs.voiceIdentifier = id
        Personality.restore(for: &prefs)   // this voice brings its own personality back
        perVoiceTick += 1
        save()
        previewVoice(id: id)
    }

    // MARK: - 2f. Voice and personality (ElevenLabs): two grouped menus

    private func elevenLabsDescription(_ id: String) -> String? {
        elevenLabsVoices.first { $0.id == id }?.description
    }

    private var activeElevenLabsVoice: (id: String, name: String)? {
        guard let v = Personality.elevenLabsVoices.first(where: { $0.id == prefs.elevenLabsVoiceID }) else { return nil }
        return (v.id, v.name)
    }

    private var activePersonalityTitle: String {
        _ = perVoiceTick
        let value = Personality.stored(forVoice: Personality.voiceKey(for: prefs)) ?? Personality.presetKey_
        if value.hasPrefix("custom") { return "Custom" }
        return Personality.presets.first { $0.key == value }?.title ?? "Normal"
    }

    private func pickElevenLabsVoice(_ id: String) {
        prefs.useElevenLabs = true
        prefs.elevenLabsVoiceID = id
        Personality.restore(for: &prefs)   // this voice brings its own personality back
        perVoiceTick += 1
        save()
        let name = Personality.elevenLabsVoices.first { $0.id == id }?.name ?? "your new voice"
        appState.speech.speak("Hi, I'm \(name). How does this sound?", prefs: prefs)
    }

    private func pickPersonality(_ title: String) {
        guard let preset = Personality.presets.first(where: { $0.title == title }) else { return }
        // Picking a personality also picks the voice that fits it.
        let newVoice = Personality.applyFitting(preset, to: &prefs)
        perVoiceTick += 1
        save()
        let intro = newVoice.map { "Hi, I'm \($0). " } ?? ""
        appState.speech.speak(intro + "How does this sound?", prefs: prefs)
    }

    private var voiceAndPersonalitySection: some View {
        let voices = Personality.elevenLabsVoices
        func voiceItems(_ audience: Personality.Audience) -> [(value: String, name: String)] {
            voices.filter { $0.audience == audience }.map { ($0.id, "\($0.name), \(elevenLabsDescription($0.id) ?? "")") }
        }
        func personalityItems(_ audience: Personality.Audience) -> [(value: String, name: String)] {
            Personality.presets.filter { $0.audience == audience }.map { ($0.title, $0.title) }
        }
        // A personality made by asking for it is not in the list, but still shows.
        let custom: [KeyPopUp<String>.Group] = activePersonalityTitle == "Custom" ? [.init(items: [("Custom", "Custom")])] : []
        return VStack(alignment: .leading, spacing: 12) {
            Text("Voice and personality")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Text("Pick a voice, then a personality. Each personality chooses a voice that fits it, and each voice remembers its personality.")
                .font(.caption)
                .foregroundStyle(.secondary)

            LabeledContent("Voice") {
                KeyPopUp("Voice", selection: Binding(get: { prefs.elevenLabsVoiceID }, set: pickElevenLabsVoice),
                         groups: [.init(title: "Female voices", items: voiceItems(.female)),
                                  .init(title: "Male voices", items: voiceItems(.male))])
                    .fixedSize()
                    .followsFocus()
            }

            LabeledContent("Personality") {
                KeyPopUp("Personality", selection: Binding(get: { activePersonalityTitle }, set: pickPersonality),
                         groups: custom + [.init(title: "Everyday", items: personalityItems(.any)),
                                           .init(title: "Feminine personalities", items: personalityItems(.female)),
                                           .init(title: "Masculine personalities", items: personalityItems(.male))])
                    .fixedSize()
                    .followsFocus()
            }
        }
    }

    // MARK: - 2e. Personality for each voice

    private struct PersonalityRow: Identifiable {
        let key: String      // Personality.voiceKey form
        let name: String
        var id: String { key }
    }

    private var activeVoiceKey: String { Personality.voiceKey(for: prefs) }

    private var personalityRows: [PersonalityRow] {
        var rows: [PersonalityRow] = []
        func name(forKey key: String) -> String {
            if key.hasPrefix("eleven:") {
                let id = String(key.dropFirst(7))
                return "ElevenLabs " + (Personality.elevenLabsVoices.first { $0.id == id }?.name ?? "voice")
            }
            return voices.first { $0.id == key }?.name
                ?? AVSpeechSynthesisVoice(identifier: key)?.name ?? key
        }
        // The voice in use first, then the ElevenLabs voices (when enabled), then every
        // Apple voice that already has a personality.
        rows.append(PersonalityRow(key: activeVoiceKey, name: name(forKey: activeVoiceKey) + " (in use)"))
        if SpeechService.elevenLabsEnabled {
            for v in Personality.elevenLabsVoices where "eleven:" + v.id != activeVoiceKey {
                rows.append(PersonalityRow(key: "eleven:" + v.id, name: "ElevenLabs " + v.name))
            }
        }
        let others = voices.map(\.id).filter { Personality.stored(forVoice: $0) != nil && $0 != activeVoiceKey }
        rows += others.map { PersonalityRow(key: $0, name: name(forKey: $0)) }
        return rows
    }

    private func personalityBinding(for key: String) -> Binding<String> {
        Binding(
            get: {
                _ = perVoiceTick
                let value = Personality.stored(forVoice: key)
                    ?? (key == activeVoiceKey ? Personality.presetKey_ : "normal")
                return value.hasPrefix("custom") ? "custom" : value
            },
            set: { new in
                guard let preset = Personality.presets.first(where: { $0.key == new }) else { return }
                if key == activeVoiceKey {
                    Personality.apply(preset, to: &prefs)   // also remembers it for this voice
                    save()
                } else {
                    Personality.store(new, forVoice: key)
                }
                perVoiceTick += 1
            }
        )
    }

    private func personalityPicker(for row: PersonalityRow) -> some View {
        let options = Personality.presets(forVoiceKey: row.key)
        let current = personalityBinding(for: row.key).wrappedValue
        var items = options.map { (value: $0.key, name: $0.title) }
        // A personality set earlier (or by voice) that is not in this voice's list still shows.
        if let extra = Personality.presets.first(where: { $0.key == current }),
           !options.contains(where: { $0.key == current }) {
            items.append((extra.key, extra.title))
        }
        if current == "custom" { items.append(("custom", "Custom (set by voice)")) }
        return HStack {
            Text(row.name)
            Spacer()
            KeyPopUp("Personality for \(row.name)", selection: personalityBinding(for: row.key), items: items)
                .frame(width: 200)
                .followsFocus()
        }
    }

    private var voicePersonalitiesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Personality for each voice")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Text("Each voice has its own set of personalities that suit it, and remembers the one you pick. Switching voices brings that voice's personality with it. You can also just ask Oralis, for example \"be a wise grandpa\" or \"be a bubbly bestie\".")
                .font(.caption)
                .foregroundStyle(.secondary)

            ForEach(personalityRows) { personalityPicker(for: $0) }

            Button(showsAllVoices ? "Hide all voices" : "Show all voices") { showsAllVoices.toggle() }
                .keyReachable { showsAllVoices.toggle() }
                .accessibilityHint("Set a personality for any other installed voice")
            if showsAllVoices {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(filteredVoices.filter { v in !personalityRows.contains { $0.key == v.id } }) { v in
                        personalityPicker(for: PersonalityRow(key: v.id, name: v.name))
                    }
                }
                .padding(.top, 4)
            }
        }
        .onChange(of: prefs.voiceIdentifier) { _, _ in perVoiceTick += 1 }
    }

    // MARK: - 2d. Speed / pitch / volume sliders

    private var voiceAdjustmentsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Adjustments")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            LabeledSlider(label: "Reading speed",
                          value: $prefs.rate,
                          range: AVSpeechUtteranceMinimumSpeechRate...AVSpeechUtteranceMaximumSpeechRate,
                          leftLabel: "Slow", rightLabel: "Fast")
            .onChange(of: prefs.rate) { _, _ in previewCurrentSettings() }

            LabeledSlider(label: "Voice pitch",
                          value: $prefs.pitch,
                          range: 0.5...2.0,
                          leftLabel: "Low", rightLabel: "High")
            .onChange(of: prefs.pitch) { _, _ in previewCurrentSettings() }

            LabeledSlider(label: "Volume",
                          value: $prefs.volume,
                          range: 0.1...1.0,
                          leftLabel: "Quiet", rightLabel: "Loud")
        }
        .onChange(of: prefs) { _, _ in save() }
    }

    // MARK: - 3. Reading Settings

    private var readingSettingsSection: some View {
        VStack(alignment: .leading, spacing: 20) {

            // ── Name used in the greeting ──────────────────────────────
            VStack(alignment: .leading, spacing: 8) {
                Text("Your Name")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                TextField("Optional", text: $userName)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityLabel("Your name, optional. Oralis says it when it greets you.")
                        .followsFocus()
            }

            Divider()

            // ── Email reading order ────────────────────────────────────
            VStack(alignment: .leading, spacing: 8) {
                Text("Email Reading Order")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Text("Choose the order in which Oralis reads each email's fields aloud.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                KeyPopUp("Email reading order", selection: $prefs.emailReadOrder,
                         items: EmailReadOrder.allCases.map { ($0, $0.rawValue) })
                    .fixedSize()
                    .followsFocus()
                .onChange(of: prefs.emailReadOrder) { _, _ in save() }
            }

            Divider()

            // ── Response length ────────────────────────────────────────
            VStack(alignment: .leading, spacing: 8) {
                Text("Response Length")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Text("Controls how much Oralis speaks after a voice command.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                KeyPopUp("Response length", selection: $prefs.responseLength,
                         items: ResponseLength.allCases.map { ($0, $0.rawValue) })
                    .fixedSize()
                    .followsFocus()
                .onChange(of: prefs.responseLength) { _, _ in save() }
            }

            Divider()

            // ── Reading toggles ────────────────────────────────────────
            VStack(alignment: .leading, spacing: 8) {
                Text("Reading Behaviour")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)

                VStack(spacing: 12) {
                    Toggle("Read email summary only (AI-generated)",
                           isOn: $prefs.readEmailSummaryOnly)
                        .keyReachable { prefs.readEmailSummaryOnly.toggle() }
                        .accessibilityLabel("Ask the AI to summarize each email instead of reading the full body")

                    Toggle("Read new emails automatically on open",
                           isOn: $prefs.autoReadNewEmails)
                        .keyReachable { prefs.autoReadNewEmails.toggle() }
                        .accessibilityLabel("Automatically read each email aloud when you open it")

                    Toggle("Announce sender name",
                           isOn: $prefs.readSenderName)
                        .keyReachable { prefs.readSenderName.toggle() }
                        .accessibilityLabel("Say the sender's name before reading the email body")

                    Toggle("Announce received date",
                           isOn: $prefs.readDate)
                        .keyReachable { prefs.readDate.toggle() }
                        .accessibilityLabel("Say when the email was received")

                    Toggle("Announce batch action results",
                           isOn: $prefs.announceBatchResults)
                        .keyReachable { prefs.announceBatchResults.toggle() }
                        .accessibilityLabel("Speak a summary after bulk delete, archive, or unsubscribe")

                    Toggle("Let me talk over Oralis to interrupt it",
                           isOn: $talkOver)
                        .keyReachable { talkOver.toggle() }
                        .accessibilityLabel("Keep the microphone open while Oralis speaks so you can interrupt by talking. Turn off if background sound interrupts it.")
                }
            }
            .onChange(of: prefs) { _, _ in save() }
        }
    }

    // MARK: - 4. AI key section

    private var aiKeySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Your own Anthropic key powers voice commands, email summaries and smart replies. Create one at console.anthropic.com; you pay Anthropic directly for what you use, usually cents a day.")
                .font(.caption)
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 6) {
                Text("API Key")
                    .font(.subheadline.weight(.medium))
                HStack(spacing: 8) {
                    SecureField("sk-ant-…", text: $anthropicKey)   // hidden, so it cannot be read off a shared screen
                        .textFieldStyle(.roundedBorder)
                        .accessibilityLabel("Anthropic API key")
                        .followsFocus()
                        .onChange(of: anthropicKey) { _, new in
                            UserDefaults.standard.set(
                                new.trimmingCharacters(in: .whitespacesAndNewlines),
                                forKey: "oralis.anthropicAPIKey")
                            keySaved = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { keySaved = false }
                        }
                    if keySaved {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                            .transition(.scale)
                    }
                }
                if anthropicKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Label("No key — voice commands won't work until you add one.",
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                } else {
                    Label("Your Anthropic key is saved. It is hidden here.", systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("ElevenLabs API Key (optional)")
                    .font(.subheadline.weight(.medium))
                Text("Add your own ElevenLabs key to use their natural voices. Their free plan includes monthly credits, and you pay ElevenLabs directly if you use more. Without a key, Oralis uses the voices built into your Mac.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                SecureField("Paste your ElevenLabs key", text: $elevenLabsKey)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityLabel("ElevenLabs API key, optional")
                        .followsFocus()
                    .onChange(of: elevenLabsKey) { _, new in
                        UserDefaults.standard.set(new.trimmingCharacters(in: .whitespacesAndNewlines),
                                                  forKey: "oralis.elevenLabsAPIKey")
                        perVoiceTick += 1   // shows the ElevenLabs voice menus once a key exists
                    }
                if !elevenLabsKey.isEmpty {
                    Label("ElevenLabs voices are now available under Voice and personality.",
                          systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.green)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Workspace ID")
                    .font(.subheadline.weight(.medium))
                HStack {
                    TextField("wrkspc_…", text: $anthropicWorkspace)
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: .infinity, minHeight: 22)
                        .accessibilityLabel("Anthropic workspace ID")
                        .followsFocus()
                        .onChange(of: anthropicWorkspace) { _, new in
                            UserDefaults.standard.set(
                                new.trimmingCharacters(in: .whitespacesAndNewlines),
                                forKey: "oralis.anthropicWorkspaceID")
                        }
                }
                Text("Required for workspace API keys (sk-ant-usr-…). Find it at console.anthropic.com → Settings → Workspaces.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Button(action: openKeyPage) {
                Label("Get an API key at console.anthropic.com…", systemImage: "arrow.up.right.square")
                    .font(.callout)
            }
            .buttonStyle(.plain)
            .keyReachable(openKeyPage)
            .foregroundStyle(Color.accentColor)
        }
    }

    // MARK: - Shared picker label

    private func menuPickerLabel(_ title: String, subtitle: String? = nil) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.medium)
                if let sub = subtitle, !sub.isEmpty {
                    Text(sub).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Image(systemName: "chevron.up.chevron.down")
                .font(.caption).foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(Color.secondary.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    // MARK: - Helpers

    private func openVoiceDownloads() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.universalaccess")!)
    }

    private func openKeyPage() {
        NSWorkspace.shared.open(URL(string: "https://console.anthropic.com/settings/keys")!)
    }

    private func previewVoice(id: String) {
        var p = prefs; p.voiceIdentifier = id
        appState.speech.speak(previewText, prefs: p)
        isPreviewing = true
    }

    private func previewCurrentSettings() {
        guard !previewText.isEmpty else { return }
        appState.speech.speak(previewText, prefs: prefs)
        isPreviewing = true
    }

    private func previewElevenLabs(_ voiceID: String) {
        var p = prefs; p.useElevenLabs = true; p.elevenLabsVoiceID = voiceID
        let name = elevenLabsVoices.first(where: { $0.id == voiceID })?.name ?? "this voice"
        appState.speech.speak("Hi, I'm \(name).", prefs: p)
        isPreviewing = true
    }

    private func save() {
        appState.speech.preferences = prefs
        VoicePreferencesStore.shared.current = prefs
    }
}

// MARK: - Labelled slider

struct LabeledSlider: View {
    let label: String
    @Binding var value: Float
    let range: ClosedRange<Float>
    let leftLabel: String
    let rightLabel: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.subheadline)
            HStack {
                Text(leftLabel).font(.caption).foregroundStyle(.secondary)
                KeySlider(label: label, value: $value, range: range)
                    .followsFocus()
                Text(rightLabel).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
