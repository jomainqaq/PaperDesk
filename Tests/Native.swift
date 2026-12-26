import AppKit
import PDFKit
import SwiftUI
import Translation

final class FixtureTranslation:URLProtocol {
    static var calls=0
    override class func canInit(with request:URLRequest)->Bool{request.url?.host=="fixture.paperdesk.invalid"}
    override class func canonicalRequest(for request:URLRequest)->URLRequest{request}
    override func startLoading(){
        Self.calls+=1
        let response=HTTPURLResponse(url:request.url!,statusCode:200,httpVersion:nil,headerFields:nil)!
        let text=Self.calls==1 ? "留作外部验证的研究中心。" : String(repeating:"研究团队在三家医院开发筛查模型，另留一家医院用于外部验证。判定阈值在测试之前已经确定。",count:12)
        let bytes=try! JSONSerialization.data(withJSONObject:["choices":[["message":["content":text]]]])
        client?.urlProtocol(self,didReceive:response,cacheStoragePolicy:.notAllowed)
        client?.urlProtocol(self,didLoad:bytes)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading(){}
}

@main struct NativeTests{
    @MainActor static func pump(_ seconds:TimeInterval=0.35){
        let end=Date().addingTimeInterval(seconds)
        while Date()<end {_ = RunLoop.main.run(mode:.default,before:Date().addingTimeInterval(0.02))}
    }
    @MainActor static func checkComposer(_ window:NSWindow,_ chat:Conversation){
        func locate(_ view:NSView)->DraftTextView?{
            if let input=view as? DraftTextView{return input}
            for child in view.subviews{if let input=locate(child){return input}}
            return nil
        }
        guard let editor=locate(window.contentView!),let scroll=editor.enclosingScrollView else{
            preconditionFailure("Missing chat input")
        }
        precondition(window.makeFirstResponder(editor))
        let previous=chat.history.messages.count
        let height=scroll.bounds.height
        func enter(_ flags:NSEvent.ModifierFlags=[],key:UInt16=36,repeated:Bool=false){
            let value=key==76 ? "\u{3}":"\r"
            let event=NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:flags,timestamp:ProcessInfo.processInfo.systemUptime,
                                      windowNumber:window.windowNumber,context:nil,characters:value,charactersIgnoringModifiers:value,
                                      isARepeat:repeated,keyCode:key)!
            editor.keyDown(with:event)
            pump(0.07)
        }
        func expect(_ text:String){
            precondition(editor.string==text && chat.history.draft==text)
            precondition(!chat.busy && chat.history.messages.count==previous)
        }
        chat.history.draft="第一段📚末尾";pump(0.15)
        let cut=("第一段📚" as NSString).length
        editor.setSelectedRange(NSRange(location:cut,length:0))
        enter(.shift)
        expect("第一段📚\n末尾")
        precondition(editor.selectedRange().location==cut+1)
        enter([.shift,.numericPad],key:76)
        expect("第一段📚\n\n末尾")
        editor.setSelectedRange(NSRange(location:cut+2,length:2))
        enter(.shift)
        expect("第一段📚\n\n\n")
        precondition(scroll.bounds.height>height)
        chat.history.draft=String(repeating:"这是一行测试文本\n",count:12)
        pump(0.2)
        precondition(scroll.bounds.height<=180 && editor.bounds.height>scroll.bounds.height)
        chat.history.draft="";pump(0.15)
        editor.setMarkedText("zhong",selectedRange:NSRange(location:5,length:0),replacementRange:NSRange(location:NSNotFound,length:0))
        precondition(editor.hasMarkedText())
        enter()
        precondition(!chat.busy && chat.history.messages.count==previous)
        editor.unmarkText()
        chat.history.draft="第一行";pump(0.15)
        enter(.shift)
        editor.insertText("第二行",replacementRange:editor.selectedRange())
        enter(repeated:true)
        expect("第一行\n第二行")
        enter()
        let end=Date().addingTimeInterval(10)
        while chat.busy && Date()<end{pump(0.05)}
        pump(0.15)
        precondition(chat.history.messages.count==previous+1 && chat.history.messages.last?.kind=="user")
        precondition(chat.history.messages.last?.text=="第一行\n第二行")
        precondition(chat.history.draft.isEmpty && editor.string.isEmpty)
        print("PASS · Shift+Enter, keypad, selection, emoji, multiline resize, marked text and single submission")
    }
    @MainActor static func main() throws {
        guard ProcessInfo.processInfo.environment["PAPERDESK_TEST_HOME"] != nil else{exit(2)}
        let gui=CommandLine.arguments.contains("--ui")
        _=URLProtocol.registerClass(FixtureTranslation.self)
        TranslateAPI.session=TranslateAPI.makeSession(protocolClasses:[FixtureTranslation.self])
        let fixture=URL(fileURLWithPath:fm.currentDirectoryPath).appendingPathComponent("Tests/model-fixture.py").path
        guard fm.isExecutableFile(atPath:fixture) else{exit(3)}
        UserDefaults.standard.setVolatileDomain(["provider":true,"autoTranslate":gui,"endpoint":"https://fixture.paperdesk.invalid/v1","translationModel":"fixture","codexPath":fixture],forName:UserDefaults.argumentDomain)
        precondition(Codex.shared.binary==fixture)
        _=NSApplication.shared
        let cwd=URL(fileURLWithPath:fm.currentDirectoryPath)
        let dir=cwd.appendingPathComponent("dist/PaperDesk.app/Contents/Resources/Samples")
        let a=dir.appendingPathComponent("Speech Screening.pdf"),b=dir.appendingPathComponent("Multisite Study.pdf")
        let bytes=try Data(contentsOf:a)
        let lib=Library.shared
        lib.open(a);lib.open(b);assert(lib.papers.count==2)
        let first=lib.papers[0],second=lib.papers[1]
        lib.select(first)
        var window:NSWindow?
        var host:NSHostingView<MainView>?
        func snapshot(_ name:String){
            guard let h=host else{return}
            pump()
            h.layoutSubtreeIfNeeded()
            if let rep=h.bitmapImageRepForCachingDisplay(in:h.bounds){
                h.cacheDisplay(in:h.bounds,to:rep)
                try? rep.representation(using:.png,properties:[:])?.write(to:cwd.appendingPathComponent("Build/"+name+".png"))
            }
        }
        if gui{
            let w=NSWindow(contentRect:NSRect(x:0,y:0,width:1270,height:840),styleMask:[.titled,.resizable,.closable],backing:.buffered,defer:false)
            let h=NSHostingView(rootView:MainView(lib:lib))
            w.contentView=h;w.setContentSize(NSSize(width:1270,height:840));window=w;host=h
            w.orderBack(nil)
        }else{first.viewer.frame=CGRect(x:0,y:0,width:660,height:740);first.layout(660)}
        pump(0.8)
        assert(first.count==2 && second.count==2)
        guard let sel=first.pdf.findString("held-out site",fromSelection:nil,withOptions:.caseInsensitive) else{throw CocoaError(.fileReadCorruptFile)}
        first.present(sel)
        guard let s=first.selection else{throw CocoaError(.fileReadCorruptFile)}
        print("Selection",s.text,"lines",s.visibleLines.count,"boxes",s.boxes.count)
        assert(s.page==1 && !s.boxes.isEmpty)
        snapshot("Selection")
        first.paragraph()
        pump()
        print("Paragraph",first.selection?.text.count ?? 0)
        if gui {
            guard let multi=first.selection,let clip=first.viewer.documentView?.enclosingScrollView?.contentView,
                  let firstLine=multi.visibleLines.first,multi.visibleLines.count>=2 else{throw CocoaError(.fileReadUnknown)}
            snapshot("TranslationLong")
            let n=FixtureTranslation.calls
            let before=clip.bounds.origin
            clip.scroll(to:CGPoint(x:before.x,y:before.y+(clip.isFlipped ? 125 : -125)))
            pump()
            guard let moved=first.selection?.visibleLines.first else{throw CocoaError(.fileReadUnknown)}
            print("Reprojection",firstLine.minY,moved.minY,"same id",first.selection?.id==multi.id,"calls",n,FixtureTranslation.calls)
            assert(moved.minY<firstLine.minY-100 && first.selection?.id==multi.id)
            snapshot("TranslationScrolled")
            first.zoom(0.15);pump()
            assert(first.selection?.id==multi.id && first.selection?.visibleLines.first?.width != moved.width)
            window?.setContentSize(NSSize(width:890,height:600));pump()
            snapshot("TranslationNarrow")
            let narrow=SelectionLayout(viewport:first.viewer.bounds.size,lines:first.selection!.visibleLines,preferredWidth:630,editing:false)
            print("Narrow viewport",narrow.viewport,"selection",narrow.bounds,"textLimit",narrow.textLimit)
            assert(FixtureTranslation.calls==n && n>=2)
            window?.setContentSize(NSSize(width:1270,height:840));pump()
            first.zoom(0);pump()
        }
        first.mark("Native note test",color:1)
        assert(first.state.marks.count==1)
        first.jump(1);first.flush()
        lib.session.history.draft="first draft"
        lib.select(second);assert(lib.session.history.draft.isEmpty)
        let c=support.appendingPathComponent("Third.pdf")
        try bytes.write(to:c)
        lib.open(c)
        let third=lib.active!
        lib.select(first);lib.compare([first.id,second.id])
        let comparing=lib.session
        comparing.busy=true
        comparing.approvals=[Approval(rpc:17,method:"item/commandExecution/requestApproval",text:"fixture",permissions:[:])]
        lib.showingChat=false
        lib.select(third);lib.open(c);lib.compare([]);lib.close(first)
        assert(lib.current==first.id && lib.session===comparing && lib.showingChat)
        assert(lib.papers.count==3 && lib.context.map(\.id)==[first.id,second.id] && lib.session.approvals.count==1)
        lib.select(second);lib.open(a)
        assert(lib.current==first.id && lib.session===comparing)
        lib.session.stop();lib.issue=""
        assert(!comparing.busy && comparing.approvals.isEmpty)
        lib.close(third)
        print("PASS · busy comparison keeps participant tabs, stop and approval controls")
        let msg=try lib.session.prompt(lib.context,active:second,question:"compare")
        assert(msg.contains("[A]") && msg.contains("[B]"))
        lib.session.add("user","你","比较两篇示例论文的验证过程。")
        lib.session.event("item/completed",["item":["type":"commandExecution","id":"test-cmd","command":"wc -l *.txt","aggregatedOutput":"2 files","status":"completed"]])
        lib.session.event("item/agentMessage/delta",["itemId":"test-reply","delta":"第一篇使用固定验证医院 [[A:2]]，第二篇轮换验证医院 [[B:1]]。"])
        assert(Reference.links(lib.session.history.messages.last!.text).count==2)
        lib.selectCitation("A",number:2)
        pump()
        assert(lib.active===first && first.state.page==1)
        snapshot("Compare")
        lib.compare([]);assert(lib.session.history.draft=="first draft")
        lib.close(first);lib.open(a);pump()
        let reopened=lib.active!
        assert(reopened.state.marks.first?.note=="Native note test")
        assert(reopened.state.page==1)
        guard let report=reopened.report else{throw CocoaError(.fileReadUnknown)}
        let raw=try String(contentsOf:reopened.dir.appendingPathComponent("paper.txt"),encoding:.utf8)
        assert(report.empty.isEmpty && raw.contains("0.42"))
        let unchanged=try Data(contentsOf:a)
        assert(unchanged==bytes)
        let ticket=UUID().uuidString.lowercased()
        let path=fm.temporaryDirectory.appendingPathComponent("paperdesk-"+ticket+".json")
        let z:Obj=["path":a.path,"pageIndex":0,"quote":"held-out site","itemKey":"EXAMPLE1","marks":[["id":"z1","boxes":[["page":0,"rect":[[20,35],[85,10]]]],"text":"selection","note":"example","color":1,"external":true,"style":"underline"]]]
        try JSONSerialization.data(withJSONObject:z).write(to:path)
        let url=URL(string:"paperdesk://open/"+ticket)!
        for prefix in ["paperdesk://open/extra/","paperdesk://open//","paperdesk://user@open/"] {
            assert(Bridge.receive(URL(string:prefix+ticket)!)==nil && fm.fileExists(atPath:path.path))
        }
        lib.receive(url);pump()
        assert(reopened.state.external.count==1 && lib.session.history.quote.contains("held-out site") && !fm.fileExists(atPath:path.path))
        assert(reopened.state.page==0)
        assert(reopened.pdf.page(at:0)!.annotations.contains{$0.type?.lowercased()=="underline"})
        for bad in [Data("broken".utf8),Data(#"{"path":"/tmp/not-pdf.txt"}"#.utf8),Data(count:15_000_000)] {
            try bad.write(to:path)
            assert(Bridge.receive(url)==nil && !fm.fileExists(atPath:path.path))
        }
        try fm.createSymbolicLink(at:path,withDestinationURL:c)
        assert(Bridge.receive(url)==nil && fm.fileExists(atPath:c.path))
        try fm.removeItem(at:path)
        print("PASS · strict URI, invalid ticket cleanup, symlink rejection and underline preservation")
        snapshot("Reader")
        if let window{
            lib.open(c);pump()
            checkComposer(window,lib.session)
        }
        print("PASS · native PDF, index, marks, untouched original, tab restore, citations, handoff")
        lib.quit()
        window?.orderOut(nil)
        exit(0)
    }
}
