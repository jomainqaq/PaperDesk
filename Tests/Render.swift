import AppKit
import WebKit
import SwiftUI

@main struct RenderingTest{
    @MainActor static func pause(_ seconds:TimeInterval) {
        let end=Date().addingTimeInterval(seconds)
        while Date()<end{_=RunLoop.main.run(mode:.default,before:Date().addingTimeInterval(0.025))}
    }
    @MainActor static func main() throws {
        guard ProcessInfo.processInfo.environment["PAPERDESK_TEST_HOME"] != nil else{exit(2)}
        _=NSApplication.shared
        let base=URL(fileURLWithPath:fm.currentDirectoryPath)
        let assets=base.appendingPathComponent("Renderer")
        let lib=Library.shared
        lib.open(base.appendingPathComponent("dist/PaperDesk.app/Contents/Resources/Samples/Speech Screening.pdf"))
        var failed=false
        let bridge=TranscriptBridge(chat:lib.session,library:lib){failed=true}
        let view=bridge.makeWebView(assets:assets)
        let w=NSWindow(contentRect:CGRect(x:0,y:0,width:490,height:860),styleMask:[.titled,.resizable],backing:.buffered,defer:false)
        w.contentView=view;w.orderBack(nil)
        func js(_ script:String)->Any?{
            var completed=false,out:Any?
            view.evaluateJavaScript(script){result,err in
                if let err {print("JS",err.localizedDescription.prefix(290))}
                out=result;completed=true
            }
            for _ in 0..<200{if completed {break};pause(0.04)}
            return out
        }
        func stats()->Obj{
            (js(#"""
            (()=>{
                const q=s=>document.querySelectorAll(s).length;
                const root=document.scrollingElement;
                return {ready:!!window.paperDesk,math:q('.katex'),display:q('.katex-display'),failures:q('.katex-error'),
                    raw:q('pre.source'),remaining:q('.language-math'),tables:q('table'),refs:q('button.cite'),code:q('.codebox'),hl:q('.hljs-keyword'),
                    fonts:[...document.fonts].filter(f=>f.status==='loaded'&&f.family.includes('KaTeX')).length,
                    headings:q('h1,h2,h3,h4'),links:q('a[href]'),tools:q('.tool details'),blocked:!window.untrustedExecuted&&!q('img,iframe,object'),
                    over:root.scrollWidth-root.clientWidth,height:root.scrollHeight,
                    wideInline:[...document.querySelectorAll('.inline-formula')].filter(e=>e.getBoundingClientRect().right>root.clientWidth&&!e.closest('.tablebox,.inline-flex')).length,
                    protected:q('[data-math-source]'),fallback:q('[data-math-source].whitespace-pre-wrap'),
                    mathScroll:q('[data-math-display]'),amounts:document.body.innerText.includes('$5 和 $20'),
                    codeLiteral:document.querySelector('pre code')?.textContent.includes('$a$')||false,
                    refsOutside:q('pre .cite,.katex .cite'),ansi:document.querySelector('pre.terminal')?.textContent.includes('\u001b')||false,
                    count:q('article'),error:window.fault||''}
            })()
            """#) as? Obj) ?? [:]
        }
        func snapshot(_ name:String) throws{
            var done=false
            view.takeSnapshot(with:nil){img,err in
                if let img,let d=img.tiffRepresentation,let png=NSBitmapImageRep(data:d)?.representation(using:.png,properties:[:]){
                    try? png.write(to:base.appendingPathComponent("Build/"+name+".png"))
                }
                done=true
            }
            for _ in 0..<140{if done{break};pause(0.05)}
        }
        var ok=true
        let fixture=try String(contentsOf:base.appendingPathComponent("Tests/transcript.md"),encoding:.utf8)
        var entry=ChatEntry(kind:"answer",title:"Codex",text:fixture)
        bridge.update([entry],revision:1)
        pause(1.7)
        for _ in 0..<45 {if failed || stats()["count"] as? Int==1{break};pause(0.12)}
        let f=stats()
        print("Fixture",jsonString(f))
        try snapshot("FormulaCheck")
        ok = !failed && f["math"] as? Int==8 && f["display"] as? Int==3 && f["refs"] as? Int==2 && f["failures"] as? Int==0 && f["blocked"] as? Bool==true && f["over"] as? Int==0 && f["tables"] as? Int==1 && f["code"] as? Int==1 && (f["fonts"] as? Int ?? 0)>0
        ok = ok && f["amounts"] as? Bool==true && f["codeLiteral"] as? Bool==true && f["protected"] as? Int==8
        _=js("document.querySelector('.cite').click()")
        pause(0.15)
        ok = ok && lib.active?.state.page==1
        _=js("document.querySelector('.tools button:last-child').click()")
        pause(0.15)
        ok = ok && stats()["raw"] as? Int==1
        _=js("document.querySelector('.tools button:last-child').click()")
        pause(0.15)
        ok = ok && stats()["math"] as? Int==8
        print("Navigation to page 2 and source toggle",ok)
        _=js("void (window.stableHeading=document.querySelector('h2'))")
        entry.text+="\n\n续写内容"
        bridge.update([entry],revision:2);pause(0.2)
        ok = ok && (js("window.stableHeading===document.querySelector('h2')") as? Bool==true)
        if !ok {print("HTML",String(describing:js("document.body.innerHTML.slice(0,820)")))}
        entry.text="测试未闭合的公式 \\[x^2"
        bridge.update([entry],revision:3);pause(0.2)
        entry.text += " + y^2\\]"
        bridge.update([entry],revision:4);pause(0.3)
        let stream=stats();print("stream",stream["math"] ?? -1)
        ok = ok && stream["math"] as? Int==1
        let literal=ChatEntry(kind:"user",title:"test",text:"# heading\n$5 **plain** [[A:1]] \\path")
        let diff=ChatEntry(kind:"tool",title:"文件差异",text:"+ <script>window.untrustedExecuted=true</script>")
        bridge.update([literal,diff],revision:50);pause(0.3)
        ok = ok && (js("!document.querySelector('.question h1,.question strong,.question .cite, .terminal script') && document.querySelector('.question').textContent.includes('$5 **plain** [[A:1]]') && !window.untrustedExecuted") as? Bool==true)
        print("Plain user quotation and escaped diff",ok)
        if CommandLine.arguments.count>1{
            guard let original=read(History.self,URL(fileURLWithPath:CommandLine.arguments[1])) else{exit(4)}
            let sample=original.messages
            let expected=sample.filter{$0.kind=="answer"}.reduce(0){$0+$1.text.components(separatedBy:"\\[").count+$1.text.components(separatedBy:"\\(").count-2}
            let start=Date()
            bridge.update(sample,revision:5);pause(0.5)
            let real=stats()
            print("Local history",jsonString(real),"source math",expected,"time",Date().timeIntervalSince(start))
            for width in [362,710]{
                w.setContentSize(CGSize(width:width,height:740));pause(0.3)
                let state=stats()
                print("Viewport",width,"overshoot",state["over"] ?? -1,"wide inline",state["wideInline"] ?? -1)
                ok = ok && state["over"] as? Int==0 && state["wideInline"] as? Int==0
            }
            ok = ok && real["math"] as? Int==expected && real["failures"] as? Int==0 && real["raw"] as? Int==0
        }
        bridge.detach();w.orderOut(nil)
        print("Renderer passed",ok)
        exit(ok ? 0:1)
    }
}
