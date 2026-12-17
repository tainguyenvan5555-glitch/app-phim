import UIKit

final class PosterCell: UICollectionViewCell {
    static let id = "PosterCell"
    private let imageView = UIImageView()
    private let titleLabel = UILabel()
    private let badge = UILabel()
    private var task: URLSessionDataTask?
    private var url: URL?

    override init(frame: CGRect) {
        super.init(frame: frame)
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.backgroundColor = Theme.card
        titleLabel.font = UIFont.systemFont(ofSize: 12)
        titleLabel.textColor = .white
        titleLabel.numberOfLines = 2
        badge.font = UIFont.boldSystemFont(ofSize: 10)
        badge.textColor = .black
        badge.backgroundColor = Theme.accent
        badge.textAlignment = .center
        contentView.addSubview(imageView)
        contentView.addSubview(titleLabel)
        contentView.addSubview(badge)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(_ m: Movie) {
        titleLabel.text = m.name
        badge.text = m.episodeCurrent
        badge.isHidden = m.episodeCurrent.isEmpty
        task?.cancel()
        imageView.image = nil
        url = m.listImage
        if let u = url {
            task = ImageLoader.shared.load(u, maxPixel: 360) { [weak self] img in
                guard let self = self, self.url == u else { return }
                self.imageView.image = img
            }
        }
        setNeedsLayout()
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        task?.cancel()
        url = nil
        imageView.image = nil
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = contentView.bounds.width
        imageView.frame = CGRect(x: 0, y: 0, width: w, height: w * 1.5)
        titleLabel.frame = CGRect(x: 2, y: w * 1.5 + 4, width: w - 4, height: 32)
        if !badge.isHidden {
            let s = badge.sizeThatFits(CGSize(width: w, height: 16))
            badge.frame = CGRect(x: 4, y: 4, width: min(s.width + 8, w - 8), height: 16)
        }
    }
}

final class ListViewController: UIViewController {
    private let segmented = UISegmentedControl(items: ["Mới", "Bộ", "Lẻ", "Hoạt hình"])
    private let search = UISearchController(searchResultsController: nil)
    private let flow = UICollectionViewFlowLayout()
    private lazy var collection = UICollectionView(frame: .zero, collectionViewLayout: flow)
    private let refresh = UIRefreshControl()
    private let spinner = UIActivityIndicatorView(style: .white)
    private let message = UILabel()

    private var keyword: String?
    private var movies: [Movie] = []
    private var page = 0
    private var loading = false
    private var reachedEnd = false
    private var generation = 0
    private var task: URLSessionDataTask?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.bg

        segmented.selectedSegmentIndex = 0
        segmented.tintColor = Theme.accent
        segmented.addTarget(self, action: #selector(feedChanged), for: .valueChanged)
        navigationItem.titleView = segmented

        search.searchBar.delegate = self
        search.searchBar.placeholder = "Tìm phim"
        search.searchBar.barStyle = .black
        search.obscuresBackgroundDuringPresentation = false
        navigationItem.searchController = search
        navigationItem.hidesSearchBarWhenScrolling = true
        definesPresentationContext = true

        flow.minimumInteritemSpacing = 8
        flow.minimumLineSpacing = 10
        flow.sectionInset = UIEdgeInsets(top: 8, left: 8, bottom: 12, right: 8)

        collection.frame = view.bounds
        collection.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        collection.backgroundColor = .clear
        collection.alwaysBounceVertical = true
        collection.dataSource = self
        collection.delegate = self
        collection.register(PosterCell.self, forCellWithReuseIdentifier: PosterCell.id)
        refresh.tintColor = .white
        refresh.addTarget(self, action: #selector(pulled), for: .valueChanged)
        collection.refreshControl = refresh
        view.addSubview(collection)

        message.textColor = Theme.dim
        message.textAlignment = .center
        message.numberOfLines = 0
        collection.backgroundView = message

        spinner.center = view.center
        spinner.autoresizingMask = [.flexibleLeftMargin, .flexibleRightMargin, .flexibleTopMargin, .flexibleBottomMargin]
        spinner.hidesWhenStopped = true
        view.addSubview(spinner)

        reset()
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        coordinator.animate(alongsideTransition: { _ in self.flow.invalidateLayout() }, completion: nil)
    }

    @objc private func feedChanged() {
        keyword = nil
        search.searchBar.text = nil
        search.isActive = false
        reset()
    }

    @objc private func pulled() { reset() }

    private func reset() {
        task?.cancel()
        task = nil
        generation += 1
        movies.removeAll()
        page = 0
        reachedEnd = false
        loading = false
        message.text = nil
        collection.reloadData()
        collection.setContentOffset(CGPoint(x: 0, y: -collection.adjustedContentInset.top), animated: false)
        loadNext()
    }

    private func loadNext() {
        guard !loading, !reachedEnd else { return }
        loading = true
        page += 1
        if movies.isEmpty && !refresh.isRefreshing { spinner.startAnimating() }
        let gen = generation
        let request: URLRequest?
        if let k = keyword { request = API.search(k, page: page) }
        else { request = API.feed(segmented.selectedSegmentIndex, page: page) }

        task = API.run(request, parse: API.parseList) { [weak self] result in
            guard let self = self, gen == self.generation else { return }
            self.loading = false
            self.spinner.stopAnimating()
            self.refresh.endRefreshing()
            switch result {
            case .success(let items):
                if items.isEmpty {
                    self.reachedEnd = true
                    if self.movies.isEmpty { self.message.text = "Không có kết quả." }
                    return
                }
                let start = self.movies.count
                self.movies.append(contentsOf: items)
                if start == 0 {
                    self.collection.reloadData()
                } else {
                    let paths = (start..<self.movies.count).map { IndexPath(item: $0, section: 0) }
                    self.collection.insertItems(at: paths)
                }
            case .failure:
                self.page -= 1
                if self.movies.isEmpty { self.message.text = "Không tải được.\nKéo xuống để thử lại." }
            }
        }
    }
}

extension ListViewController: UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    func collectionView(_ cv: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return movies.count
    }

    func collectionView(_ cv: UICollectionView, cellForItemAt ip: IndexPath) -> UICollectionViewCell {
        let cell = cv.dequeueReusableCell(withReuseIdentifier: PosterCell.id, for: ip) as! PosterCell
        cell.configure(movies[ip.item])
        return cell
    }

    func collectionView(_ cv: UICollectionView, layout: UICollectionViewLayout,
                        sizeForItemAt ip: IndexPath) -> CGSize {
        let width = max(cv.bounds.width, 320)
        let cols = max(3, Int(width / 130))
        let gap: CGFloat = 8
        let w = floor((width - gap * CGFloat(cols + 1)) / CGFloat(cols))
        return CGSize(width: w, height: w * 1.5 + 38)
    }

    func collectionView(_ cv: UICollectionView, willDisplay cell: UICollectionViewCell, forItemAt ip: IndexPath) {
        if ip.item >= movies.count - 6 { loadNext() }
    }

    func collectionView(_ cv: UICollectionView, didSelectItemAt ip: IndexPath) {
        navigationController?.pushViewController(DetailViewController(movie: movies[ip.item]), animated: true)
    }
}

extension ListViewController: UISearchBarDelegate {
    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        let k = (searchBar.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard k.count >= 2 else { return }
        keyword = k
        searchBar.resignFirstResponder()
        reset()
    }

    func searchBarCancelButtonClicked(_ searchBar: UISearchBar) {
        if keyword != nil {
            keyword = nil
            reset()
        }
    }
}
