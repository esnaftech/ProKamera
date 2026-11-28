import SwiftUI

/// Çekilen fotoğrafı incele: iki parmakla yakınlaştır, basılı tutarak orijinalle karşılaştır.
struct ReviewView: View {
    let image: UIImage?
    let original: UIImage?
    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1
    @State private var baseScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var baseOffset: CGSize = .zero
    @State private var showingOriginal = false

    init(image: UIImage?, original: UIImage?) {
        self.image = image
        self.original = original
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let shown = showingOriginal ? (original ?? image) : image {
                Image(uiImage: shown)
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(scale)
                    .offset(offset)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(drag)
                    .simultaneousGesture(magnify)
                    .onTapGesture(count: 2) {
                        withAnimation {
                            if scale > 1 { reset() } else { scale = 3; baseScale = 3 }
                        }
                    }
            }
            VStack {
                HStack {
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.title3.bold())
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .background(.black.opacity(0.6), in: Circle())
                    }
                }
                .padding()
                Spacer()
                if original != nil {
                    Text(showingOriginal ? "ORİJİNAL" : "Basılı tut: orijinal")
                        .font(.subheadline.bold())
                        .foregroundStyle(showingOriginal ? Color.black : Color.white)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 14)
                        .background(showingOriginal ? Color.yellow : Color.white.opacity(0.18), in: Capsule())
                        .onLongPressGesture(minimumDuration: 60) {
                        } onPressingChanged: { pressing in
                            showingOriginal = pressing
                        }
                        .padding(.bottom, 24)
                }
            }
        }
    }

    private var magnify: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                scale = min(max(baseScale * value.magnification, 1), 8)
            }
            .onEnded { _ in
                baseScale = scale
                if scale == 1 { reset() }
            }
    }

    private var drag: some Gesture {
        DragGesture()
            .onChanged { value in
                guard scale > 1 else { return }
                offset = CGSize(width: baseOffset.width + value.translation.width,
                                height: baseOffset.height + value.translation.height)
            }
            .onEnded { _ in baseOffset = offset }
    }

    private func reset() {
        scale = 1
        baseScale = 1
        offset = .zero
        baseOffset = .zero
    }
}
