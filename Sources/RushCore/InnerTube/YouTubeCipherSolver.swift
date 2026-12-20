import Foundation
import JavaScriptCore

public actor YouTubeCipherSolver {
    public static let shared = YouTubeCipherSolver()

    private var cachedPlayerURL: String?
    private var cachedJS: String?

    public func decipherStreamURL(
        signatureCipher: String,
        playerURLString: String?
    ) async -> URL? {
        let params = parseQueryString(signatureCipher)
        guard let baseURLString = params["url"] else { return nil }
        let s = params["s"]
        let sp = params["sp"] ?? "sig"

        var finalURLString = baseURLString
        let playerJS: String?
        if let playerURLString {
            playerJS = await loadPlayerJS(playerURLString)
        } else {
            playerJS = nil
        }

        if let s {
            guard let js = playerJS,
                  let sig = Self.evaluateSignature(s: s, playerJS: js) else {
                // Unsigned ciphered URLs always fail with HTTP 403; fail fast to skip wasted probes.
                return nil
            }
            let encodedSig = sig.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? sig
            let sep = finalURLString.contains("?") ? "&" : "?"
            finalURLString += "\(sep)\(sp)=\(encodedSig)"
        }
        if var comps = URLComponents(string: finalURLString),
           let nVal = comps.queryItems?.first(where: { $0.name == "n" })?.value,
           let js = playerJS,
           let solvedN = Self.evaluateNParam(n: nVal, playerJS: js) {
            comps.queryItems = comps.queryItems?.map {
                $0.name == "n" ? URLQueryItem(name: "n", value: solvedN) : $0
            }
            return comps.url
        }
        return URL(string: finalURLString)
    }

    private func loadPlayerJS(_ urlString: String) async -> String? {
        if cachedPlayerURL == urlString, let cachedJS {
            return cachedJS
        }
        let full = urlString.hasPrefix("http") ? urlString : "https://www.youtube.com\(urlString)"
        guard let url = URL(string: full) else { return nil }
        var req = URLRequest(url: url)
        req.setValue(PlayerClient.webRemix.userAgent, forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: req),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              let js = String(data: data, encoding: .utf8) else {
            return nil
        }
        cachedPlayerURL = urlString
        cachedJS = js
        return js
    }

    private static func evaluateSignature(s: String, playerJS: String) -> String? {
        let patterns = [
            #"\b[cs]\s*&&\s*[adf]\.set\([^,]+\s*,\s*encodeURIComponent\(([a-zA-Z0-9$]+)\("#,
            #"\b[a-zA-Z0-9]+\s*&&\s*[a-zA-Z0-9]+\.set\([^,]+\s*,\s*encodeURIComponent\(([a-zA-Z0-9$]+)\("#,
            #"([a-zA-Z0-9$]+)\s*=\s*function\(\s*a\s*\)\s*\{\s*a\s*=\s*a\.split\(\s*""\s*\)"#
        ]
        guard let fnName = firstMatch(patterns: patterns, in: playerJS),
              let fnBody = extractFunction(named: fnName, in: playerJS) else {
            return nil
        }
        let helperName = firstMatch(patterns: [#";([a-zA-Z0-9$]{2})\."#], in: fnBody)
        let helperDef = helperName.flatMap { extractVarObject(named: $0, in: playerJS) } ?? ""

        let ctx = JSContext()
        ctx?.evaluateScript("var window = {}; var document = {};")
        ctx?.evaluateScript(helperDef)
        ctx?.evaluateScript("var solveSig = \(fnBody);")
        let result = ctx?.objectForKeyedSubscript("solveSig")?.call(withArguments: [s])?.toString()
        guard ctx?.exception == nil, let result, result != "undefined", !result.isEmpty else {
            return nil
        }
        return result
    }

    private static func evaluateNParam(n: String, playerJS: String) -> String? {
        let patterns = [
            #"\.get\("n"\)\)&&\(b=([a-zA-Z0-9$]+)(?:\[(\d+)\])?\("#,
            #"([a-zA-Z0-9$]+)=function\(a\)\{var b=a\.split\(""\)"#
        ]
        guard let fnName = firstMatch(patterns: patterns, in: playerJS),
              let fnBody = extractFunction(named: fnName, in: playerJS) else {
            return nil
        }
        let ctx = JSContext()
        ctx?.evaluateScript("var solveN = \(fnBody);")
        let result = ctx?.objectForKeyedSubscript("solveN")?.call(withArguments: [n])?.toString()
        if let result, result != "undefined", !result.isEmpty {
            return result
        }
        return nil
    }

    private func parseQueryString(_ query: String) -> [String: String] {
        var result: [String: String] = [:]
        for pair in query.split(separator: "&") {
            let kv = pair.split(separator: "=", maxSplits: 1)
            guard kv.count == 2 else { continue }
            let k = String(kv[0]).removingPercentEncoding ?? String(kv[0])
            let v = String(kv[1]).removingPercentEncoding ?? String(kv[1])
            result[k] = v
        }
        return result
    }

    private static func firstMatch(patterns: [String], in text: String) -> String? {
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern),
               let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
               match.numberOfRanges >= 2,
               let range = Range(match.range(at: 1), in: text) {
                return String(text[range])
            }
        }
        return nil
    }

    private static func extractFunction(named name: String, in js: String) -> String? {
        let escaped = NSRegularExpression.escapedPattern(for: name)
        let pattern = "(?:function\\s+\(escaped)|\(escaped)\\s*=\\s*function)\\s*\\([^)]*\\)\\s*\\{"
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: js, range: NSRange(js.startIndex..., in: js)),
              let startRange = Range(match.range, in: js) else {
            return nil
        }
        var depth = 0
        var idx = js.index(before: startRange.upperBound)
        while idx < js.endIndex {
            let ch = js[idx]
            if ch == "{" { depth += 1 }
            else if ch == "}" {
                depth -= 1
                if depth == 0 {
                    let bodyStart = js.range(of: "function", range: startRange.lowerBound..<js.endIndex)?.lowerBound ?? startRange.lowerBound
                    return String(js[bodyStart...idx])
                }
            }
            idx = js.index(after: idx)
        }
        return nil
    }

    private static func extractVarObject(named name: String, in js: String) -> String? {
        let escaped = NSRegularExpression.escapedPattern(for: name)
        let pattern = "var\\s+\(escaped)\\s*=\\s*\\{"
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: js, range: NSRange(js.startIndex..., in: js)),
              let startRange = Range(match.range, in: js) else {
            return nil
        }
        var depth = 0
        var idx = js.index(before: startRange.upperBound)
        while idx < js.endIndex {
            let ch = js[idx]
            if ch == "{" { depth += 1 }
            else if ch == "}" {
                depth -= 1
                if depth == 0 {
                    return String(js[startRange.lowerBound...idx]) + ";"
                }
            }
            idx = js.index(after: idx)
        }
        return nil
    }
}
