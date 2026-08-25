import SwiftUI

/// Ana kedi view'ı. Sprite tabanlı CatDrawingView'ı barındırır.
struct CatView: View {
    @ObservedObject var viewModel: CatViewModel
    
    var body: some View {
        ZStack {
            CatDrawingView(
                state: viewModel.state,
                vibrationOffset: viewModel.vibrationOffset,
                playBounceOffset: viewModel.playBounceOffset,
                breatheScale: viewModel.breatheScale,
                typingOffset: viewModel.typingOffset,
                shakeOffset: viewModel.shakeOffset,
                headTurnDirection: viewModel.headTurnDirection,
                laptopFlyProgress: viewModel.laptopFlyProgress,
                laptopRotation: viewModel.laptopRotation,
                viewModel: viewModel
            )
        }
        .animation(.easeInOut(duration: 0.3), value: viewModel.state)
    }
}
