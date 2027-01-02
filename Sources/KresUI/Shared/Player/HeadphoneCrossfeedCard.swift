import RushCore
import SwiftUI

struct HeadphoneCrossfeedCard: View {
    @Bindable var engine: DualDeckAudioEngine

    private var isSpeakerOutput: Bool {
        AudioDeviceProfileManager.shared.activeDevice?.isSpeakerLike == true
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Headphone Crossfeed")
                        .font(.kres(13, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(engine.dspSettings.crossfeed.subtitle)
                        .font(.kres(11))
                        .foregroundStyle(RushTheme.secondaryText)
                }
                Spacer()
                if isSpeakerOutput && engine.dspSettings.crossfeed != .off {
                    Text("Best on headphones")
                        .font(.kres(10, weight: .semibold))
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.orange.opacity(0.16), in: Capsule())
                }
            }

            Picker("Headphone Crossfeed", selection: $engine.dspSettings.crossfeed) {
                ForEach(CrossfeedPreset.allCases) { preset in
                    Text(LocalizedStringKey(preset.rawValue)).tag(preset)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityLabel("Headphone Crossfeed")
        }
        .padding(14)
        .rushElevatedCard(cornerRadius: 12)
    }
}
