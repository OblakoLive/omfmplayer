import SwiftUI

struct RadioSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @AppStorage("appearance") private var appearance = AppearanceMode.system.rawValue
    private var palette: RadioPalette { RadioPalette(scheme) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    VStack(alignment: .leading, spacing: 9) {
                        Text("Внешний вид")
                            .font(.title2.weight(.semibold))
                            .tracking(-0.3)
                            .foregroundStyle(palette.text)
                        Text("Выберите свою тему или доверьтесь настройкам iPhone.")
                            .font(.subheadline)
                            .foregroundStyle(palette.secondary)
                    }
                    VStack(spacing: 10) {
                        ForEach(AppearanceMode.allCases) { mode in
                            appearanceRow(mode)
                        }
                    }
                    NavigationLink {
                        CreditsView()
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "info.circle").font(.title3)
                            Text("О приложении").font(.headline)
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(palette.text)
                        .padding(20)
                        .frame(maxWidth: .infinity, minHeight: 62)
                        .softSurface(radius: 20)
                    }
                    .buttonStyle(.plain)
                }
                .padding(28)
                .frame(maxWidth: 576)
                .frame(maxWidth: .infinity)
            }
            .background { RadioBackground() }
            .navigationTitle("Настройки")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") { dismiss() }
                        .font(.body.weight(.semibold))
                        .accessibilityIdentifier("settings-done")
                }
            }
        }
        .tint(palette.accentText)
        .preferredColorScheme((AppearanceMode(rawValue: appearance) ?? .system).colorScheme)
    }

    private func appearanceRow(_ mode: AppearanceMode) -> some View {
        let selected = appearance == mode.rawValue
        return Button {
            RadioFeedback.selection()
            appearance = mode.rawValue
        } label: {
            HStack(spacing: 14) {
                Image(systemName: mode.symbol)
                    .font(.system(size: 22, weight: .regular))
                    .frame(width: 30)
                Text(mode.title).font(.body.weight(.medium))
                Spacer(minLength: 8)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22, weight: .regular))
                    .foregroundStyle(selected ? palette.accentText : palette.secondary)
            }
            .foregroundStyle(palette.text)
            .padding(.horizontal, 18)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity, minHeight: 66)
            .softSurface(radius: 18, inset: selected)
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(mode.title)
        .accessibilityValue(selected ? "Выбрана" : "")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("appearance-\(mode.rawValue)")
    }
}
