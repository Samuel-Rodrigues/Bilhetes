import Testing
@testable import Bilhetes

@Suite struct LoginItemTests {
    @Test func onlyCopiesInApplicationsCanOpenAtLogin() {
        let home = "/Users/ana"
        #expect(LoginItem.isApplicationsPath("/Applications/Bilhetes.app", home: home))
        #expect(LoginItem.isApplicationsPath("/Users/ana/Applications/Bilhetes.app", home: home))
        #expect(!LoginItem.isApplicationsPath("/Users/ana/Projetos/Bilhetes/build/Build/Products/Debug/Bilhetes.app", home: home))
        #expect(!LoginItem.isApplicationsPath("/Users/ana/ApplicationsOld/Bilhetes.app", home: home))
    }
}
