import AppKit
@main struct ModelTests {
    @MainActor static func wait(_ check:()->Bool) {
        let end=Date().addingTimeInterval(30)
        while !check() && Date()<end {
            _=RunLoop.current.run(mode:.default,before:Date().addingTimeInterval(0.05))
        }
        precondition(check(),"Timeout")
    }
    @MainActor static func main() throws {
        guard ProcessInfo.processInfo.environment["PAPERDESK_TEST_HOME"] != nil else{exit(2)}
        let live=CommandLine.arguments.contains("--live-list")
        let dir=URL(fileURLWithPath:fm.currentDirectoryPath)
        if !live {
            let stub=dir.appendingPathComponent("Tests/model-fixture.py").path
            guard fm.isExecutableFile(atPath:stub) else{exit(3)}
            UserDefaults.standard.setVolatileDomain(["codexPath":stub],forName:UserDefaults.argumentDomain)
        }
        let hub=Codex.shared
        precondition(live || hub.binary?.hasSuffix("model-fixture.py")==true)
        var callbacks=0
        hub.loadModels{err in if let err{print(err)};callbacks+=1}
        hub.loadModels{_ in callbacks+=1}
        wait{callbacks==2}
        let cat=hub.catalog
        guard !cat.models.isEmpty else{print(hub.modelIssue ?? "no models");exit(1)}
        let standard=cat.choice(model:"",effort:"")
        print("models",cat.models.count,"effective",standard.id,standard.effort ?? "unset", "levels",standard.levels)
        for m in cat.models{
            for level in m.efforts{
                let choice=cat.choice(model:m.id,effort:level)
                precondition(choice.parameters["model"] as? String==m.id && choice.parameters["effort"] as? String==level)
            }
            precondition(cat.choice(model:m.id,effort:"__unsupported__").effort==m.defaultEffort)
        }
        hub.loadModels(refresh:true){_ in callbacks+=1}
        wait{callbacks==3}
        precondition(hub.catalog==cat && hub.modelIssue==nil)
        print("PASS: catalog refresh and",cat.models.map{$0.efforts.count}.reduce(0,+),"advertised model/effort pairs")
        if live {hub.end();exit(0)}
        precondition(cat.models.count==5 && standard.effort=="xhigh" && standard.id=="local/alpha")
        let restored=try JSONDecoder().decode(History.self,from:Data(#"{"messages":[],"draft":"","quote":"","model":"custom/beta","effort":"xhigh"}"#.utf8))
        var old=restored;old.validateEffort(in:cat);precondition(old.effort=="")
        _=NSApplication.shared
        let p=Paper(url:dir.appendingPathComponent("dist/PaperDesk.app/Contents/Resources/Samples/Speech Screening.pdf"))!
        let c=Conversation("picker")
        func send(_ chat:Conversation){
            chat.history.draft="fixture";chat.send([p],p)
            wait{!chat.busy}
            precondition(chat.history.messages.last?.kind=="user")
        }
        send(c)
        c.chooseModel("custom/beta");c.chooseEffort("xhigh")
        precondition(c.history.effort.isEmpty)
        send(c)
        c.chooseEffort("none");send(c)
        c.chooseModel("custom/gamma");c.chooseEffort("future-level");send(c)
        c.chooseModel("custom/beta");precondition(c.history.effort=="none")
        let resume=Conversation("picker");send(resume)
        resume.chooseModel("simple");send(resume)
        resume.chooseModel("");send(resume)
        let log=try String(contentsOf:support.appendingPathComponent("rpc.jsonl"),encoding:.utf8)
        let got=try log.split(separator:"\n").map{try JSONSerialization.jsonObject(with:Data($0.utf8)) as! [String?]}
        let expected:[[String?]]=[
            ["thread/start","local/alpha","xhigh"],["turn/start","local/alpha","xhigh"],
            ["turn/start","custom/beta","max"],["turn/start","custom/beta","none"],
            ["turn/start","custom/gamma","future-level"],["thread/resume","custom/beta","none"],
            ["turn/start","custom/beta","none"],["turn/start","simple",nil],["turn/start","local/alpha","xhigh"]]
        precondition(got==expected,log)
        print("PASS: thread/start, turn/start, thread/resume, CLI defaults, invalid levels, none, no controls, new levels and persistence")
        for invalid in ["missing","transient"]{
            let stale=Conversation("recovery-"+invalid)
            stale.history.thread=invalid;stale.history.draft="retain me";stale.history.quote="selected text"
            let image=stale.workspace.appendingPathComponent("fixture.png")
            stale.attachment=image
            stale.send([p],p)
            wait{!stale.busy}
            precondition(stale.history.thread==(invalid=="missing" ? nil:invalid))
            precondition(stale.history.draft=="retain me" && stale.history.quote=="selected text" && stale.attachment==image)
            precondition(stale.history.messages.filter{$0.kind=="user"}.isEmpty)
            if invalid=="missing"{
                stale.send([p],p);wait{!stale.busy}
                precondition(stale.history.thread=="fixture-thread" && stale.history.draft=="" && stale.attachment==nil)
            }
        }
        let slow=Conversation("slow")
        slow.history.draft="cancel"
        slow.send([p],p)
        wait{slow.stage=="建立会话"}
        slow.stop()
        precondition(!slow.busy && slow.stage.isEmpty && slow.history.draft=="cancel" && slow.history.messages.last?.title=="已停止")
        let marker=Date().addingTimeInterval(0.45)
        wait{Date()>=marker}
        precondition(slow.history.thread==nil && !slow.opened)
        let configs=try String(contentsOf:support.appendingPathComponent("config.jsonl"),encoding:.utf8)
        precondition(!configs.contains("web_search") && configs.contains("model_reasoning_effort"))
        precondition(configs.split(separator:"\n").count>=expected.count)
        print("PASS: inherited web policy, thread recovery, retained drafts, attachments and cancellation")
        for (name,expected) in [
            ("order-answer",["user","answer"]),
            ("order-error",["user","answer","error"]),
            ("order-diff",["user","tool"]),
            ("order-command",["user","tool"])
        ]{
            let chat=Conversation(name)
            chat.history.thread=name
            chat.history.draft="USER_QUESTION"
            chat.send([p],p)
            wait{!chat.busy}
            let kinds=chat.history.messages.map(\.kind)
            precondition(kinds==expected,"\(name) got \(kinds)")
            precondition(chat.history.messages.first?.text=="USER_QUESTION" && chat.history.draft.isEmpty)
            if expected[1]=="answer"{precondition(chat.history.messages[1].text=="EARLY_ANSWER")}
            let reloaded=Conversation(name)
            precondition(reloaded.history.messages.map(\.kind)==expected)
        }
        print("PASS: early answer, error, diff and tool events preserve user-first order on disk")
        for name in ["order-stop-empty","order-stop-held"]{
            let chat=Conversation(name)
            chat.history.thread=name
            chat.history.draft="cancel while waiting for ID"
            chat.send([p],p)
            wait{chat.stage=="正在阅读" && (name=="order-stop-held" || chat.history.draft.isEmpty)}
            precondition(chat.busy && chat.turnID==nil)
            chat.stop()
            var revealed=false
            hub.call("fixture/reveal",["threadId":name]){_,_ in revealed=true}
            wait{revealed}
            precondition(chat.stopping && chat.stage=="正在停止" && chat.turnID=="turn-"+name)
            chat.stop()
            var count:Int?
            hub.call("fixture/finish",["threadId":name]){obj,_ in count=obj["count"] as? Int}
            wait{count != nil && !chat.busy}
            precondition(count==1 && chat.stage.isEmpty && chat.turnID==nil && !chat.stopping)
            precondition(chat.history.messages.map(\.kind)==["user","info"] && chat.history.messages.last?.title=="已停止")
        }
        print("PASS: delayed turn IDs and repeated stop notifications send exactly one interrupt")
        hub.end()
        UserDefaults.standard.setVolatileDomain(["codexPath":"   "+support.path+"  "],forName:UserDefaults.argumentDomain)
        precondition(hub.binary==nil)
        let cli=support.appendingPathComponent("broken")
        try "#!/bin/sh\necho 'invalid config: sensitive-fixture' >&2\nexit 7\n".write(to:cli,atomically:true,encoding:.utf8)
        try fm.setAttributes([.posixPermissions:0o700],ofItemAtPath:cli.path)
        UserDefaults.standard.setVolatileDomain(["codexPath":"  "+cli.path+"  "],forName:UserDefaults.argumentDomain)
        precondition(hub.binary==cli.path)
        var diagnostic:String?
        hub.ensure{diagnostic=$0}
        wait{diagnostic != nil}
        precondition(diagnostic!.contains("配置文件") && !diagnostic!.contains("sensitive-fixture"))
        print("PASS: executable validation and redacted exit diagnostics")
        exit(0)
    }
}
