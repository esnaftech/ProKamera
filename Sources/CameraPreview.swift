import AVFoundation
import SwiftUI

/// Canlı vizör: altta sistem vizörü, üstünde efektli kareler. Dokun: odakla. Uzun bas: odağı kilitle.
struct CameraPreview: UIViewRepresentable {
    let engine: CameraEngine
    let crop: CGFloat
    /// Kamera değiştiğinde eski kare silinsin diye.
    let resetKey: String
    let onSubject: (Bool) -> Void
    let onFocus: (CGPoint, Bool) -> Void

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = engine.session
        view.previewLayer.videoGravity = .resizeAspectFill
        view.onSubject = onSubject
        engine.attach(previewLayer: view.previewLayer)
        engine.setFrameHandler { [weak view] image, hasSubject in
            DispatchQueue.main.async { view?.show(image, hasSubject: hasSubject) }
        }
        return view
    }

    func updateUIView(_ view: PreviewView, context: Context) {
        view.crop = crop
        view.onFocus = onFocus
        view.onSubject = onSubject
        view.reset(key: resetKey)
    }
}

final class PreviewView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }

    var onFocus: ((CGPoint, Bool) -> Void)?
    var onSubject: ((Bool) -> Void)?
    var crop: CGFloat = 1
    private var key = ""
    private var hadSubject = true
    private let frameView = UIImageView()
    private let marker = UIView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        frameView.contentMode = .scaleAspectFill
        frameView.clipsToBounds = true
        addSubview(frameView)
        marker.layer.borderColor = UIColor.systemYellow.cgColor
        marker.alpha = 0
        marker.isUserInteractionEnabled = false
        addSubview(marker)
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
        addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(pressed)))
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) kullanılmıyor")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        frameView.frame = bounds
    }

    func show(_ image: UIImage, hasSubject: Bool) {
        frameView.image = image
        if hasSubject != hadSubject {
            hadSubject = hasSubject
            onSubject?(hasSubject)
        }
    }

    func reset(key newKey: String) {
        guard newKey != key else { return }
        key = newKey
        frameView.image = nil
    }

    @objc private func tapped(_ gesture: UITapGestureRecognizer) {
        focusCamera(at: gesture.location(in: self), lock: false)
    }

    @objc private func pressed(_ gesture: UILongPressGestureRecognizer) {
        if gesture.state == .began { focusCamera(at: gesture.location(in: self), lock: true) }
    }

    private func focusCamera(at point: CGPoint, lock: Bool) {
        // Kırpılmış görüntüdeki noktayı tam sensör görüntüsüne çevir.
        let real = CGPoint(x: bounds.midX + (point.x - bounds.midX) / crop,
                           y: bounds.midY + (point.y - bounds.midY) / crop)
        onFocus?(previewLayer.captureDevicePointConverted(fromLayerPoint: real), lock)

        let side: CGFloat = 72
        marker.layer.removeAllAnimations()
        marker.frame = CGRect(x: point.x - side / 2, y: point.y - side / 2, width: side, height: side)
        marker.layer.borderWidth = lock ? 3 : 1.5
        marker.alpha = 1
        UIView.animate(withDuration: 0.4, delay: 0.9, options: [.allowUserInteraction]) {
            self.marker.alpha = 0
        }
    }
}
