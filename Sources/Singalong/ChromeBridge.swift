import AppKit

struct Track: Equatable, Hashable {
    let title: String
    let artist: String
    let album: String
    let duration: Double
}

struct PlayerSnapshot {
    let track: Track
    let position: Double
    let paused: Bool
    let capturedAt: Date
}

enum BridgeStatus: Equatable {
    case chromeNotRunning
    case noYouTubeMusicTab
    case notAuthorized          // macOS Automation permission denied
    case javascriptDisabled     // Chrome: View > Developer > Allow JavaScript from Apple Events
    case error(String)
    case ok
}

/// Reads the current YouTube Music state from Google Chrome via AppleScript.
final class ChromeBridge {
    static let chromeBundleID = "com.google.Chrome"

    // Must not contain double quotes or backslashes (it is embedded in an AppleScript string).
    private static let js = """
    (function(){var v=document.querySelector('video');var m=navigator.mediaSession&&navigator.mediaSession.metadata;if(!v||!m||!m.title)return '';return JSON.stringify({t:m.title,a:m.artist||'',al:m.album||'',d:isFinite(v.duration)?v.duration:0,c:v.currentTime,p:v.paused});})()
    """

    private static let source = """
    tell application "Google Chrome"
        repeat with w in windows
            repeat with t in tabs of w
                if (URL of t) starts with "https://music.youtube.com" then
                    return "TAB:" & (execute t javascript "\(js)")
                end if
            end repeat
        end repeat
    end tell
    return "NOTAB"
    """

    private let script: NSAppleScript? = {
        let s = NSAppleScript(source: ChromeBridge.source)
        var err: NSDictionary?
        s?.compileAndReturnError(&err)
        return s
    }()

    private struct Payload: Decodable {
        let t: String
        let a: String
        let al: String
        let d: Double
        let c: Double
        let p: Bool
    }

    func poll() -> (BridgeStatus, PlayerSnapshot?) {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: Self.chromeBundleID)
        guard !running.isEmpty else { return (.chromeNotRunning, nil) }
        guard let script else { return (.error(L10n.t("Could not compile the AppleScript", "No se pudo compilar el AppleScript")), nil) }

        var errorInfo: NSDictionary?
        let result = script.executeAndReturnError(&errorInfo)
        if let errorInfo {
            let code = errorInfo[NSAppleScript.errorNumber] as? Int ?? 0
            let message = errorInfo[NSAppleScript.errorMessage] as? String ?? L10n.t("Unknown error", "Error desconocido")
            if code == -1743 { return (.notAuthorized, nil) }
            if message.localizedCaseInsensitiveContains("JavaScript") { return (.javascriptDisabled, nil) }
            return (.error("\(code): \(message)"), nil)
        }

        let raw = result.stringValue ?? ""
        guard raw.hasPrefix("TAB:") else { return (.noYouTubeMusicTab, nil) }
        let json = String(raw.dropFirst(4))
        guard !json.isEmpty, let data = json.data(using: .utf8),
              let p = try? JSONDecoder().decode(Payload.self, from: data) else {
            return (.ok, nil) // tab open but nothing playing yet
        }
        let track = Track(title: p.t, artist: p.a, album: p.al, duration: p.d)
        return (.ok, PlayerSnapshot(track: track, position: p.c, paused: p.p, capturedAt: Date()))
    }
}
