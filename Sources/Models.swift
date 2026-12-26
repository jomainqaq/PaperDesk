import Foundation

/// Preserve the CLI's opaque model and effort strings, including provider prefixes.
struct CLIModel: Identifiable,Equatable {
    let id:String
    let title:String
    let efforts:[String]
    let defaultEffort:String?
    var provider:String {
        guard let slash=id.firstIndex(of:"/") else{return "Codex"}
        return String(id[..<slash])
    }
    init?(_ data:Obj){
        guard data["hidden"] as? Bool != true else{return nil}
        let name=clean(data["model"] as? String ?? "")
        id=name.isEmpty ? clean(data["id"] as? String ?? "") : name
        guard !id.isEmpty else{return nil}
        let label=clean(data["displayName"] as? String ?? "")
        title=label.isEmpty ? id : label
        var levels=[String]()
        for value in data["supportedReasoningEfforts"] as? [Any] ?? [] {
            let level=clean((value as? Obj)?["reasoningEffort"] as? String ?? value as? String ?? "")
            if !level.isEmpty && !levels.contains(level){levels.append(level)}
        }
        efforts=levels
        let d=data["defaultReasoningEffort"] as? String ?? ""
        defaultEffort=levels.contains(d) ? d:nil
    }
}
struct ModelChoice: Equatable {
    let id:String
    let model:CLIModel?
    let preferred:String?
    let effort:String?
    var levels:[String]{model?.efforts ?? []}
    var parameters:Obj {
        var values=Obj()
        if !id.isEmpty{values["model"]=id}
        if let effort{values["effort"]=effort}
        return values
    }
}
struct ModelCatalog:Equatable {
    private(set) var models=[CLIModel]()
    private(set) var configured=""
    private(set) var configuredEffort=""
    private(set) var listedDefault=""
    init(model:String="",effort:String=""){
        configured=clean(model);configuredEffort=clean(effort)
    }
    mutating func append(_ rows:[Obj]){
        var known=Set(models.map(\.id))
        for row in rows{
            guard let model=CLIModel(row) else{continue}
            if row["isDefault"] as? Bool == true {listedDefault=model.id}
            if known.insert(model.id).inserted {models.append(model)}
        }
    }
    var defaultModel:String{configured.isEmpty ? listedDefault:configured}
    func choice(model:String,effort:String)->ModelChoice {
        let id=model.isEmpty ? defaultModel:model
        let meta=models.first{$0.id==id}
        let options=meta?.efforts ?? []
        let preferred=model.isEmpty && options.contains(configuredEffort) ? configuredEffort:meta?.defaultEffort
        return ModelChoice(id:id,model:meta,preferred:preferred,effort:options.contains(effort) ? effort:preferred)
    }
}
extension History {
    mutating func selectModel(_ id:String,in catalog:ModelCatalog) {
        guard id != model else{return}
        var memory=savedEfforts ?? [:]
        memory[model]=effort
        model=id
        effort=memory[id] ?? ""
        savedEfforts=memory
        validateEffort(in:catalog)
    }
    mutating func validateEffort(in catalog:ModelCatalog) {
        let choice=catalog.choice(model:model,effort:effort)
        if choice.model != nil && !choice.levels.contains(effort){effort=""}
    }
}

@MainActor extension Codex {
    /// A single request chain services all paper/compare tabs. A refresh atomically
    /// replaces the complete catalog; partial pages never replace the displayed list.
    func loadModels(refresh:Bool=false,done:@escaping(String?)->Void={_ in}){
        if !refresh && !loadingModels && running && !catalog.models.isEmpty {done(nil);return}
        catalogWaiters.append(done)
        guard !loadingModels else{return}
        loadingModels=true;modelIssue=nil
        let requestID=UUID()
        catalogRequest=requestID
        ensure{[weak self] error in
            guard let self,self.catalogRequest==requestID else{return}
            if let error{self.completeCatalog(nil,error);return}
            self.call("config/read",["includeLayers":false]){[weak self] result,issue in
                guard let self,self.catalogRequest==requestID else{return}
                if let issue{self.completeCatalog(nil,issue);return}
                let settings=result["config"] as? Obj ?? [:]
                let catalog=ModelCatalog(model:settings["model"] as? String ?? "",effort:settings["model_reasoning_effort"] as? String ?? "")
                self.nextModels(catalog,requestID:requestID,cursor:nil,seen:[])
            }
        }
    }
    private func nextModels(_ partial:ModelCatalog,requestID:UUID,cursor:String?,seen:Set<String>){
        var args:Obj=["limit":100,"includeHidden":false]
        if let cursor{args["cursor"]=cursor}
        call("model/list",args){[weak self] result,issue in
            guard let self,self.catalogRequest==requestID else{return}
            guard issue==nil,let rows=result["data"] as? [Obj] else{self.completeCatalog(nil,issue ?? "无法读取模型列表");return}
            var updated=partial
            updated.append(rows)
            if let next=result["nextCursor"] as? String,!next.isEmpty {
                guard !seen.contains(next) else{self.completeCatalog(nil,"模型列表返回重复分页，请刷新");return}
                self.nextModels(updated,requestID:requestID,cursor:next,seen:seen.union([next]))
            }else if updated.models.isEmpty{
                self.completeCatalog(nil,"CLI 没有返回可选模型")
            }else{
                self.completeCatalog(updated,nil)
            }
        }
    }
    func completeCatalog(_ result:ModelCatalog?,_ issue:String?){
        catalogRequest=nil
        if let result{catalog=result}
        modelIssue=issue
        loadingModels=false
        let saved=catalogWaiters;catalogWaiters=[]
        saved.forEach{$0(issue)}
    }
}
