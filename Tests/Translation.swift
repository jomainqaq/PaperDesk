import Foundation

@main struct TranslationTest {
    @MainActor static func main() async throws {
        guard ProcessInfo.processInfo.environment["PAPERDESK_TEST_HOME"] != nil,CommandLine.arguments.count==2,
              let port=UInt16(CommandLine.arguments[1]) else{exit(2)}
        let conf=TranslateAPI.session.configuration
        precondition(conf.urlCache==nil && conf.httpCookieStorage==nil && conf.urlCredentialStorage==nil)
        precondition(!conf.httpShouldSetCookies && conf.httpCookieAcceptPolicy == .never)
        precondition(conf.requestCachePolicy == .reloadIgnoringLocalCacheData)
        for status in [301,302,303,307,308,200,200]{
            UserDefaults.standard.setVolatileDomain(["endpoint":"http://127.0.0.1:\(port)/\(status)","translationModel":"offline"],forName:UserDefaults.argumentDomain)
            do{
                let value=try await TranslateAPI.translate("fixture")
                precondition(status==200 && value=="fixture response")
            }catch TranslateAPI.RequestError.redirect{precondition(status != 200)}
        }
        print("PASS: isolated translation session and redirect policy")
    }
}
