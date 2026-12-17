import AVKit

/// Trình phát hệ thống: giải mã phần cứng HLS, ít tốn pin nhất.
final class PlayerViewController: AVPlayerViewController {
    var onClose: (() -> Void)?

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isBeingDismissed { onClose?() }
    }
}

/// Nhớ vị trí xem dở (UserDefaults, rất nhẹ).
enum History {
    static func get(_ key: String) -> Double {
        return UserDefaults.standard.double(forKey: "p." + key)
    }

    static func set(_ key: String, _ seconds: Double) {
        guard seconds.isFinite else { return }
        if seconds < 5 { UserDefaults.standard.removeObject(forKey: "p." + key) }
        else { UserDefaults.standard.set(seconds, forKey: "p." + key) }
    }

    static func format(_ s: Double) -> String {
        let t = Int(s)
        let h = t / 3600, m = (t % 3600) / 60, sec = t % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
    }
}
