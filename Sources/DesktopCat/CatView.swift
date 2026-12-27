import SwiftUI

/// Ana kedi view'ı. Sprite tabanlı CatDrawingView'ı barındırır.
struct CatView: View {
    @ObservedObject var viewModel: CatViewModel
    
    var body: some View {
        ZStack {
            CatDrawingView(viewModel: viewModel)
        }
    }
}
