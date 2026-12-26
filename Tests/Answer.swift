import AppKit
import PDFKit
import Translation
@main struct AnswerTest{
    @MainActor static func main() throws{
        guard ProcessInfo.processInfo.environment["PAPERDESK_TEST_HOME"] != nil else{exit(2)}
        _=NSApplication.shared
        func wait(_ seconds:Int,_ ready:()->Bool){
            let end=Date().addingTimeInterval(Double(seconds))
            while !ready() && Date()<end {_=RunLoop.current.run(mode:.default,before:Date().addingTimeInterval(0.05))}
        }
        let url=URL(fileURLWithPath:fm.currentDirectoryPath).appendingPathComponent("dist/PaperDesk.app/Contents/Resources/Samples/Speech Screening.pdf")
        let paper=Paper(url:url)!
        let c=Conversation("fixture")
        let codex=Codex.shared
        var translationReady=false
        Task {
            let a=LanguageAvailability()
            let en=Locale.Language(identifier:"en"),zh=Locale.Language(identifier:"zh-Hans")
            let s=await a.status(from:en,to:zh)
            print("English to Chinese language status:",s)
            if #available(macOS 26.0,*),s == .installed {
                let session=TranslationSession(installedSource:en,target:zh)
                do{let r=try await session.translate("external validation");print("Local translation",r.targetText)}
                catch{print("Local translation error:",error.localizedDescription)}
            }
            translationReady=true
        }
        wait(15){paper.report != nil && translationReady}
        guard paper.report != nil else {print("index not ready");exit(1)}
        c.history.draft="本次为虚构论文的阅读器集成测试。仅在会话工作目录使用本机文本检索打开 A 的 .txt 文件第 2 页。不要联网，不调用 MCP，不写文件。请给出第 2 页的具体阈值，答案只写数值和 [[A:页码]]。"
        c.send([paper],paper)
        wait(100){!c.busy || !c.approvals.isEmpty}
        for m in c.history.messages where m.kind != "user" {print(m.kind,m.title.prefix(65),m.kind=="tool" ? m.phase:String(m.text.prefix(180)))}
        let ok=c.history.messages.contains{$0.kind=="answer" && $0.text.contains("0.42") && $0.text.contains("[[A:2]]")}
        let thread=c.history.thread
        print("Page 2 lookup:",ok,"tool:",c.history.messages.contains{$0.kind=="tool"},"approval:",c.approvals.count)
        if c.busy{c.stop()}
        c.flush()
        if ok,let tid=thread{
            var resumed=false
            codex.call("thread/resume",["threadId":tid,"excludeTurns":true,"cwd":c.workspace.path,"sandbox":"workspace-write","approvalPolicy":"on-request"]){r,e in
                resumed=(r["thread"] as? Obj)?["id"] as? String == tid
                if let e{print("resume error:",e.prefix(80))}
            }
            wait(10){resumed}
            print("Resumed:",resumed)
        }
        codex.end();exit(ok ? 0:1)
    }
}
