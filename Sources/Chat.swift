import SwiftUI
import AppKit

struct Reference:Identifiable{
    let id:String,letter:String,page:Int
    static func links(_ s:String)->[Reference]{
        let r=try! NSRegularExpression(pattern:"\\[\\[([A-Z]):([0-9]{1,5})\\]\\]")
        let ns=s as NSString
        var list=[Reference]()
        for m in r.matches(in:s,range:NSRange(location:0,length:ns.length)){
            let id=ns.substring(with:m.range)
            if !list.contains(where:{$0.id==id}){list.append(Reference(id:id,letter:ns.substring(with:m.range(at:1)),page:Int(ns.substring(with:m.range(at:2))) ?? 0))}
        }
        return list
    }
}
struct Message:View{
    let item:ChatEntry
    @ObservedObject var lib:Library
    @ViewState var expanded=false
    var body:some View{
        switch item.kind{
        case "user":
            HStack{Spacer(minLength:24);Text(item.text).lineSpacing(4).textSelection(.enabled).padding(.horizontal,15).padding(.vertical,11).background(Color.primary.opacity(0.065),in:RoundedRectangle(cornerRadius:17))}.padding(.vertical,6)
        case "tool":
            DisclosureGroup(isExpanded:$expanded){
                ScrollView{
                    Text(item.text.isEmpty ? "等待输出…":item.text).font(.system(size:12,design:.monospaced)).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading).padding(10)
                }.frame(maxHeight:225).background(wash,in:RoundedRectangle(cornerRadius:8))
            }label:{
                HStack(spacing:7){
                    Image(systemName:item.title.contains("终端") ? "terminal":item.title.contains("文件") ? "doc.badge.gearshape":"wrench.and.screwdriver")
                    Text(item.title).lineLimit(2).truncationMode(.middle)
                    Spacer()
                    if item.phase=="completed"{Image(systemName:"checkmark").foregroundStyle(teal)}
                    if item.phase=="failed"{Image(systemName:"exclamationmark.triangle").foregroundStyle(.orange)}
                }.foregroundStyle(.secondary).font(.system(size:13))
            }.help(item.title)
        case "answer":
            let refs=Reference.links(item.text)
            VStack(alignment:.leading,spacing:9){
                Text(verbatim:item.text).lineSpacing(5).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)
                if !refs.isEmpty{
                    LazyVGrid(columns:[GridItem(.adaptive(minimum:90),spacing:5)],alignment:.leading,spacing:6){
                        ForEach(refs){r in
                            Button{lib.selectCitation(r.letter,number:r.page)}label:{
                                Label("\(r.letter) · 第 \(r.page) 页",systemImage:"scope").font(.caption).padding(.horizontal,8).padding(.vertical,5).foregroundStyle(teal).background(teal.opacity(0.09),in:Capsule())
                            }.buttonStyle(.plain)
                        }
                    }
                }
                if !item.text.isEmpty{
                    HStack{
                        Icon("doc.on.doc","复制回复"){clipboard(item.text)}
                        Icon("square.and.arrow.down","将回复保存为 Markdown"){
                            let name="笔记-"+String(UUID().uuidString.prefix(8))+".md"
                            let url=lib.session.workspace.appendingPathComponent(name)
                            do{try item.text.write(to:url,atomically:true,encoding:.utf8);NSWorkspace.shared.activateFileViewerSelecting([url])}
                            catch{lib.issue=error.localizedDescription}
                        }
                    }.foregroundStyle(.secondary)
                }
            }
        default:
            VStack(alignment:.leading,spacing:5){
                Text(item.title).font(.headline)
                if !item.text.isEmpty {Text(item.text).font(.callout).textSelection(.enabled)}
            }.foregroundStyle(item.kind=="error" ? Color.orange:Color.secondary)
        }
    }
}
struct Composer:View{
    @ObservedObject var chat:Conversation
    @ObservedObject var lib:Library
    @ObservedObject var p:Paper
    private var empty:Bool {clean(chat.history.draft).isEmpty}
    func send(){if !empty && !chat.busy{chat.send(lib.context,p)}}
    var body:some View{
        VStack(alignment:.leading,spacing:9){
            if !chat.history.quote.isEmpty{
                HStack(alignment:.top){
                    Rectangle().fill(teal).frame(width:2,height:40)
                    Text(chat.history.quote).font(.callout).lineLimit(3).foregroundStyle(.secondary)
                    Spacer();Icon("xmark","移除选段"){chat.history.quote="";chat.later()}
                }
            }
            if let u=chat.attachment{
                HStack{Image(systemName:"photo");Text(u.lastPathComponent).font(.caption);Spacer();Icon("xmark","移除附件"){chat.attachment=nil}}
            }
            ComposerInput(text:$chat.history.draft,quote:chat.history.quote,send:send)
                .frame(maxWidth:.infinity,alignment:.topLeading)
                .overlay(alignment:.topLeading){
                    if chat.history.draft.isEmpty{
                        Text("问 Codex，或输入任务…").font(.system(size:15)).foregroundStyle(.tertiary)
                            .padding(.top,1).allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
                .onChange(of:chat.history.draft){_,_ in chat.later()}
            HStack(spacing:8){
                Menu{
                    Button("附上当前页图片"){chat.attach(p)}
                    Button("引用本页文字"){if let s=p.viewer.currentPage?.string{chat.quote(p,s,p.state.page+1)}}
                    Button("引用本文全部标注"){chat.quote(p,p.allMarks.map{"第 \($0.number) 页 · \($0.text)\n\($0.note)"}.joined(separator:"\n"),p.state.page+1)}.disabled(p.allMarks.isEmpty)
                    Divider()
                    Button("打开会话文件夹"){NSWorkspace.shared.open(chat.workspace)}
                }label:{Image(systemName:"plus").font(.system(size:16))}.fixedSize().menuStyle(.borderlessButton).help("引用原文或图片")
                ModelControls(chat:chat)
                Spacer(minLength:0)
                Button{if chat.busy{chat.stop()}else{send()}}label:{
                    Image(systemName:chat.busy ? "stop.fill":"arrow.up").font(.system(size:14,weight:.bold))
                        .frame(width:31,height:31).foregroundStyle(surface).background(Color.primary.opacity(!chat.busy && empty ? 0.25:1),in:Circle())
                }.buttonStyle(.plain).keyboardShortcut(.return,modifiers:.command)
                 .disabled(!chat.busy && empty).help(chat.busy ? "停止任务":"Enter 或 ⌘Enter 发送，Shift + Enter 换行")
            }
        }.padding(14).background(surface,in:RoundedRectangle(cornerRadius:19))
        .overlay(RoundedRectangle(cornerRadius:19).stroke(Color.primary.opacity(0.16)))
        .shadow(color:.black.opacity(0.045),radius:6,y:2)
    }
}
struct AgentPanel:View{
    @ObservedObject var lib:Library
    @ObservedObject var chat:Conversation
    @ObservedObject var p:Paper
    @ObservedObject var hub=Codex.shared
    @ViewState var reset=false
    @ViewState var renderFailed=false
    var busyMissing:Bool{lib.context.contains{$0.report==nil}}
    var body:some View{
        VStack(spacing:0){
            HStack(spacing:9){
                Image(systemName:"terminal").font(.headline)
                Text("Codex").font(.system(size:16,weight:.semibold))
                Circle().fill(hub.running ? teal:Color.secondary.opacity(0.45)).frame(width:7,height:7).help(hub.status)
                Spacer()
                if !lib.comparison.isEmpty{Button("结束对比"){lib.compare([])}.disabled(chat.busy)}
                Icon("folder","打开本会话文件夹"){NSWorkspace.shared.open(chat.workspace)}
                Icon("square.and.pencil","新对话，原记录会存档"){reset=true}.disabled(chat.busy)
            }.padding(.horizontal,16).frame(height:45)
            Divider()
            if lib.comparison.isEmpty{
                HStack{Image(systemName:"doc.text");Text("A · "+p.title).truncationMode(.tail).lineLimit(1);Spacer()}.font(.caption).foregroundStyle(.secondary).padding(.horizontal,16).padding(.top,11)
            }else{
                ScrollView(.horizontal,showsIndicators:false){
                    HStack{ForEach(Array(lib.context.enumerated()),id:\.element.id){i,d in
                        Button(String(UnicodeScalar(65+i)!)+" · "+short(d.title,19)){lib.select(d)}.buttonStyle(.plain).foregroundStyle(d.id==lib.current ? teal:.secondary).padding(6).background(teal.opacity(0.07),in:Capsule()).help(d.title)
                    }}.font(.caption).padding(.horizontal,14)
                }.padding(.top,10)
            }
            if chat.history.messages.isEmpty{
                Spacer()
                VStack(alignment:.leading,spacing:12){
                    Image(systemName:"text.magnifyingglass").font(.system(size:28,weight:.regular)).foregroundStyle(teal)
                    Text(lib.comparison.isEmpty ? "从这篇论文开始":"对比 \(lib.context.count) 篇论文").font(.system(size:21,weight:.semibold))
                    Text("可以查原文、检索文献、执行代码和生成笔记。调用记录会显示在这里。").foregroundStyle(.secondary).lineSpacing(4)
                    ForEach(lib.comparison.isEmpty ? ["梳理研究问题、方法和主要发现","检查训练集和验证集有没有重叠","生成一份带页码的精读笔记"] : ["对比各篇的样本、方法和验证设计","找出结论不一致的地方并核对原文","把方法学差异整理成 Markdown 表格"],id:\.self){s in
                        Button{chat.history.draft=s+"，请标出原文页码。"}label:{
                            HStack{Text(s).multilineTextAlignment(.leading);Spacer();Image(systemName:"arrow.up.left").font(.caption).foregroundStyle(.tertiary)}
                                .padding(12).background(Color.primary.opacity(0.035),in:RoundedRectangle(cornerRadius:10))
                        }.buttonStyle(.plain)
                    }
                }.padding(.horizontal,26)
                Spacer()
            }else if renderFailed{
                HStack{
                    Text("排版组件未能加载，暂时显示 Markdown 原文").font(.caption)
                    Spacer()
                    Button("重新加载"){renderFailed=false}
                }.padding(10)
                ScrollViewReader{proxy in
                    ScrollView{
                        LazyVStack(alignment:.leading,spacing:11){
                            ForEach(chat.history.messages){m in Message(item:m,lib:lib)}
                            Color.clear.frame(height:1).id("bottom")
                        }.padding(.horizontal,19).padding(.vertical,12)
                    }.onAppear{proxy.scrollTo("bottom",anchor:.bottom)}
                     .onChange(of:chat.revision){_,_ in if chat.busy {proxy.scrollTo("bottom",anchor:.bottom)}}
                }
            }else{
                RenderedTranscript(chat:chat,lib:lib,failed:$renderFailed)
                    .frame(maxWidth:.infinity,maxHeight:.infinity)
            }
            if let a=chat.approvals.first{
                VStack(alignment:.leading,spacing:7){
                    Text("Codex 请求授权").font(.headline)
                    ScrollView{Text(a.text).font(.system(size:12,design:.monospaced)).textSelection(.enabled)}.frame(maxHeight:130)
                    HStack{
                        Button("拒绝"){chat.approve(a,false)};Spacer()
                        Button(a.method=="item/permissions/requestApproval" ? "仅本轮授权":"仅允许这次"){chat.approve(a,true)}
                    }
                }.padding(12).background(Color.orange.opacity(0.1),in:RoundedRectangle(cornerRadius:12)).padding(.horizontal,14)
            }
            if chat.busy {
                HStack{ProgressView().controlSize(.small);Text(chat.stage);Spacer()}.font(.caption).padding(.horizontal,18)
            }
            Composer(chat:chat,lib:lib,p:p).padding(.horizontal,14).padding(.top,10)
            HStack{
                Text(busyMissing ? "全文未就绪，当前仅提供页面摘录":"按需查阅全文 · 发送时附当前页摘录").lineLimit(1)
                Spacer()
                if hub.mcp.contains(where:{$0.lowercased().contains("zotero")}){Text("Zotero MCP").foregroundStyle(teal)}
            }.font(.caption).foregroundStyle(.secondary).padding(.horizontal,20).padding(.vertical,10)
        }.background(surface)
        .confirmationDialog("新建对话？旧消息将保留在本机存档中。",isPresented:$reset){Button("新建对话"){chat.reset()}}
    }
}
