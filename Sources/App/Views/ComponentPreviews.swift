import SwiftUI
import Domain

// MARK: - Component Previews
// Preview all UI components in one place

// MARK: - Provider Icons Preview

#Preview("Provider Icons") {
    let theme = DarkTheme()
    return HStack(spacing: 40) {
        VStack(spacing: 8) {
            ProviderIconView(providerId: "claude", size: 32)
            Text("Claude")
                .font(.caption)
                .foregroundStyle(.white)
        }
        VStack(spacing: 8) {
            ProviderIconView(providerId: "codex", size: 32)
            Text("Codex")
                .font(.caption)
                .foregroundStyle(.white)
        }
        VStack(spacing: 8) {
            ProviderIconView(providerId: "gemini", size: 32)
            Text("Gemini")
                .font(.caption)
                .foregroundStyle(.white)
        }
        VStack(spacing: 8) {
            ProviderIconView(providerId: "zai", size: 32)
            Text("Z.ai")
                .font(.caption)
                .foregroundStyle(.white)
        }
    }
    .padding(40)
    .background(theme.backgroundGradient)
}


#Preview("Status Badges") {
    let theme = DarkTheme()
    return VStack(spacing: 16) {
        HStack(spacing: 12) {
            Text("HEALTHY").badge(theme.statusHealthy)
            Text("WARNING").badge(theme.statusWarning)
            Text("CRITICAL").badge(theme.statusCritical)
            Text("EMPTY").badge(theme.statusDepleted)
        }
    }
    .padding(40)
    .background(theme.backgroundGradient)
}


#Preview("Glass Cards") {
    VStack(spacing: 16) {
        Text("Glass Card Style")
            .font(.headline)
            .foregroundStyle(.white)
            .glassCard()

        HStack {
            Image(systemName: "person.circle.fill")
            Text("user@example.com")
            Spacer()
            Text("Just now")
                .foregroundStyle(.secondary)
        }
        .font(.caption)
        .foregroundStyle(.white)
        .glassCard(cornerRadius: 12, padding: 10)
    }
    .padding(40)
    .frame(width: 300)
    .background(DarkTheme().backgroundGradient)
}


#Preview("Theme Colors") {
    let theme = DarkTheme()
    return VStack(spacing: 20) {
        Text("Provider Colors")
            .font(.headline)
            .foregroundStyle(.white)

        HStack(spacing: 20) {
            VStack {
                Circle().fill(ProviderVisualIdentityLookup.color(for: "claude", scheme: .dark)).frame(width: 40, height: 40)
                Text("Claude").font(.caption).foregroundStyle(.white)
            }
            VStack {
                Circle().fill(ProviderVisualIdentityLookup.color(for: "codex", scheme: .dark)).frame(width: 40, height: 40)
                Text("Codex").font(.caption).foregroundStyle(.white)
            }
            VStack {
                Circle().fill(ProviderVisualIdentityLookup.color(for: "gemini", scheme: .dark)).frame(width: 40, height: 40)
                Text("Gemini").font(.caption).foregroundStyle(.white)
            }
            VStack {
                Circle().fill(ProviderVisualIdentityLookup.color(for: "zai", scheme: .dark)).frame(width: 40, height: 40)
                Text("Z.ai").font(.caption).foregroundStyle(.white)
            }
        }

        Text("Status Colors")
            .font(.headline)
            .foregroundStyle(.white)

        HStack(spacing: 20) {
            VStack {
                Circle().fill(theme.statusHealthy).frame(width: 40, height: 40)
                Text("Healthy").font(.caption).foregroundStyle(.white)
            }
            VStack {
                Circle().fill(theme.statusWarning).frame(width: 40, height: 40)
                Text("Warning").font(.caption).foregroundStyle(.white)
            }
            VStack {
                Circle().fill(theme.statusCritical).frame(width: 40, height: 40)
                Text("Critical").font(.caption).foregroundStyle(.white)
            }
            VStack {
                Circle().fill(theme.statusDepleted).frame(width: 40, height: 40)
                Text("Depleted").font(.caption).foregroundStyle(.white)
            }
        }
    }
    .padding(40)
    .background(theme.backgroundGradient)
}

#Preview("Account Card") {
    AccountCard(name: "Client", plan: "Max 20x", status: nil, state: .loading, columns: [], readings: [], signIn: {}, open: {})
        .padding(14)
        .frame(width: AySize.popoverWidth)
        .background(BlockTheme.ay.backgroundGradient)
}
