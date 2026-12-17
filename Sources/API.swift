import Foundation

struct Movie {
    let slug: String
    let name: String
    let originName: String
    let year: Int?
    let episodeCurrent: String
    let quality: String
    let lang: String
    let thumb: URL?
    let poster: URL?

    init?(_ d: [String: Any], cdn: String?) {
        guard let slug = d["slug"] as? String, let name = d["name"] as? String else { return nil }
        self.slug = slug
        self.name = name
        self.originName = d["origin_name"] as? String ?? ""
        if let y = d["year"] as? Int { self.year = y }
        else if let s = d["year"] as? String { self.year = Int(s) }
        else { self.year = nil }
        self.episodeCurrent = d["episode_current"] as? String ?? ""
        self.quality = d["quality"] as? String ?? ""
        self.lang = d["lang"] as? String ?? ""
        self.thumb = API.imageURL(d["thumb_url"], cdn: cdn)
        self.poster = API.imageURL(d["poster_url"], cdn: cdn)
    }

    /// Ảnh nhỏ dạng JPEG (iOS 12 không đọc được WebP) và tiết kiệm dữ liệu.
    var listImage: URL? { API.proxied(thumb ?? poster, w: 240, h: 360) }
}

struct Episode { let name: String; let url: URL? }
struct Server { let name: String; let episodes: [Episode] }
struct Detail { let movie: Movie; let content: String; let info: String; let servers: [Server] }

enum APIError: Error { case badRequest, badResponse }

enum API {
    // ---- Chỉnh ở đây nếu endpoint thay đổi ----
    static let host = "https://phimapi.com"
    static let imageCDN = "https://phimimg.com/"
    static let imageProxy = "https://wsrv.nl/"
    static let pageSize = "24"
    static let feedSlugs = ["phim-moi", "phim-bo", "phim-le", "hoat-hinh"]
    // -------------------------------------------

    static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 20
        c.urlCache = URLCache(memoryCapacity: 2 << 20, diskCapacity: 20 << 20, diskPath: "api")
        return URLSession(configuration: c)
    }()

    // MARK: Requests
    static func feed(_ index: Int, page: Int) -> URLRequest? {
        if index == 0 { return make("/danh-sach/phim-moi-cap-nhat-v3", ["page": "\(page)"]) }
        return make("/v1/api/danh-sach/\(feedSlugs[index])", ["page": "\(page)", "limit": pageSize])
    }

    static func search(_ keyword: String, page: Int) -> URLRequest? {
        return make("/v1/api/tim-kiem", ["keyword": keyword, "page": "\(page)", "limit": pageSize])
    }

    static func detail(_ slug: String) -> URLRequest? {
        let s = slug.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? slug
        return make("/phim/\(s)", [:])
    }

    private static func make(_ path: String, _ q: [String: String]) -> URLRequest? {
        guard var c = URLComponents(string: host + path) else { return nil }
        if !q.isEmpty { c.queryItems = q.map { URLQueryItem(name: $0.key, value: $0.value) } }
        guard let url = c.url else { return nil }
        return URLRequest(url: url)
    }

    @discardableResult
    static func run<T>(_ req: URLRequest?, parse: @escaping (Any) -> T?,
                       done: @escaping (Result<T, Error>) -> Void) -> URLSessionDataTask? {
        guard let req = req else { done(.failure(APIError.badRequest)); return nil }
        let task = session.dataTask(with: req) { data, _, err in
            var result: Result<T, Error> = .failure(err ?? APIError.badResponse)
            if let data = data,
               let obj = try? JSONSerialization.jsonObject(with: data),
               let value = parse(obj) {
                result = .success(value)
            }
            DispatchQueue.main.async { done(result) }
        }
        task.resume()
        return task
    }

    // MARK: Parsing
    static func parseList(_ obj: Any) -> [Movie]? {
        guard let root = obj as? [String: Any] else { return nil }
        var items = root["items"] as? [[String: Any]]
        var cdn = root["pathImage"] as? String
        if items == nil, let data = root["data"] as? [String: Any] {
            items = data["items"] as? [[String: Any]]
            if let c = data["APP_DOMAIN_CDN_IMAGE"] as? String { cdn = c }
        }
        guard let list = items else { return nil }
        return list.compactMap { Movie($0, cdn: cdn) }
    }

    static func parseDetail(_ obj: Any) -> Detail? {
        guard let root = obj as? [String: Any],
              let m = root["movie"] as? [String: Any],
              let movie = Movie(m, cdn: root["pathImage"] as? String) else { return nil }

        var parts: [String] = []
        if let y = movie.year { parts.append("\(y)") }
        for k in ["time", "episode_current", "quality", "lang"] {
            if let s = m[k] as? String, !s.isEmpty { parts.append(s) }
        }
        func names(_ key: String) -> String {
            let arr = (m[key] as? [[String: Any]]) ?? []
            return arr.compactMap { $0["name"] as? String }.joined(separator: ", ")
        }
        let info = [parts.joined(separator: " • "), names("category"), names("country")]
            .filter { !$0.isEmpty }.joined(separator: "\n")

        let rawServers = (root["episodes"] as? [[String: Any]]) ?? []
        var servers: [Server] = []
        for s in rawServers {
            let name = (s["server_name"] as? String) ?? "Server"
            let data = (s["server_data"] as? [[String: Any]]) ?? []
            var eps: [Episode] = []
            for e in data {
                let n = (e["name"] as? String) ?? "?"
                let link = (e["link_m3u8"] as? String) ?? ""
                eps.append(Episode(name: n, url: link.hasPrefix("http") ? URL(string: link) : nil))
            }
            if !eps.isEmpty { servers.append(Server(name: name, episodes: eps)) }
        }
        return Detail(movie: movie, content: plain(m["content"] as? String ?? ""), info: info, servers: servers)
    }

    // MARK: Helpers
    static func imageURL(_ any: Any?, cdn: String?) -> URL? {
        guard let s = any as? String, !s.isEmpty else { return nil }
        if s.hasPrefix("http") { return URL(string: s) }
        var base = cdn ?? imageCDN
        if !base.hasSuffix("/") { base += "/" }
        let path = s.hasPrefix("/") ? String(s.dropFirst()) : s
        return URL(string: base + (path.hasPrefix("upload") ? path : "uploads/movies/" + path))
    }

    static func proxied(_ url: URL?, w: Int, h: Int) -> URL? {
        guard let url = url, var c = URLComponents(string: imageProxy) else { return nil }
        c.queryItems = [
            URLQueryItem(name: "url", value: url.absoluteString),
            URLQueryItem(name: "w", value: "\(w)"),
            URLQueryItem(name: "h", value: "\(h)"),
            URLQueryItem(name: "fit", value: "cover"),
            URLQueryItem(name: "output", value: "jpg"),
            URLQueryItem(name: "q", value: "70")
        ]
        return c.url
    }

    static func plain(_ s: String) -> String {
        var t = s.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        for (a, b) in [("&nbsp;", " "), ("&amp;", "&"), ("&quot;", "\""), ("&#39;", "'"), ("&lt;", "<"), ("&gt;", ">")] {
            t = t.replacingOccurrences(of: a, with: b)
        }
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
