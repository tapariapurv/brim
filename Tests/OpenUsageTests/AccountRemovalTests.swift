import Foundation
import Security
import XCTest
@testable import OpenUsage

@MainActor
final class AccountRemovalTests: XCTestCase {
    func testRemovingAnAccountDiscardsItsInFlightTokenRefresh() async throws {
        let defaults = isolatedDefaults()
        let vault = InMemoryCredentialVault()
        let accounts = AccountStore(defaults: defaults, vault: vault)
        let account = accounts.add(
            kind: .claude,
            label: "Personal",
            credential: .oauth(OAuthTokens(accessToken: "old-access", refreshToken: "old-refresh", expiresAt: .distantPast))
        )
        let network = HeldResponse()
        let http = RoutingHTTPClient { _ in
            await network.hold()
            return HTTPResponse(
                statusCode: 200,
                headers: [:],
                body: Data(#"{"access_token":"new-access","refresh_token":"rotated-refresh","expires_in":3600}"#.utf8)
            )
        }
        let container = AppContainer.forTesting(accounts: accounts, defaults: defaults, http: http)
        let dataStore = container.dataStore

        let refresh = Task { await dataStore.refresh(providerID: account.cardID, force: true) }
        await network.waitUntilHeld()
        XCTAssertEqual(dataStore.refreshingProviderIDs, [account.cardID])
        XCTAssertEqual(http.requests.map(\.url.absoluteString), ["https://platform.claude.com/v1/oauth/token"])

        accounts.remove(account.id)

        XCTAssertTrue(dataStore.refreshingProviderIDs.isEmpty, "removal cancels the refresh before remove returns")
        await network.release()
        let outcome = await refresh.value

        XCTAssertEqual(outcome, .skipped)
        XCTAssertNil(try vault.load(account.id), "the late token response must not recreate the credential")
        XCTAssertNil(dataStore.snapshots[account.cardID])
        XCTAssertNil(dataStore.errorMessage(for: account.cardID))
        XCTAssertTrue(dataStore.refreshingProviderIDs.isEmpty)
        XCTAssertNil(ProviderSnapshotCache(userDefaults: defaults).load()[account.cardID])
        XCTAssertTrue(accounts.accounts.isEmpty)
        XCTAssertTrue(container.layout.displayGroups.isEmpty)
    }

    private func logBackedContainer(_ defaults: UserDefaults, vault: any CredentialVault = InMemoryCredentialVault()) throws -> (AppContainer, AccountStore) {
        let home = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let database = home.appending(path: ".local/share/opencode/opencode.db")
        try FileManager.default.createDirectory(at: database.deletingLastPathComponent(), withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: database.path, contents: Data())
        addTeardownBlock { try? FileManager.default.removeItem(at: home) }
        let accounts = AccountStore(defaults: defaults, vault: vault)
        let container = AppContainer(
            accounts: accounts, defaults: defaults, http: RoutingHTTPClient { _ in .json("{}") },
            telemetry: RecordingTelemetrySink(), telemetryDefaults: defaults, localUsage: LocalUsageReader(home: home)
        )
        return (container, accounts)
    }

    private func openCodeCards(_ container: AppContainer) -> [String] {
        container.layout.registry.providers.map(\.id).filter { $0.hasPrefix("opencode@") }
    }

    func testRemovingALogCardMakesItGoAwayUntilLocalOnlyBringsItBack() throws {
        let defaults = isolatedDefaults()
        let (container, _) = try logBackedContainer(defaults)
        let card = try XCTUnwrap(openCodeCards(container).first)

        XCTAssertNil(container.removeCard(card))

        XCTAssertEqual(openCodeCards(container), [])
        XCTAssertEqual(LocalUsageReader.removedKinds(in: defaults), [.opencodeGo])

        LocalUsageReader.setRemoved(false, .opencodeGo, in: defaults)
        container.localUsageSettingChanged()
        XCTAssertEqual(openCodeCards(container), [card])
    }

    func testRemovingTheLastSignedInAccountDeletesItsKeyAndLeavesNoLogCard() throws {
        let vault = InMemoryCredentialVault()
        let (container, accounts) = try logBackedContainer(isolatedDefaults(), vault: vault)
        let account = accounts.add(kind: .opencodeGo, label: "Work", credential: .apiKey("key"))
        XCTAssertEqual(openCodeCards(container), [account.cardID])

        XCTAssertNil(container.removeCard(account.cardID))

        XCTAssertTrue(accounts.accounts.isEmpty)
        XCTAssertNil(try vault.load(account.id))
        XCTAssertEqual(openCodeCards(container), [])
    }

    func testRemovingALocalOnlyCardAlsoDeletesTheSavedSignIn() throws {
        let defaults = isolatedDefaults()
        let vault = InMemoryCredentialVault()
        let (container, accounts) = try logBackedContainer(defaults, vault: vault)
        let account = accounts.add(kind: .opencodeGo, label: "Work", credential: .apiKey("key"))
        defaults.set("opencode", forKey: LocalUsageReader.localOnlyKey)
        container.localUsageSettingChanged()
        let card = try XCTUnwrap(openCodeCards(container).first)
        XCTAssertNotEqual(card, account.cardID)

        XCTAssertNil(container.removeCard(card))

        XCTAssertTrue(accounts.accounts.isEmpty)
        XCTAssertNil(try vault.load(account.id))
        XCTAssertEqual(openCodeCards(container), [])
        XCTAssertEqual(LocalUsageReader.localOnlyKinds(in: defaults), [])
    }

    func testAFailedRemovalThroughTheCardKeepsTheAccountAndReportsWhy() throws {
        let vault = FailingVault()
        let defaults = isolatedDefaults()
        let (container, accounts) = try logBackedContainer(defaults, vault: vault)
        let account = accounts.add(kind: .opencodeGo, label: "Work", credential: .apiKey("key"))
        vault.deleteError.value = KeychainVaultError.status(errSecInteractionNotAllowed)

        XCTAssertNotNil(container.removeCard(account.cardID))

        XCTAssertEqual(accounts.accounts.map(\.id), [account.id])
        XCTAssertEqual(LocalUsageReader.removedKinds(in: defaults), [])
    }

    func testAFailedRemovalKeepsTheAccountAndExplainsTheKeychainError() throws {
        let vault = FailingVault()
        vault.deleteError.value = KeychainVaultError.status(errSecInteractionNotAllowed)
        let accounts = AccountStore(defaults: isolatedDefaults(), vault: vault)
        let account = accounts.add(kind: .ollama, label: "Ollama", credential: .apiKey("key"))

        accounts.remove(account.id)

        XCTAssertEqual(accounts.accounts.map(\.id), [account.id])
        let keychainReason = try XCTUnwrap(SecCopyErrorMessageString(errSecInteractionNotAllowed, nil) as String?)
        XCTAssertEqual(accounts.lastError, "Brim couldn't use its Keychain item for this account (\(keychainReason)).")
    }
}
