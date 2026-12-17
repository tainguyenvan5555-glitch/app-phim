import UIKit
import AVFoundation

final class DetailHeader: UIView {
    let poster = UIImageView()
    let title = UILabel()
    let origin = UILabel()
    let info = UILabel()
    let desc = UILabel()
    private let pad: CGFloat = 12
    private let posterW: CGFloat = 100
    private let posterH: CGFloat = 150

    override init(frame: CGRect) {
        super.init(frame: frame)
        poster.contentMode = .scaleAspectFill
        poster.clipsToBounds = true
        poster.backgroundColor = Theme.card
        title.font = UIFont.boldSystemFont(ofSize: 18)
        title.textColor = .white
        origin.font = UIFont.systemFont(ofSize: 13)
        origin.textColor = Theme.dim
        info.font = UIFont.systemFont(ofSize: 13)
        info.textColor = Theme.accent
        desc.font = UIFont.systemFont(ofSize: 14)
        desc.textColor = UIColor(white: 0.85, alpha: 1)
        for l in [title, origin, info, desc] { l.numberOfLines = 0 }
        for v in [poster, title, origin, info, desc] as [UIView] { addSubview(v) }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func height(of label: UILabel, width: CGFloat) -> CGFloat {
        guard let t = label.text, !t.isEmpty else { return 0 }
        return ceil(label.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height)
    }

    @discardableResult
    func fit(width: CGFloat) -> CGFloat {
        poster.frame = CGRect(x: pad, y: pad, width: posterW, height: posterH)
        let tx = pad + posterW + pad
        let tw = max(width - tx - pad, 50)
        var y = pad
        for l in [title, origin, info] {
            let h = height(of: l, width: tw)
            l.frame = CGRect(x: tx, y: y, width: tw, height: h)
            if h > 0 { y += h + 6 }
        }
        y = max(y, pad + posterH) + 10
        let dw = width - pad * 2
        let dh = height(of: desc, width: dw)
        desc.frame = CGRect(x: pad, y: y, width: dw, height: dh)
        let total = y + dh + pad
        frame = CGRect(x: 0, y: 0, width: width, height: total)
        return total
    }
}

final class DetailViewController: UIViewController {
    private let movie: Movie
    private var detail: Detail?
    private let table = UITableView(frame: .zero, style: .plain)
    private let header = DetailHeader()
    private let spinner = UIActivityIndicatorView(style: .white)
    private var lastWidth: CGFloat = 0
    private var task: URLSessionDataTask?

    init(movie: Movie) {
        self.movie = movie
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit { task?.cancel() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.bg

        table.frame = view.bounds
        table.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        table.backgroundColor = .clear
        table.separatorColor = Theme.separator
        table.dataSource = self
        table.delegate = self
        view.addSubview(table)

        header.title.text = movie.name
        header.origin.text = movie.originName
        header.info.text = [movie.year.map { "\($0)" } ?? "", movie.episodeCurrent, movie.quality, movie.lang]
            .filter { !$0.isEmpty }.joined(separator: " • ")
        if let u = movie.listImage {
            ImageLoader.shared.load(u, maxPixel: 360) { [weak self] img in self?.header.poster.image = img }
        }
        table.tableHeaderView = header

        spinner.hidesWhenStopped = true
        spinner.center = CGPoint(x: view.bounds.midX, y: view.bounds.height * 0.7)
        spinner.autoresizingMask = [.flexibleLeftMargin, .flexibleRightMargin, .flexibleTopMargin, .flexibleBottomMargin]
        view.addSubview(spinner)

        load()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let w = table.bounds.width
        if w != lastWidth {
            lastWidth = w
            relayoutHeader()
        }
    }

    private func relayoutHeader() {
        header.fit(width: table.bounds.width)
        table.tableHeaderView = header
    }

    private func load() {
        spinner.startAnimating()
        task = API.run(API.detail(movie.slug), parse: API.parseDetail) { [weak self] result in
            guard let self = self else { return }
            self.spinner.stopAnimating()
            switch result {
            case .success(let d):
                self.detail = d
                self.header.info.text = d.info
                self.header.desc.text = d.servers.isEmpty ? d.content + "\n\nChưa có tập phim." : d.content
            case .failure:
                self.header.desc.text = "Không tải được thông tin phim. Hãy quay lại và thử lại."
            }
            self.relayoutHeader()
            self.table.reloadData()
        }
    }

    private func key(_ ip: IndexPath) -> String { return "\(movie.slug)|\(ip.section)|\(ip.row)" }

    private func play(_ ip: IndexPath) {
        guard let ep = detail?.servers[ip.section].episodes[ip.row] else { return }
        guard let url = ep.url else {
            let a = UIAlertController(title: nil, message: "Tập này không có luồng m3u8.", preferredStyle: .alert)
            a.addAction(UIAlertAction(title: "OK", style: .default))
            present(a, animated: true)
            return
        }
        let k = key(ip)
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback, options: [])

        let item = AVPlayerItem(url: url)
        item.preferredForwardBufferDuration = 20
        let player = AVPlayer(playerItem: item)
        let start = History.get(k)
        if start > 5 { player.seek(to: CMTime(seconds: start, preferredTimescale: 600)) }
        let observer = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 15, preferredTimescale: 1),
                                                      queue: .main) { t in History.set(k, t.seconds) }

        let vc = PlayerViewController()
        vc.player = player
        vc.onClose = { [weak self, weak player] in
            guard let player = player else { return }
            let pos = player.currentTime().seconds
            let dur = player.currentItem?.duration.seconds ?? 0
            History.set(k, (dur.isFinite && dur > 0 && pos > dur - 30) ? 0 : pos)
            player.removeTimeObserver(observer)
            player.pause()
            player.replaceCurrentItem(with: nil)
            self?.table.reloadData()
        }
        present(vc, animated: true) { player.play() }
    }
}

extension DetailViewController: UITableViewDataSource, UITableViewDelegate {
    func numberOfSections(in tableView: UITableView) -> Int { return detail?.servers.count ?? 0 }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return detail?.servers[section].episodes.count ?? 0
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        return detail?.servers[section].name
    }

    func tableView(_ tableView: UITableView, willDisplayHeaderView view: UIView, forSection section: Int) {
        if let h = view as? UITableViewHeaderFooterView {
            h.textLabel?.textColor = Theme.accent
            h.contentView.backgroundColor = Theme.bg
        }
    }

    func tableView(_ tableView: UITableView, cellForRowAt ip: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "ep")
            ?? UITableViewCell(style: .value1, reuseIdentifier: "ep")
        cell.backgroundColor = Theme.card
        cell.textLabel?.textColor = .white
        cell.detailTextLabel?.textColor = Theme.accent
        cell.accessoryType = .disclosureIndicator
        cell.textLabel?.text = detail?.servers[ip.section].episodes[ip.row].name
        let pos = History.get(key(ip))
        cell.detailTextLabel?.text = pos > 5 ? "Xem tiếp " + History.format(pos) : nil
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt ip: IndexPath) {
        tableView.deselectRow(at: ip, animated: true)
        play(ip)
    }
}
