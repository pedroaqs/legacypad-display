import UIKit

final class DisplayViewController: UIViewController {
    private let server = TCPServer()
    private let decoder = H264DisplayDecoder()
    private let statusLabel = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        layoutDisplayLayer()
        view.layer.addSublayer(decoder.displayLayer)

        statusLabel.textColor = .white
        statusLabel.font = .systemFont(ofSize: 24, weight: .medium)
        statusLabel.textAlignment = .center
        statusLabel.numberOfLines = 0
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(statusLabel)
        NSLayoutConstraint.activate([
            statusLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            statusLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            statusLabel.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 40),
            statusLabel.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -40)
        ])

        server.onStatus = { [weak self] text in
            self?.statusLabel.text = text
            self?.statusLabel.alpha = text.hasPrefix("Recibiendo") ? 0 : 1
            if !text.hasPrefix("Recibiendo") { self?.decoder.flush() }
        }
        server.onPacket = { [weak self] type, flags, payload in
            switch type {
            case .videoConfiguration: self?.decoder.configure(payload)
            case .videoFrame: self?.decoder.decode(payload, keyFrame: flags & 1 == 1)
            }
        }
        statusLabel.text = "Conecta el cable Lightning al Mac"
        server.start()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        layoutDisplayLayer()
    }

    private func layoutDisplayLayer() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        decoder.displayLayer.contentsScale = UIScreen.main.scale
        decoder.displayLayer.frame = view.bounds
        CATransaction.commit()
    }

    override var prefersStatusBarHidden: Bool { true }
    override var shouldAutorotate: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }

    deinit { server.stop() }
}
