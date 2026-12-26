import SwiftUI
import UniformTypeIdentifiers
import PDFKit

@MainActor final class Library:ObservableObject {
    static let shared=Library()
    @Published var papers=[Paper]()
    @Published var current=""
    @Published var comparison=[String]()
    @Published var showingChat=true
    @Published var issue=""
    private static let isTest=ProcessInfo.processInfo.environment["PAPERDESK_TEST_HOME"] != nil
    @Published var recents=Library.isTest ? [] : UserDefaults.standard.stringArray(forKey:"recent") ?? []
    @Published var choosing=false
    @Published var session=Conversation("start")
    private var chats=[String:Conversation]()
    var active:Paper? {papers.first{$0.id==current}}
    var lockedComparison:Bool{!comparison.isEmpty && session.busy}
    func clearRecent(){
        recents=[]
        if !Self.isTest{UserDefaults.standard.removeObject(forKey:"recent")}
    }
    private func conversation(_ key:String)->Conversation{
        if let cached=chats[key]{return cached}
        let chat=Conversation(key);chats[key]=chat
        return chat
    }
    var context:[Paper] {
        if comparison.isEmpty{return active.map{[$0]} ?? []}
        return comparison.compactMap{k in papers.first{$0.id==k}}
    }
    func select(_ paper:Paper) {
        if lockedComparison && !comparison.contains(paper.id){
            showingChat=true
            issue="对比任务仍在进行。请先完成或停止任务，再切换到其他论文。"
            return
        }
        current=paper.id
        if !comparison.contains(current) {comparison=[]}
        change()
    }
    func change(){
        session.flush()
        let key=comparison.isEmpty ? current:"compare-"+digest(comparison.joined(separator:","))
        session=conversation(key)
    }
    func compare(_ ids:[String]){
        if session.busy{showingChat=true;return}
        comparison=ids.count>1 ? ids : []
        if !comparison.isEmpty && !comparison.contains(current) {current=comparison[0]}
        showingChat=true;change()
    }
    func browse(){
        let p=NSOpenPanel()
        p.allowedContentTypes=[.pdf];p.canChooseDirectories=false;p.allowsMultipleSelection=true
        p.prompt="打开论文"
        if p.runModal() == .OK {for u in p.urls {open(u)}}
    }
    func receive(_ url:URL){
        if url.isFileURL{open(url)}
        else if let b=Bridge.receive(url){open(URL(fileURLWithPath:b.path),b)}
        else { issue="跳转信息已失效，请从 Zotero 重新打开。" }
        NSApp.activate(ignoringOtherApps:true)
    }
    func open(_ url:URL,_ meta:Bridge?=nil){
        let path=url.standardizedFileURL.resolvingSymlinksInPath()
        let item:Paper
        if let old=papers.first(where:{$0.url==path}) {item=old;if let meta{item.accept(meta)}}
        else if let fresh=Paper(url:path,bridge:meta) {papers.append(fresh);item=fresh}
        else {issue="无法读取 \(url.lastPathComponent)。请检查文件是否在本机、可访问且未加密。";return}
        let keepComparison=lockedComparison
        if !keepComparison{comparison=[]}
        if keepComparison && !comparison.contains(item.id){
            showingChat=true
            issue="论文已在后台标签打开。当前对比任务结束或停止后即可切换。"
        }else{select(item)}
        if let s=meta?.quote,!clean(s).isEmpty {
            let target=keepComparison ? conversation(item.id):session
            target.quote(item,short(s,12000),item.state.page+1);showingChat=true
        }
        recents=[path.path]+recents.filter{$0 != path.path}.prefix(14)
        if !Self.isTest{UserDefaults.standard.set(recents,forKey:"recent")}
    }
    func close(_ p:Paper){
        guard let i=papers.firstIndex(where:{$0.id==p.id}) else{return}
        if chats[p.id]?.busy==true || (comparison.contains(p.id) && session.busy) {issue="请先停止该论文正在运行的任务。";return}
        p.dispose();papers.remove(at:i)
        if comparison.contains(p.id){comparison=[]}
        if current==p.id {current=papers.isEmpty ? "start" : papers[min(i,papers.count-1)].id}
        change()
    }
    func selectCitation(_ letter:String,number:Int){
        guard let n=letter.utf8.first,n>=65,n<=90 else{return}
        let i=Int(n)-65
        guard context.indices.contains(i) else{return}
        let p=context[i]
        guard number>0,number<=p.count else{issue="引用页码超出论文范围，请核实原文。";return}
        select(p);p.locate(number)
        DispatchQueue.main.async{p.locate(number)}
    }
    func saveAll(){
        papers.forEach{$0.flush()};session.flush();chats.values.forEach{$0.flush()}
    }
    func quit(){saveAll();Codex.shared.end()}
    func openSamples(){
        guard let dir=Bundle.main.resourceURL?.appendingPathComponent("Samples") else{return}
        for name in ["Speech Screening","Multisite Study"] {open(dir.appendingPathComponent(name+".pdf"))}
        if let sample=papers.first(where:{$0.url.lastPathComponent=="Speech Screening.pdf"}){select(sample)}
    }
    func exportNotes(_ p:Paper){
        let panel=NSSavePanel();panel.allowedContentTypes=[UTType(filenameExtension:"md") ?? .plainText];panel.allowsOtherFileTypes=true
        panel.nameFieldStringValue=p.url.deletingPathExtension().lastPathComponent+"-标注.md"
        if panel.runModal() == .OK,let dest=panel.url {
            let text="# \(p.title)\n\n"+p.allMarks.sorted{$0.number<$1.number}.map{m in
                "## PDF 第 \(m.number) 页\n\n> "+m.text.replacingOccurrences(of:"\n",with:"\n> ")+"\n\n"+m.note
            }.joined(separator:"\n\n")
            do{try text.write(to:dest,atomically:true,encoding:.utf8)}catch{issue=error.localizedDescription}
        }
    }
}
struct Icon: View{
    let name:String,tip:String,action:()->Void
    init(_ name:String,_ tip:String,_ action:@escaping()->Void){self.name=name;self.tip=tip;self.action=action}
    var body:some View{Button(action:action){Image(systemName:name).font(.system(size:14,weight:.medium)).frame(width:24,height:26).contentShape(Rectangle())}.buttonStyle(.plain).help(tip).accessibilityLabel(Text(tip))}
}
let teal=Color(nsColor:NSColor(name:nil){a in
    a.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua ? NSColor(red:0.42,green:0.83,blue:0.77,alpha:1):NSColor(red:0.05,green:0.42,blue:0.39,alpha:1)
})
let surface=Color(nsColor:.textBackgroundColor)
let wash=Color(nsColor:.windowBackgroundColor)
struct ComparePicker:View{
    @ObservedObject var lib:Library
    @ViewState var chosen:Set<String>
    init(_ lib:Library){self.lib=lib;_chosen=State(initialValue:Set(lib.comparison.isEmpty ? lib.papers.prefix(10).map(\.id):lib.comparison))}
    var body:some View{
        VStack(alignment:.leading,spacing:16){
            Text("对比论文").font(.title2.bold())
            Text("所选论文共享一段独立对话。点击引用即可切换到对应原文。").foregroundStyle(.secondary)
            ScrollView{
                VStack(alignment:.leading,spacing:12){
                    ForEach(lib.papers){p in Toggle(p.title,isOn:Binding(get:{chosen.contains(p.id)},set:{ v in if v{chosen.insert(p.id)}else{chosen.remove(p.id)} })).lineLimit(2)}
                }.frame(maxWidth:.infinity,alignment:.leading)
            }.frame(height:175)
            HStack{Text("已选 \(chosen.count) 篇，最多 26 篇").foregroundStyle(.secondary);Spacer()
                Button("取消"){lib.choosing=false}.keyboardShortcut(.cancelAction)
                Button("开始对比"){lib.compare(lib.papers.map(\.id).filter{chosen.contains($0)});lib.choosing=false}.keyboardShortcut(.defaultAction).disabled(!(2...26).contains(chosen.count))
            }
        }.padding(24).frame(width:455)
    }
}
typealias ViewState<Value> = SwiftUI.State<Value>
