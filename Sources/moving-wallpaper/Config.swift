import Foundation

struct Config: Decodable {
    let video: String
    let display: Int
}

func loadConfig() -> Config {
    let configPath = ("~/.config/moving-wallpaper/config.json" as NSString).expandingTildeInPath
    let url = URL(fileURLWithPath: configPath)

    guard let data = try? Data(contentsOf: url) else {
        fputs("moving-wallpaper: cannot read config at \(configPath)\n", stderr)
        exit(1)
    }

    let decoder = JSONDecoder()
    guard let config = try? decoder.decode(Config.self, from: data) else {
        fputs("moving-wallpaper: config.json is malformed — expected {\"video\": \"...\", \"display\": 0}\n", stderr)
        exit(1)
    }

    return config
}
