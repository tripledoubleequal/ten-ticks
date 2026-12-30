import SwiftUI

struct SplashCoverView: View {
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if UIImage(named: "BrandCover") != nil {
                Image("BrandCover")
                    .resizable()
                    .scaledToFill()
                    .ignoresSafeArea()
            } else {
                VStack(spacing: 16) {
                    Text("Ten Ticks")
                        .font(.largeTitle.bold())
                        .foregroundColor(.white)
                    Text("四爪鱼 · 爪系列")
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.7))
                }
            }
        }
    }
}
