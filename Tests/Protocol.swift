import AppKit
@main struct ProtocolTest {
    @MainActor static func main(){
        let h=Codex.shared
        let mode=CommandLine.arguments.contains("--turn")
        let c=Conversation("protocol-test")
        let deadline=Date().addingTimeInterval(mode ? 100:40)
        var done=false,ok=false
        h.ensure{err in
            if let err {print("initialize failed",err);done=true;return}
            print("initialize OK")
            let options:Obj=["cwd":c.workspace.path,"sandbox":"workspace-write","approvalPolicy":"on-request","ephemeral":true]
            h.call("thread/start",options){result,err in
                guard let thread=result["thread"] as? Obj,let tid=thread["id"] as? String else{print("thread/start failed",err ?? "unknown");done=true;return}
                print("thread/start OK",result["model"] as? String ?? "unknown")
                if !mode {done=true;ok=true;return}
                c.history.thread=tid;c.opened=true;h.bind(tid,to:c);c.busy=true
                h.call("turn/start",["threadId":tid,"input":[["type":"text","text":"Reply with the single word READY. Do not run tools.","text_elements":[]]]]){_,err in
                    if let err{print("turn failed",err);done=true}
                }
            }
        }
        while !done && Date()<deadline {
            _=RunLoop.current.run(mode:.default,before:Date().addingTimeInterval(0.05))
            if mode && c.history.thread != nil && !c.busy {
                ok=c.history.messages.contains{$0.kind=="answer" && $0.text.contains("READY")}
                if !ok { print("turn error",c.history.messages.filter{$0.kind=="error"}.last?.text.prefix(150) ?? "") }
                done=true
            }
        }
        print("models:",h.models.count,"Zotero MCP configured:",h.mcp.contains(where:{$0.localizedCaseInsensitiveContains("zotero")}),"success:",ok)
        h.end();exit(ok ? 0:1)
    }
}
