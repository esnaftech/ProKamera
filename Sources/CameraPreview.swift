import AVFoundation
import SwiftUI

/// Canlı vizör. Dokun: odakla. Uzun bas: odağı kilitle.
struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    let scale: CGFloat
    let onFocus: (CGPoint, Bool) -> Void

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ view: PreviewView, context: Context) {
        view.scale = scale
        view.onFocus = onFocus
    }
}

final class PreviewView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }

    var onFocus: ((CGPoint, Bool) -> Void)?
    var scale: CGFloat = 1
    private let marker = UIView()

    override init(frame: CGRect) {
        super.init(frame: frame)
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

    /// Büyütülmüş vizörün ekran dışında kalan kısmı üstteki düğmelerin dokunuşunu yutmasın.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        let inset = (1 - 1 / max(scale, 1)) / 2
        return bounds.insetBy(dx: bounds.width * inset, dy: bounds.height * inset).contains(point)
    }

    @objc private func tapped(_ gesture: UITapGestureRecognizer) {
        focusCamera(at: gesture.location(in: self), lock: false)
    }

    @objc private func pressed(_ gesture: UILongPressGestureRecognizer) {
        if gesture.state == .began { focusCamera(at: gesture.location(in: self), lock: true) }
    }

    private func focusCamera(at point: CGPoint, lock: Bool) {
        onFocus?(previewLayer.captureDevicePointConverted(fromLayerPoint: point), lock)

        let side = 72 / scale
        marker.layer.removeAllAnimations()
        marker.frame = CGRect(x: point.x - side / 2, y: point.y - side / 2, width: side, height: side)
        marker.layer.borderWidth = (lock ? 3 : 1.5) / scale
        marker.alpha = 1
        UIView.animate(withDuration: 0.4, delay: 0.9, options: [.allowUserInteraction]) {
            self.marker.alpha = 0
        }
    }
}
