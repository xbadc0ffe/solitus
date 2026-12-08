import SwiftUI

/// Shown instead of the app when the store cannot be opened (DESIGN.md 14).
///
/// It says that nothing has been deleted and shows the error, the store's
/// place and the app version, so a tester can send a screenshot. It offers
/// no way into the app: there is no store to log into. It uses no model
/// container and sets its own design environment, since `RootView` is not
/// there to do it.
struct StoreFailureView: View {
    let failure: StoreFailure

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorSchemeContrast) private var contrast

    private var theme: SLTheme {
        SLTheme.darkTinted(
            hex: SLPalette.defaultTintHex,
            dynamicTypeSize: dynamicTypeSize,
            increasedContrast: contrast == .increased
        )
    }

    var body: some View {
        SLScreen {
            VStack(alignment: .leading, spacing: theme.metrics.panelSpacing) {
                Text("Your data could not be opened")
                    .font(theme.font(.header))
                    .foregroundStyle(theme.palette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
                    .padding(.top, 12)
                    .accessibilityAddTraits(.isHeader)

                SLGroup("Nothing has been deleted") {
                    Text("Solitus could not open the file that holds your tasks and history, so it has stopped here instead of starting empty.")
                        .font(theme.font(.body))
                        .foregroundStyle(theme.palette.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    SLNote("The file is still on this device, untouched. Nothing is written to it, or anywhere else, while this screen shows.")
                }

                SLGroup("What to do") {
                    SLNote("Take a screenshot of this screen and send it with your TestFlight feedback. Then close Solitus and open it again. If this screen comes back, a fixed version will be needed to open the file.")
                }

                SLGroup("Details") {
                    detail("Version", AppVersion.text)
                    detail("Error", failure.message)
                    detail("Store", failure.location.name)
                    detail("File", failure.path)
                }
            }
        }
        .slDesign(theme: theme, surfaceStyle: .flat, tilt: .zero)
        // OPEN: 12.5 there is no light theme yet, so the app is always dark.
        .preferredColorScheme(.dark)
    }

    private func detail(_ name: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name)
                .font(theme.font(.secondary))
                .foregroundStyle(theme.palette.textSecondary)
            Text(value)
                .font(theme.font(.secondary).monospaced())
                .foregroundStyle(theme.palette.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
