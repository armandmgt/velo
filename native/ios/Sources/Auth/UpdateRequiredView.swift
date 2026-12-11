import SwiftUI

/// Shown when the server answers 426: this build reads JSON the server no
/// longer serves.
struct UpdateRequiredView: View {
    /// The app ships through TestFlight until the App Store release (#86), so
    /// the update lives there.
    static let updateURL = URL(string: "itms-beta://")!

    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "arrow.down.app")
                .font(.system(size: 48))
                .foregroundStyle(.tint)
            Text("Mise à jour nécessaire")
                .font(.title2.bold())
            Text("Cette version de l'application n'est plus prise en charge. Mettez-la à jour pour continuer.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Button("Mettre à jour") { openURL(Self.updateURL) }
                .buttonStyle(.borderedProminent)
        }
        .padding(32)
    }
}
