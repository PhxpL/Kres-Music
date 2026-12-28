import Foundation
import Testing
@testable import RushCore

struct SongRecognizerErrorTests {
    @Test func mapsAudDAuthError900ForProxy() throws {
        let data = Data(#"{"status":"error","error":{"error_code":900,"error_message":"Recognition failed: authorization failed: the provided api_token is incorrect, invalid, or inactive."}}"#.utf8)
        let message = SongRecognizer.parseRemoteError(data: data, statusCode: 200, usingProxy: true)
        #expect(message == "Recognition service needs a valid API token. Add yours in Settings › Quick Search.")
    }

    @Test func mapsAudDAuthError900ForPersonalToken() throws {
        let data = Data(#"{"status":"error","error":{"error_code":900,"error_message":"authorization failed"}}"#.utf8)
        let message = SongRecognizer.parseRemoteError(data: data, statusCode: 200, usingProxy: false)
        #expect(message == "Your AudD API token is invalid or expired. Update or clear it in Settings › Quick Search.")
    }

    @Test func mapsProxy503AuthError() throws {
        let data = Data(#"{"status":"error","error":{"error_code":900,"error_message":"Song recognition service has an invalid API token format."}}"#.utf8)
        let message = SongRecognizer.parseRemoteError(data: data, statusCode: 503, usingProxy: true)
        #expect(message == "Recognition service needs a valid API token. Add yours in Settings › Quick Search.")
    }

    @Test func mapsRateLimit429And901() throws {
        let data = Data(#"{"status":"error","error":{"error_code":901,"error_message":"limit reached"}}"#.utf8)
        let message = SongRecognizer.parseRemoteError(data: data, statusCode: 429, usingProxy: true)
        #expect(message == "Recognition limit reached. Try again later or add your own AudD token in Settings.")
    }

    @Test func handlesNonJSONBadGateway() throws {
        let data = Data("Bad Gateway".utf8)
        let message = SongRecognizer.parseRemoteError(data: data, statusCode: 502, usingProxy: true)
        #expect(message == "Could not reach song recognition service.")
    }

    @Test func returnsNilForSuccessfulResponse() throws {
        let data = Data(#"{"status":"success","result":{"title":"Blinding Lights","artist":"The Weeknd"}}"#.utf8)
        let message = SongRecognizer.parseRemoteError(data: data, statusCode: 200, usingProxy: true)
        #expect(message == nil)
    }

    @Test func doesNotMisclassifyHTTP413AsRateLimit() throws {
        let data = Data(#"{"status":"error","error":{"error_message":"Request body exceeds size limit (max 2 MB)."}}"#.utf8)
        let message = SongRecognizer.parseRemoteError(data: data, statusCode: 413, usingProxy: true)
        #expect(message == "Request body exceeds size limit (max 2 MB).")

        let emptyData = Data("Payload Too Large".utf8)
        let fallback = SongRecognizer.parseRemoteError(data: emptyData, statusCode: 413, usingProxy: true)
        #expect(fallback == "Audio sample too large (max 2 MB).")
    }

    @Test func doesNotMisclassifyGenericLimitMessageAsQuota429() throws {
        let data = Data(#"{"status":"error","error":{"error_message":"Field length limit exceeded."}}"#.utf8)
        let message = SongRecognizer.parseRemoteError(data: data, statusCode: 400, usingProxy: true)
        #expect(message == "Field length limit exceeded.")
    }

    @Test func validatesCustomProxyURL() throws {
        #expect(SongRecognizer.validatedProxyURL("https://proxy.example.com/recognize")?.absoluteString == "https://proxy.example.com/recognize")
        #expect(SongRecognizer.validatedProxyURL("http://127.0.0.1:8787")?.absoluteString == "http://127.0.0.1:8787")
        #expect(SongRecognizer.validatedProxyURL("http://localhost:8787/recognize")?.absoluteString == "http://localhost:8787/recognize")
        #expect(SongRecognizer.validatedProxyURL("http://[::1]:8787")?.absoluteString == "http://[::1]:8787")
        #expect(SongRecognizer.validatedProxyURL("http://proxy.example.com") == nil)
        #expect(SongRecognizer.validatedProxyURL("file:///etc/passwd") == nil)
        #expect(SongRecognizer.validatedProxyURL("javascript:alert(1)") == nil)
        #expect(SongRecognizer.validatedProxyURL("   ") == nil)
        #expect(SongRecognizer.validatedProxyURL(nil) == nil)
    }
}
