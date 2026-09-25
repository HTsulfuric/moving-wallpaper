import Foundation

enum MediaType: Equatable {
    case video, image

    init?(path: String) {
        switch (path as NSString).pathExtension.lowercased() {
        case "mp4", "mov", "m4v": self = .video
        case "jpg", "jpeg", "png": self = .image
        default: return nil
        }
    }
}

struct DisplayEntry: Decodable {
    let path: String
    let display: Int
}

enum NoteColor: String, Decodable {
    case yellow, orange, red, green, blue, purple
}

struct NoteEntry: Decodable {
    let file: String
    let display: Int
    // Top-left corner in points, measured from the top-left of the display.
    let x: Double
    let y: Double
    let width: Double
    // Paper color; defaults to yellow when omitted.
    let color: NoteColor?
}

struct Config: Decodable {
    let displays: [DisplayEntry]
    let notes: [NoteEntry]

    private enum CodingKeys: String, CodingKey {
        case displays, notes
    }

    // Both keys are optional so a config can hold only wallpapers or only notes.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        displays = try container.decodeIfPresent([DisplayEntry].self, forKey: .displays) ?? []
        notes = try container.decodeIfPresent([NoteEntry].self, forKey: .notes) ?? []
    }
}

func loadConfig() -> Config {
    // MOVING_WALLPAPER_CONFIG lets a dev build run against a scratch config
    // without touching the one the launch agent uses.
    let rawPath = ProcessInfo.processInfo.environment["MOVING_WALLPAPER_CONFIG"]
        ?? "~/.config/moving-wallpaper/config.json"
    let configPath = (rawPath as NSString).expandingTildeInPath
    let url = URL(fileURLWithPath: configPath)

    let data: Data
    do {
        data = try Data(contentsOf: url)
    } catch {
        fputs("moving-wallpaper: cannot read config at \(configPath): \(error.localizedDescription)\n", stderr)
        exit(1)
    }

    let decoder = JSONDecoder()
    do {
        return try decoder.decode(Config.self, from: data)
    } catch {
        fputs("moving-wallpaper: config.json is malformed — expected {\"displays\": [{\"path\": \"...\", \"display\": 0}], \"notes\": [{\"file\": \"...\", \"display\": 0, \"x\": 40, \"y\": 80, \"width\": 360}]}: \(error.localizedDescription)\n", stderr)
        exit(1)
    }
}
