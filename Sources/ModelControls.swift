import SwiftUI

private func effortTitle(_ value:String)->String{
    let names=["none":"关闭","minimal":"最低","low":"低","medium":"中","high":"高","xhigh":"超高","max":"最大","ultra":"极高","persistent":"持续"]
    return names[value].map{"\($0) · \(value)"} ?? value
}

struct ModelBrowser:View {
    @ObservedObject var chat:Conversation
    @ObservedObject var hub=Codex.shared
    @Binding var presented:Bool
    @ViewState private var search=""
    @FocusState private var focus:Bool
    private var filtered:[CLIModel]{
        let term=clean(search)
        return hub.models.filter{m in
            term.isEmpty || [m.id,m.title,m.provider].contains{$0.localizedCaseInsensitiveContains(term)}
        }
    }
    func select(_ id:String){
        chat.chooseModel(id)
        presented=false
    }
    func row(id:String,head:String,sub:String)->some View{
        let selected=chat.history.model==id
        return Button{select(id)}label:{
            HStack(spacing:10){
                VStack(alignment:.leading,spacing:3){
                    Text(head).font(.system(size:13,weight:.medium)).lineLimit(1).truncationMode(.middle)
                    if !sub.isEmpty{Text(sub).font(.system(size:11,design:.monospaced)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)}
                }
                Spacer(minLength:4)
                if selected {Image(systemName:"checkmark").fontWeight(.semibold).foregroundStyle(teal)}
            }.padding(.horizontal,10).padding(.vertical,8).frame(maxWidth:.infinity,alignment:.leading)
                .background(selected ? teal.opacity(0.11):.clear,in:RoundedRectangle(cornerRadius:8))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).help(sub.isEmpty ? head : sub)
    }
    var body:some View{
        let options=filtered
        VStack(alignment:.leading,spacing:8){
            HStack(spacing:8){
                Text("Codex CLI 模型").font(.headline)
                if !hub.models.isEmpty {Text("\(hub.models.count)").foregroundStyle(.secondary).monospacedDigit()}
                Spacer()
                if hub.loadingModels {ProgressView().controlSize(.small)}
                Icon("arrow.clockwise","刷新模型和思考强度"){hub.loadModels(refresh:true)}.disabled(hub.loadingModels)
            }.padding(.horizontal,7)
            HStack{
                Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                TextField("搜索模型名称、服务商或 ID",text:$search).textFieldStyle(.plain)
                    .focused($focus).onSubmit{if let first=options.first,!clean(search).isEmpty{select(first.id)}}
                if !search.isEmpty{Icon("xmark.circle.fill","清空搜索"){search=""}.foregroundStyle(.secondary)}
            }.padding(.horizontal,10).frame(height:34).background(Color.secondary.opacity(0.09),in:RoundedRectangle(cornerRadius:8))
            if let error=hub.modelIssue{
                Text("刷新失败，\(short(error,105))").font(.caption).foregroundStyle(.orange).textSelection(.enabled)
            }
            if clean(search).isEmpty{
                row(id:"",head:"跟随 Codex CLI",sub:hub.catalog.defaultModel)
                Divider()
            }
            if options.isEmpty{
                Text(hub.loadingModels ? "正在读取本机模型…" : (hub.models.isEmpty ? "请检查 CLI 连接并重试":"未找到匹配的模型"))
                    .foregroundStyle(.secondary).frame(maxWidth:.infinity,minHeight:75)
            }else{
                ScrollViewReader{scroll in
                    ScrollView{
                        LazyVStack(alignment:.leading,spacing:2){
                            ForEach(Array(options.enumerated()),id:\.element.id){i,m in
                                if i==0 || options[i-1].provider != m.provider {
                                    Text(m.provider).font(.caption.weight(.medium)).foregroundStyle(.secondary).padding(.leading,10).padding(.top,6)
                                }
                                row(id:m.id,head:m.title,sub:m.id == m.title ? "":m.id).id(m.id)
                            }
                        }.padding(.trailing,5)
                    }.onAppear{
                        if !chat.history.model.isEmpty {scroll.scrollTo(chat.history.model,anchor:.center)}
                    }.onChange(of:search){_,_ in if let id=filtered.first?.id{scroll.scrollTo(id,anchor:.top)}}
                }.frame(height:324)
            }
        }.padding(12).frame(width:375).onAppear{focus=true}
    }
}
struct ModelControls:View {
    @ObservedObject var chat:Conversation
    @ObservedObject var hub=Codex.shared
    @ViewState private var showModels=false
    private var choice:ModelChoice{hub.catalog.choice(model:chat.history.model,effort:chat.history.effort)}
    private func reconcile(){
        if let model=choice.model,!chat.history.effort.isEmpty,!model.efforts.contains(chat.history.effort){
            chat.chooseEffort("")
        }
    }
    var body:some View{
        let active=choice
        let label=active.id.isEmpty ? (hub.loadingModels ? "读取模型…":"Codex CLI"):active.id
        let current=active.effort ?? (active.levels.isEmpty ? "自动":"默认")
        let sameAsCLI=chat.history.model.isEmpty
        HStack(spacing:9){
            Button{showModels.toggle()}label:{
                HStack(spacing:4){
                    if hub.modelIssue != nil {Image(systemName:"exclamationmark.circle").foregroundStyle(.orange)}
                    Text(label).font(.system(size:12,weight:.medium)).lineLimit(2)
                        .fixedSize(horizontal:false,vertical:true).multilineTextAlignment(.leading)
                        .truncationMode(.middle)
                    Image(systemName:"chevron.down").font(.system(size:9,weight:.medium))
                }.frame(minHeight:27).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(teal)
            .accessibilityLabel("选择模型 "+label)
            .help((sameAsCLI ? "跟随 Codex CLI · ":"")+label)
            .popover(isPresented:$showModels,arrowEdge:.bottom){ModelBrowser(chat:chat,presented:$showModels)}
            Menu{
                if let meta=active.model{
                    Text(meta.title)
                    Divider()
                    Picker("思考强度",selection:Binding(get:{chat.history.effort},set:chat.chooseEffort)){
                        Text((sameAsCLI ? "CLI 默认":"模型默认")+(active.preferred.map{" · "+$0} ?? "")).tag("")
                        ForEach(active.levels,id:\.self){value in
                            Text(effortTitle(value)).tag(value)
                        }
                    }.pickerStyle(.inline)
                }
            }label:{
                HStack(spacing:4){
                    Image(systemName:"gauge.with.dots.needle.50percent").font(.system(size:12))
                    Text(current).font(.system(size:12,weight:.medium))
                }
            }.menuStyle(.borderlessButton).fixedSize()
                .accessibilityLabel("思考强度 "+current)
                .help(active.levels.isEmpty ? "CLI 未提供可选思考强度" : "思考强度 · "+effortTitle(current))
                .disabled(active.levels.isEmpty)
        }.disabled(chat.busy)
        .onAppear{hub.loadModels();reconcile()}
        .onChange(of:hub.catalog){_,_ in reconcile()}
    }
}
