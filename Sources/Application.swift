import SwiftUI
import AppKit

@MainActor final class AppDelegate:NSObject,NSApplicationDelegate{
    func applicationDidFinishLaunching(_ notification:Notification){
        NSWindow.allowsAutomaticWindowTabbing=false
        NSApp.activate(ignoringOtherApps:true)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool{true}
    func applicationWillTerminate(_ notification:Notification){Library.shared.quit()}
}
@main struct PaperDeskApp:App{
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @ObservedObject var lib=Library.shared
    var body:some Scene{
        Window("PaperDesk",id:"reader"){
            MainView(lib:lib)
              .onOpenURL{url in lib.receive(url)}
              .onReceive(NotificationCenter.default.publisher(for:NSApplication.willResignActiveNotification)){_ in lib.saveAll()}
        }.defaultSize(width:1320,height:865)
        .commands{
            CommandGroup(replacing:.newItem){
                Button("打开 PDF…"){lib.browse()}.keyboardShortcut("o")
                Button("试读示例论文"){lib.openSamples()}
                Button("关闭当前论文"){if let p=lib.active{lib.close(p)}}.keyboardShortcut("w",modifiers:[.command,.shift]).disabled(lib.active==nil)
                Divider()
                Button("打开数据目录"){NSWorkspace.shared.open(support)}
                Button("导出本文标注"){if let p=lib.active{lib.exportNotes(p)}}.disabled(lib.active==nil)
            }
            CommandMenu("阅读"){
                Button("放大"){lib.active?.zoom(0.1)}.keyboardShortcut("=")
                Button("缩小"){lib.active?.zoom(-0.1)}.keyboardShortcut("-")
                Button("适合宽度"){lib.active?.zoom(0)}.keyboardShortcut("0")
                Divider()
                Button("显示或隐藏 Codex"){lib.showingChat.toggle()}.keyboardShortcut("b",modifiers:[.command,.option])
                Button("显示或隐藏标注"){lib.active?.showMarks.toggle()}.keyboardShortcut("m",modifiers:[.command,.shift])
                Button("对比论文"){if !lib.session.busy{lib.choosing=true}else{lib.showingChat=true}}.disabled(lib.papers.count<2)
            }
        }
        Settings{Preferences()}
    }
}
