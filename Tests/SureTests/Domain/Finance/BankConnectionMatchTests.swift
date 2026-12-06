import Foundation
import Testing
@testable import Sure

@Suite("Matching accounts to bank connections")
struct BankConnectionMatchTests {
  private static func connection(_ name: String, accounts: Int) -> BankConnection {
    BankConnection(id: UUID(), name: name, linkedAccountCount: accounts, lastSyncedAt: nil, health: .ok)
  }

  private static func account(_ institution: String?) -> BankConnectionMatch.Account {
    .init(id: UUID(), institution: institution)
  }

  @Test("Accounts carrying a connection's name, as many as it feeds, take its sync time")
  func exactCount() {
    let bank = Self.connection("First Harbor Bank", accounts: 2)
    let checking = Self.account("First Harbor Bank")
    let savings = Self.account("first harbor bank ")
    let other = Self.account("Elsewhere")
    let matched = BankConnectionMatch.connections(for: [checking, savings, other], from: [bank])
    #expect(matched == [checking.id: bank, savings.id: bank])
  }

  @Test("One account too many, such as one entered by hand under the bank's name, matches none")
  func extraAccount() {
    let bank = Self.connection("First Harbor Bank", accounts: 1)
    let accounts = [Self.account("First Harbor Bank"), Self.account("First Harbor Bank")]
    #expect(BankConnectionMatch.connections(for: accounts, from: [bank]).isEmpty)
  }

  @Test("One account too few, such as one renamed in Sure, matches none")
  func missingAccount() {
    let bank = Self.connection("First Harbor Bank", accounts: 3)
    let accounts = [Self.account("First Harbor Bank"), Self.account("First Harbor Bank")]
    #expect(BankConnectionMatch.connections(for: accounts, from: [bank]).isEmpty)
  }

  @Test("Two connections with one name, such as two logins at one bank, match nothing")
  func sharedName() {
    let first = Self.connection("Coastal Credit Union", accounts: 1)
    let second = Self.connection("Coastal Credit Union", accounts: 1)
    let accounts = [Self.account("Coastal Credit Union"), Self.account("Coastal Credit Union")]
    #expect(BankConnectionMatch.connections(for: accounts, from: [first, second]).isEmpty)
  }

  @Test("An account with no institution, or a connection with no name or accounts, matches nothing")
  func blanks() {
    let unnamed = Self.connection("  ", accounts: 1)
    let empty = Self.connection("Summit Card", accounts: 0)
    let accounts = [Self.account(nil), Self.account(""), Self.account("Summit Card")]
    #expect(BankConnectionMatch.connections(for: accounts, from: [unnamed, empty]).isEmpty)
  }

  @Test("One connection that cannot be matched leaves the others matched")
  func independent() {
    let bank = Self.connection("First Harbor Bank", accounts: 1)
    let broker = Self.connection("Northwind Brokerage", accounts: 2)
    let checking = Self.account("First Harbor Bank")
    let accounts = [checking, Self.account("Northwind Brokerage")]
    #expect(BankConnectionMatch.connections(for: accounts, from: [bank, broker]) == [checking.id: bank])
  }
}
