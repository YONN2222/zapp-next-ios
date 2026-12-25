import SwiftUI

struct LaunchAnimationView: View {
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var pulse = false

    var body: some View {
        VStack(spacing: 18) {
            iconPulseLayer
            Text("app_name").font(.barlow(.largeTitle)).foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.zappBackground)
        .onAppear { pulse = !reducesMotion }
    }

    private var iconPulseLayer: some View {
        ZStack {
            Circle()
                .fill(.white.opacity(0.08))
                .frame(width: 240, height: 240)
                .scaleEffect(pulse ? 1.06 : 0.94)
                .blur(radius: 24)
                .animation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true), value: pulse)

            ZappMark(size: 140)
                .foregroundStyle(.white)
                .scaleEffect(pulse ? 1.0 : 0.92)
                .shadow(color: .black.opacity(0.6), radius: 18, x: 0, y: 18)
                .animation(.spring(response: 0.9, dampingFraction: 0.8, blendDuration: 0.4).repeatForever(autoreverses: true), value: pulse)
        }
    }
}

#if DEBUG
struct LaunchAnimationView_Previews: PreviewProvider {
    static var previews: some View {
        LaunchAnimationView()
    }
}
#endif
