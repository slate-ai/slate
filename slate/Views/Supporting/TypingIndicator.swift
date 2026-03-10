import SwiftUI
import DotLottie

struct TypingIndicator: View {
    @State private var animationOffset: CGFloat = 0
    @State private var dotCount = 0
    @State private var timer: Timer?
    
    let message: String
    
    init(message: String = "Typing") {
        self.message = message
    }
    
    var typingAnimation: some View {
        DotLottieAnimation(fileName: "typing", config: AnimationConfig(autoplay: true, loop: true)).view()
    }
    
    var animatedTypingText: String {
        let dots = String(repeating: ".", count: dotCount)
        return message + dots
    }
    
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 0) {
                typingAnimation
                    .frame(width: 72, height: 72)
                // Text(animatedTypingText)
                //     .font(.system(size: 18, weight: .medium, design: .default))
                //     .foregroundColor(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .onAppear {
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
                animationOffset = .pi * 2
            }
            
            // Start the dot animation timer
            timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { _ in
                withAnimation(.easeInOut(duration: 0.2)) {
                    dotCount = (dotCount + 1) % 4
                }
            }
        }
        .onDisappear {
            timer?.invalidate()
            timer = nil
        }
    }
}

#Preview {
    TypingIndicator()
}
