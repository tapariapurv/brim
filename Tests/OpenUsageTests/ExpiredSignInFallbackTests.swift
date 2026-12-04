import XCTest
@testable import OpenUsage

@MainActor
final class ExpiredSignInFallbackTests: XCTestCase {
    /// Claude Code's own data fills the card when the sign-in expires, without flagging the account.
    func testAnExpiredClaudeSignInFallsBackToClaudeCodeQuietly() async throws {
        let home = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: ClaudeFeed.directory(home: home), withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: home) }
        let feed = #"{"rate_limits":{"five_hour":{"used_percentage":12,"resets_at":4102444800}}}"#
        try Data(feed.utf8).write(to: ClaudeFeed.file(home: home))
        let defaults = isolatedDefaults()
        let accounts = AccountStore(defaults: defaults, vault: InMemoryCredentialVault())
        let account = accounts.add(
            kind: .claude, label: "Me",
            credential: .oauth(OAuthTokens(accessToken: "a", refreshToken: nil, expiresAt: .distantFuture))
        )
        let container = AppContainer(
            accounts: accounts, defaults: defaults,
            http: RoutingHTTPClient { _ in HTTPResponse(statusCode: 401, headers: [:], body: Data()) },
            telemetry: RecordingTelemetrySink(), telemetryDefaults: defaults, localUsage: LocalUsageReader(home: home)
        )

        await container.dataStore.refresh(providerID: account.cardID, force: true)

        XCTAssertNotNil(container.dataStore.snapshots[account.cardID])
        XCTAssertNil(container.dataStore.notice(for: account.cardID))
    }
}
