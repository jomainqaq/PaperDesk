import SwiftUI
import PDFKit
import UniformTypeIdentifiers

struct StartPage:View{
    @ObservedObject var lib:Library
    var body:some View{
        HStack(spacing:45){
            VStack(alignment:.leading,spacing:19){
                Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:82,height:82).padding(.leading,-6)
                Text("PaperDesk").font(.system(size:37,weight:.semibold,design:.rounded))
                Text("在原文旁，与 Codex 一起读论文。").font(.system(size:17)).foregroundStyle(.secondary)
                Button{lib.browse()}label:{Label("打开 PDF",systemImage:"folder").frame(width:168)}.buttonStyle(.borderedProminent).controlSize(.large)
                Button{lib.openSamples()}label:{Label("试读两篇示例论文",systemImage:"books.vertical")}.buttonStyle(.plain).foregroundStyle(teal)
                Divider().padding(.trailing,30)
                Text("也可以拖入 PDF，或从 Zotero 工具栏点击「打开精读」。").font(.callout).foregroundStyle(.secondary).lineSpacing(4)
                if let plugin=Bundle.main.url(forResource:"PaperDesk",withExtension:"xpi"){
                    Button("在 Finder 中显示 Zotero 插件"){NSWorkspace.shared.activateFileViewerSelecting([plugin])}.buttonStyle(.link)
                }
            }.frame(width:295,alignment:.leading)
            VStack(alignment:.leading,spacing:17){
                if lib.recents.isEmpty{
                    Text("开始精读").font(.title2.bold())
                    ForEach([["text.cursor","在原文旁翻译","双击单词或拖选句段，可添加高亮和批注。"],["terminal","按页核对来源","点击 Codex 的页码引用，回到对应 PDF。"],["rectangle.split.2x1","比较多篇论文","一次打开多个文件，再选择想要对比的论文。"]],id:\.first){a in
                        HStack(alignment:.top,spacing:16){
                            Image(systemName:a[0]).font(.title2).foregroundStyle(teal).frame(width:24)
                            VStack(alignment:.leading,spacing:6){Text(a[1]).font(.headline);Text(a[2]).foregroundStyle(.secondary).lineSpacing(3)}
                        }.padding(.vertical,7)
                    }
                }else{
                    Text("最近阅读").font(.title2.bold())
                    ScrollView{
                        VStack(alignment:.leading,spacing:4){ForEach(lib.recents,id:\.self){path in
                            Button{lib.open(URL(fileURLWithPath:path))}label:{
                                HStack{Image(systemName:"doc.text").foregroundStyle(teal);Text((path as NSString).lastPathComponent).lineLimit(2).multilineTextAlignment(.leading);Spacer()}
                                    .padding(.vertical,8).contentShape(Rectangle())
                            }.buttonStyle(.plain).help(path)
                            Divider()
                        }}
                    }.frame(height:254)
                    Button("清空最近列表"){lib.clearRecent()}.buttonStyle(.link)
                }
            }.padding(30).frame(width:358,alignment:.leading).background(surface,in:RoundedRectangle(cornerRadius:22)).shadow(color:.black.opacity(0.04),radius:14,y:5)
        }.padding(34).frame(maxWidth:.infinity,maxHeight:.infinity).background(wash)
    }
}
struct TopBar:View{
    @ObservedObject var chat:Conversation
    @ObservedObject var lib:Library
    var body:some View{
        HStack(spacing:7){
            Icon("folder.badge.plus","打开论文 ⌘O"){lib.browse()}
            Divider().frame(height:20)
            ScrollViewReader{proxy in
                ScrollView(.horizontal,showsIndicators:false){
                    HStack(spacing:5){
                        ForEach(lib.papers){p in
                            HStack(spacing:5){
                                Button{lib.select(p)}label:{
                                    HStack(spacing:6){
                                        Image(systemName:"doc.text").foregroundStyle(p.id==lib.current ? teal:Color.secondary)
                                        Text(p.title).lineLimit(1).truncationMode(.middle).frame(maxWidth:178,alignment:.leading)
                                    }.contentShape(Rectangle())
                                }.buttonStyle(.plain).disabled(lib.lockedComparison && !lib.comparison.contains(p.id))
                                .help(lib.lockedComparison && !lib.comparison.contains(p.id) ? "对比任务结束后可切换":p.title)
                                Button{lib.close(p)}label:{Image(systemName:"xmark").font(.system(size:10,weight:.medium)).foregroundStyle(.secondary).frame(width:18,height:20)}.buttonStyle(.plain)
                                    .disabled(lib.lockedComparison && lib.comparison.contains(p.id))
                            }.padding(.leading,11).padding(.trailing,5).frame(height:33)
                                .background(p.id==lib.current ? surface:.clear,in:RoundedRectangle(cornerRadius:9)).id(p.id)
                        }
                    }
                }.onChange(of:lib.current){_,id in proxy.scrollTo(id,anchor:.center)}
            }
            if !lib.papers.isEmpty{
                if lib.papers.count>1 {
                    Button{lib.choosing=true}label:{Label(lib.comparison.isEmpty ? "对比论文":"对比 \(lib.comparison.count) 篇",systemImage:"square.split.2x1")}.disabled(chat.busy)
                }
                Icon("sidebar.right","显示或隐藏 Codex"){lib.showingChat.toggle()}.foregroundStyle(lib.showingChat ? teal:.secondary)
            }
            SettingsLink{Image(systemName:"gearshape").font(.system(size:14)).frame(width:25,height:25)}.buttonStyle(.plain).help("设置")
        }.padding(.horizontal,13).frame(height:48).background(wash)
    }
}
struct MainView:View{
    @ObservedObject var lib:Library
    @AppStorage("pdfFraction") var fraction=0.59
    @ViewState var origin:Double?
    @ViewState var dropping=false
    var body:some View{
        VStack(spacing:0){
            TopBar(chat:lib.session,lib:lib)
            Divider()
            if let p=lib.active{
                GeometryReader{geo in
                    let left=lib.showingChat ? max(405,min(geo.size.width-361,geo.size.width*fraction)):geo.size.width
                    HStack(spacing:0){
                        Reader(p:p,lib:lib).id(p.id).frame(width:left)
                        if lib.showingChat{
                            Divider()
                            AgentPanel(lib:lib,chat:lib.session,p:p).id(lib.session.id).frame(maxWidth:.infinity)
                        }
                    }.frame(width:geo.size.width,height:geo.size.height)
                    if lib.showingChat {
                        Rectangle().fill(Color.clear).frame(width:11,height:geo.size.height).contentShape(Rectangle())
                            .overlay(Capsule().fill(Color.secondary.opacity(0.48)).frame(width:4,height:36))
                            .onHover{v in if v{NSCursor.resizeLeftRight.push()}else{NSCursor.pop()}}
                            .gesture(DragGesture(minimumDistance:1,coordinateSpace:.global).onChanged{v in
                                if origin==nil {origin=left}
                                fraction=max(405,min(geo.size.width-361,(origin ?? left)+v.translation.width))/geo.size.width
                            }.onEnded{_ in origin=nil})
                            .onTapGesture(count:2){fraction=0.59}
                            .offset(x:left-5)
                    }
                }
            }else{StartPage(lib:lib)}
        }
        .frame(minWidth:850,minHeight:590).tint(teal)
        .overlay{if dropping{RoundedRectangle(cornerRadius:12).stroke(teal,lineWidth:3).padding(6).allowsHitTesting(false)}}
        .onDrop(of:[UTType.fileURL],isTargeted:$dropping){providers in
            for item in providers {
                item.loadDataRepresentation(forTypeIdentifier:UTType.fileURL.identifier){data,_ in
                    if let data,let url=URL(dataRepresentation:data,relativeTo:nil),url.isFileURL{DispatchQueue.main.async{lib.open(url)}}
                }
            };return true
        }
        .sheet(isPresented:$lib.choosing){ComparePicker(lib)}
        .alert("PaperDesk",isPresented:Binding(get:{!lib.issue.isEmpty},set:{_ in lib.issue=""})){Button("知道了"){lib.issue=""}}message:{Text(lib.issue)}
    }
}
