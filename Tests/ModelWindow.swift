import SwiftUI
import AppKit

/// Inspect the picker with an actual CLI catalog. No documents and no model turns.
@main struct ModelWindow {
    @MainActor static func pump(_ seconds:Double){
        let end=Date().addingTimeInterval(seconds)
        while Date()<end{_=RunLoop.main.run(mode:.default,before:Date().addingTimeInterval(0.04))}
    }
    @MainActor static func capture<V: View>(_ root:V,_ w:CGFloat,_ h:CGFloat,_ name:String) throws {
        let dims=CGSize(width:w,height:h)
        let frame=NSRect(origin:.zero,size:dims)
        let win=NSWindow(contentRect:frame,styleMask:[.titled,.resizable],backing:.buffered,defer:false)
        let host=NSHostingView(rootView:root)
        win.contentView=host
        win.setContentSize(dims)
        win.orderBack(nil);pump(0.55)
        host.layoutSubtreeIfNeeded()
        let bitmap=host.bitmapImageRepForCachingDisplay(in:host.bounds)!
        host.cacheDisplay(in:host.bounds,to:bitmap)
        try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:fm.currentDirectoryPath).appendingPathComponent("Build/"+name+".png"))
        print(name,host.bounds.width,host.bounds.height)
        win.orderOut(nil)
    }
    @MainActor static func main() throws {
        guard ProcessInfo.processInfo.environment["PAPERDESK_TEST_HOME"] != nil else{exit(2)}
        _=NSApplication.shared
        let cli=Codex.shared
        let library=Library.shared
        let sample=URL(fileURLWithPath:fm.currentDirectoryPath).appendingPathComponent("dist/PaperDesk.app/Contents/Resources/Samples/Speech Screening.pdf")
        library.open(sample)
        let chat=library.session
        let paper=library.active!
        let deadline=Date().addingTimeInterval(25)
        cli.loadModels()
        while cli.loadingModels && Date()<deadline{pump(0.1)}
        guard !cli.models.isEmpty else{print(cli.modelIssue ?? "No models");exit(1)}
        func composer(_ width:CGFloat,_ label:String)throws{
            try capture(Composer(chat:chat,lib:library,p:paper).padding(14).background(surface).tint(teal),width,164,label)
        }
        try composer(361,"ModelNarrow")
        if let model=cli.models.filter({$0.efforts.contains("persistent")}).max(by:{$0.id.count<$1.id.count}){
            chat.chooseModel(model.id);chat.chooseEffort("persistent")
            try composer(361,"ModelLongest")
            try composer(490,"ModelRegular")
        }
        try capture(ModelBrowser(chat:chat,presented:.constant(true)).background(surface).tint(teal),375,480,"ModelMenu")
        precondition(chat.history.messages.isEmpty && chat.history.thread==nil)
        library.quit();exit(0)
    }
}
