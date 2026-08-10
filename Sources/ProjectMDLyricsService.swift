import AVFoundation
import Combine
import Foundation
import QuartzCore
import SwiftUI

struct ProjectMDLyricLine: Hashable, Sendable {
    let id: Int
    let startTime: TimeInterval
    let text: String
}

struct ProjectMDLyricsDocument: Hashable, Sendable {
    let lines: [ProjectMDLyricLine]
    let instrumental: Bool
}

struct ProjectMDLyricTrack: Hashable, Sendable {
    let title: String
    let artist: String
    let album: String
    let duration: TimeInterval
}

enum ProjectMDLyricsService {
    private struct Response: Decodable {
        let plainLyrics: String?
        let syncedLyrics: String?
        let instrumental: Bool?
    }

    static func track(for url: URL) async -> ProjectMDLyricTrack {
        let audioFile = try? AVAudioFile(forReading: url)
        let duration = audioFile.map { Double($0.length) / max($0.processingFormat.sampleRate, 1) } ?? 0
        let asset = AVURLAsset(url: url)
        let metadataItems = (try? await asset.load(.metadata)) ?? []
        func metadata(
            _ identifier: AVMetadataIdentifier,
            fallbackTokens: [String]
        ) async -> String? {
            for item in metadataItems {
                let itemIdentifier = String(describing: item.identifier).lowercased()
                let commonKey = String(describing: item.commonKey).lowercased()
                guard item.identifier == identifier || fallbackTokens.contains(where: {
                    itemIdentifier.contains($0) || commonKey.contains($0)
                }) else { continue }
                if let value = try? await item.load(.stringValue) {
                    let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                    return trimmed
                    }
                }
            }
            return nil
        }
        return ProjectMDLyricTrack(
            title: await metadata(.commonIdentifierTitle, fallbackTokens: ["title", "songname"])
                ?? url.deletingPathExtension().lastPathComponent,
            artist: await metadata(.commonIdentifierArtist, fallbackTokens: ["artist", "performer"])
                ?? "",
            album: await metadata(.commonIdentifierAlbumName, fallbackTokens: ["album"])
                ?? "",
            duration: duration
        )
    }

    static func fetch(for track: ProjectMDLyricTrack) async -> ProjectMDLyricsDocument? {
        var components = URLComponents(string: "https://lrclib.net/api/get")
        components?.queryItems = [
            URLQueryItem(name: "track_name", value: track.title),
            URLQueryItem(name: "artist_name", value: track.artist),
            URLQueryItem(name: "album_name", value: track.album),
            URLQueryItem(name: "duration", value: String(Int(track.duration.rounded())))
        ]
        guard let url = components?.url else { return nil }

        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        request.setValue("ProjectMD/0.3 (lyrics lookup)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return nil
            }
            let decoded = try JSONDecoder().decode(Response.self, from: data)
            var lines = parseLRC(decoded.syncedLyrics)
            if lines.isEmpty, let plain = decoded.plainLyrics {
                let plainLines = plain.components(separatedBy: .newlines)
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                if !plainLines.isEmpty {
                    let interval = track.duration > 0 ? track.duration / Double(plainLines.count) : 4
                    lines = plainLines.enumerated().map { index, text in
                        ProjectMDLyricLine(id: index, startTime: interval * Double(index), text: text)
                    }
                }
            }
            guard !lines.isEmpty || decoded.instrumental == true else { return nil }
            return ProjectMDLyricsDocument(lines: lines, instrumental: decoded.instrumental ?? false)
        } catch {
            return nil
        }
    }

    private static func parseLRC(_ value: String?) -> [ProjectMDLyricLine] {
        guard let value else { return [] }
        let pattern = #"\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]"#
        guard let expression = try? NSRegularExpression(pattern: pattern) else { return [] }
        var parsed: [(TimeInterval, String)] = []

        for rawLine in value.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            let fullRange = NSRange(line.startIndex..<line.endIndex, in: line)
            let matches = expression.matches(in: line, range: fullRange)
            guard !matches.isEmpty else { continue }
            let textStart = matches.reduce(0) { max($0, $1.range.location + $1.range.length) }
            guard textStart <= line.utf16.count else { continue }
            let startIndex = String.Index(utf16Offset: textStart, in: line)
            let lyricText = String(line[startIndex...]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !lyricText.isEmpty else { continue }

            for match in matches {
                guard let minutesRange = Range(match.range(at: 1), in: line),
                      let secondsRange = Range(match.range(at: 2), in: line),
                      let minutes = Double(line[minutesRange]),
                      let seconds = Double(line[secondsRange]) else { continue }
                var fraction = 0.0
                if match.range(at: 3).location != NSNotFound,
                   let fractionRange = Range(match.range(at: 3), in: line),
                   let rawFraction = Double(line[fractionRange]) {
                    fraction = rawFraction / pow(10, Double(line[fractionRange].count))
                }
                parsed.append((minutes * 60 + seconds + fraction, lyricText))
            }
        }

        return parsed
            .sorted { $0.0 == $1.0 ? $0.1 < $1.1 : $0.0 < $1.0 }
            .enumerated()
            .map { ProjectMDLyricLine(id: $0.offset, startTime: $0.element.0, text: $0.element.1) }
    }
}

@MainActor
final class ProjectMDLyricsStore: ObservableObject {
    @Published private(set) var document: ProjectMDLyricsDocument?
    private var cache: [String: ProjectMDLyricsDocument?] = [:]
    private var requestTask: Task<Void, Never>?
    private var requestedKey = ""

    func load(for url: URL?) {
        requestTask?.cancel()
        guard let url else {
            requestedKey = ""
            document = nil
            return
        }
        let requestPath = url.standardizedFileURL.path
        requestedKey = requestPath
        document = nil
        requestTask = Task { [weak self] in
            let hasSecurityScope = url.startAccessingSecurityScopedResource()
            defer {
                if hasSecurityScope {
                    url.stopAccessingSecurityScopedResource()
                }
            }
            let track = await ProjectMDLyricsService.track(for: url)
            let key = [track.title, track.artist, track.album, String(Int(track.duration.rounded()))]
                .map { $0.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) }
                .joined(separator: "|")
            guard !Task.isCancelled, let self, self.requestedKey == requestPath else { return }
            if let cached = self.cache[key] {
                self.document = cached
                return
            }
            let result = await ProjectMDLyricsService.fetch(for: track)
            guard !Task.isCancelled, self.requestedKey == requestPath else { return }
            self.cache[key] = result
            self.document = result
        }
    }
}

@MainActor
final class ProjectMDLyricsFeed: ObservableObject {
    struct Snapshot {
        let key: String
        let text: String
        let progress: Float
    }

    private var trackKey = ""
    private var document: ProjectMDLyricsDocument?
    private var elapsed: TimeInterval = 0
    private var elapsedAnchorMediaTime = CACurrentMediaTime()
    private var isPlaying = false
    private var enabled = false

    func updateTrack(_ url: URL?) {
        let nextKey = url?.standardizedFileURL.path ?? ""
        guard nextKey != trackKey else { return }
        trackKey = nextKey
        document = nil
        elapsed = 0
        elapsedAnchorMediaTime = CACurrentMediaTime()
    }

    func update(document: ProjectMDLyricsDocument?) {
        self.document = document
    }

    func update(elapsed: TimeInterval) {
        self.elapsed = elapsed
        elapsedAnchorMediaTime = CACurrentMediaTime()
    }

    func update(isPlaying: Bool) {
        self.isPlaying = isPlaying
        elapsedAnchorMediaTime = CACurrentMediaTime()
    }

    func update(enabled: Bool) {
        self.enabled = enabled
    }

    func snapshot() -> Snapshot? {
        guard enabled, let document, !document.lines.isEmpty else { return nil }
        let currentElapsed = isPlaying
            ? elapsed + max(0, CACurrentMediaTime() - elapsedAnchorMediaTime)
            : elapsed
        var low = 0
        var high = document.lines.count
        while low < high {
            let middle = (low + high) / 2
            if document.lines[middle].startTime <= currentElapsed {
                low = middle + 1
            } else {
                high = middle
            }
        }
        let index = max(0, min(document.lines.count - 1, low - 1))
        let line = document.lines[index]
        let nextStart = index + 1 < document.lines.count
            ? document.lines[index + 1].startTime
            : line.startTime + 4
        let span = max(nextStart - line.startTime, 0.25)
        let progress = Float(min(max((currentElapsed - line.startTime) / span, 0), 1))
        return Snapshot(key: "\(trackKey)|\(line.id)", text: line.text, progress: progress)
    }
}

struct ProjectMDLyricsFeedHost: View {
    @ObservedObject var model: ProjectMDAppModel
    @ObservedObject var feed: ProjectMDLyricsFeed
    @StateObject private var store = ProjectMDLyricsStore()
    let enabled: Bool
    let fileURL: URL?
    private let elapsedTimer = Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()

    private var requestID: String {
        (fileURL?.standardizedFileURL.path ?? "none") + ":" + String(enabled)
    }

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .onAppear {
                feed.updateTrack(fileURL)
                feed.update(document: store.document)
                feed.update(elapsed: model.playbackElapsed ?? 0)
                feed.update(isPlaying: model.playbackState == .playing)
                feed.update(enabled: enabled)
            }
            .onChange(of: fileURL) { _, value in
                feed.updateTrack(value)
            }
            .onChange(of: enabled) { _, value in
                feed.update(enabled: value)
            }
            .onChange(of: model.playbackState) { _, value in
                feed.update(isPlaying: value == .playing)
            }
            .onReceive(elapsedTimer) { _ in
                feed.update(elapsed: model.playbackElapsed ?? 0)
            }
            .onReceive(store.$document) { document in
                feed.update(document: document)
            }
            .task(id: requestID) {
                store.load(for: enabled ? fileURL : nil)
            }
    }
}
