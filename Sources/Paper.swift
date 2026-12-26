import SwiftUI
import PDFKit
import Vision
import CryptoKit
import Darwin

typealias Obj = [String:Any]
let fm = FileManager.default
func folder(_ url: URL) -> URL {
    try? fm.createDirectory(at: url, withIntermediateDirectories: true, attributes: [.posixPermissions:0o700])
    return url
}
func digest(_ s:String) -> String { SHA256.hash(data:Data(s.utf8)).prefix(12).map{String(format:"%02x",$0)}.joined() }
func read<T:Decodable>(_ type:T.Type,_ path:URL) -> T? {
    guard let data=try? Data(contentsOf:path) else {return nil}
    return try? JSONDecoder().decode(type,from:data)
}
func save<T:Encodable>(_ item:T,_ path:URL) {
    do { try JSONEncoder().encode(item).write(to:path,options:.atomic) }
    catch { NSLog("PaperDesk save failed: %@", error.localizedDescription) }
}
let support = folder((ProcessInfo.processInfo.environment["PAPERDESK_TEST_HOME"].map{URL(fileURLWithPath:$0)} ?? fm.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("PaperDesk")))
func clean(_ s:String) -> String { s.trimmingCharacters(in:.whitespacesAndNewlines) }
func short(_ s:String,_ n:Int=90)->String {s.count<=n ? s : String(s.prefix(n))+"…"}
func clipboard(_ text:String){NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text,forType:.string)}

struct Box:Codable { var page:Int; var rect:CGRect }
struct Mark: Codable,Identifiable {
    var id=UUID().uuidString
    var boxes:[Box]
    var text:String
    var note:String
    var color:Int
    var external:Bool=false
    var style:String?
    var number:Int { (boxes.first?.page ?? 0)+1 }
}
struct Passage: Identifiable {
    let id=UUID()
    var text:String
    var boxes:[Box]
    // PDFKit uses page space. The overlay uses the visible viewport's top-left origin.
    var visibleLines:[CGRect]=[]
    var page:Int {(boxes.first?.page ?? 0)+1}
}
struct Reading:Codable {
    var page=0, scale:CGFloat=1
    var marks=[Mark]()
    var title:String?
    var itemKey:String?
    var parentKey:String?
    var groupID:Int?
    var external=[Mark]()
}
struct Bridge: Codable {
    var path:String
    var title:String?
    var pageIndex:Int?
    var quote:String?
    var itemKey:String?
    var parentKey:String?
    var groupID:Int?
    var marks:[Mark]?
    static func receive(_ uri:URL) -> Bridge? {
        guard let ticket=UUID(uuidString:uri.lastPathComponent),
              uri.absoluteString.lowercased()=="paperdesk://open/"+ticket.uuidString.lowercased() else{return nil}
        let path=fm.temporaryDirectory.appendingPathComponent("paperdesk-"+ticket.uuidString.lowercased()+".json")
        let fd=Darwin.open(path.path,O_RDONLY|O_CLOEXEC|O_NOFOLLOW|O_NONBLOCK)
        guard fd>=0 else{return nil}
        let handle=FileHandle(fileDescriptor:fd,closeOnDealloc:true)
        defer{try? handle.close()}
        var st=stat()
        guard fstat(fd,&st)==0,st.st_uid==getuid(),st.st_mode & S_IFMT == S_IFREG,st.st_nlink==1 else{return nil}
        // Consume only the regular file opened above. Invalid tickets must not linger.
        defer{
            var current=stat()
            if lstat(path.path,&current)==0,current.st_dev==st.st_dev,current.st_ino==st.st_ino{
                _=unlink(path.path)
            }
        }
        let limit=15_000_000
        guard st.st_size>0,st.st_size<limit,
              abs(Date().timeIntervalSince1970-Double(st.st_mtimespec.tv_sec))<600,
              let data=try? handle.read(upToCount:limit),data.count==st.st_size,
              let b=try? JSONDecoder().decode(Bridge.self,from:data),b.path.hasPrefix("/"),
              !b.path.utf8.contains(0),(b.path as NSString).pathExtension.lowercased()=="pdf" else{return nil}
        return b
    }
}
struct IndexReport:Codable {
    var total:Int, empty:[Int], ocr:[Int], key:String
    var label:String {"已解析 \(total-empty.count)/\(total) 页"+(ocr.isEmpty ? "" : " · OCR \(ocr.count)")+(empty.isEmpty ? "" : " · 缺页")}
}
enum Extract {
    static func scan(_ page:PDFPage)->String {
        let bounds=page.bounds(for:.cropBox)
        guard bounds.width>1,bounds.height>1 else{return ""}
        let scale=min(3,2400/max(bounds.width,bounds.height))
        let image=page.thumbnail(of:NSSize(width:bounds.width*scale,height:bounds.height*scale),for:.cropBox)
        guard let cg=image.cgImage(forProposedRect:nil,context:nil,hints:nil) else{return ""}
        let request=VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages=["en-US","zh-Hans"]
        try? VNImageRequestHandler(cgImage:cg,options:[:]).perform([request])
        return (request.results ?? []).compactMap{$0.topCandidates(1).first?.string}.joined(separator:"\n")
    }
    static func build(_ url:URL,folder dir:URL,progress:(Int)->Void) throws ->IndexReport {
        let info=try url.resourceValues(forKeys:[.fileSizeKey,.contentModificationDateKey])
        let key="v1-\(info.fileSize ?? 0)-\(info.contentModificationDate?.timeIntervalSince1970 ?? 0)"
        let target=dir.appendingPathComponent("paper.txt"),meta=dir.appendingPathComponent("index.json")
        if let old=read(IndexReport.self,meta),old.key==key,fm.fileExists(atPath:target.path){return old}
        guard let pdf=PDFDocument(url:url),!pdf.isLocked else{throw CocoaError(.fileReadCorruptFile)}
        var r=IndexReport(total:pdf.pageCount,empty:[],ocr:[],key:key)
        var text=""
        for i in 0..<pdf.pageCount {
            try Task.checkCancellation()
            autoreleasepool {
                let page=pdf.page(at:i)
                var s=clean(page?.string ?? "")
                if s.count<15,let page {
                    let recognized=scan(page)
                    if recognized.count>s.count {s=recognized;r.ocr.append(i+1)}
                }
                if s.isEmpty {r.empty.append(i+1);s="[No readable text]"}
                text+="\n\n===== PDF PAGE \(i+1) =====\n"+s
            }
            if i%4==0{progress(i+1)}
        }
        try text.write(to:target,atomically:true,encoding:.utf8)
        try JSONEncoder().encode(r).write(to:meta,options:.atomic)
        return r
    }
}
let markColors:[NSColor]=[.systemYellow,.systemMint,.systemBlue,.systemPink]
@MainActor final class Paper: NSObject,ObservableObject,Identifiable {
    let id:String, url:URL, dir:URL, pdf:PDFDocument
    let viewer=PDFView()
    @Published var state:Reading
    @Published var selection:Passage?
    @Published var progress="准备全文"
    @Published var report:IndexReport?
    @Published var showMarks=false
    @Published var search=""
    @Published var hint=""
    @Published var editingID:String?
    private var added=[PDFAnnotation]()
    private var pending:DispatchWorkItem?,write:DispatchWorkItem?
    private var indexing:Task<Void,Never>?
    private var width:CGFloat=0
    private var suppress=false
    private weak var observedClip:NSClipView?
    private var refreshQueued=false
    var title:String { state.title ?? url.deletingPathExtension().lastPathComponent }
    var count:Int {pdf.pageCount}
    var allMarks:[Mark]{state.marks+state.external}
    var zoteroURL:URL? {
        guard let key=state.itemKey else{return nil}
        let lib=state.groupID.map{"groups/\($0)"} ?? "library"
        return URL(string:"zotero://open-pdf/\(lib)/items/\(key)?page=\(state.page+1)")
    }
    init?(url:URL,bridge:Bridge?=nil){
        guard url.isFileURL,url.pathExtension.lowercased()=="pdf",let pdf=PDFDocument(url:url),!pdf.isLocked,pdf.pageCount>0 else{return nil}
        self.url=url; self.pdf=pdf
        let hash=digest(url.standardizedFileURL.resolvingSymlinksInPath().path)
        id=hash;dir=folder(support.appendingPathComponent("Papers/"+hash))
        state=read(Reading.self,dir.appendingPathComponent("reading.json")) ?? Reading()
        super.init()
        state.page=max(0,min(state.page,count-1))
        if let bridge { accept(bridge) }
        viewer.displayMode = .singlePageContinuous
        viewer.displayDirection = .vertical
        viewer.backgroundColor = .windowBackgroundColor
        viewer.displaysPageBreaks=true
        viewer.autoScales=false
        viewer.minScaleFactor=0.1;viewer.maxScaleFactor=8
        viewer.document=pdf
        drawMarks()
        let nc=NotificationCenter.default
        nc.addObserver(self,selector:#selector(pageChanged),name:.PDFViewPageChanged,object:viewer)
        nc.addObserver(self,selector:#selector(selectionChanged),name:.PDFViewSelectionChanged,object:viewer)
        nc.addObserver(self,selector:#selector(viewportChanged),name:.PDFViewScaleChanged,object:viewer)
        nc.addObserver(self,selector:#selector(viewportChanged),name:.PDFViewVisiblePagesChanged,object:viewer)
        startIndex()
    }
    func accept(_ b:Bridge){
        if let t=b.title,!clean(t).isEmpty {state.title=t}
        state.itemKey=b.itemKey;state.parentKey=b.parentKey;state.groupID=b.groupID
        if let marks=b.marks { state.external=marks.map{m in var z=m;z.external=true;return z} }
        if let i=b.pageIndex {state.page=max(0,min(i,count-1))}
        if viewer.document != nil {drawMarks();jump(state.page)}
        flush()
    }
    func startIndex(){
        let u=url,d=dir
        indexing=Task.detached(priority:.utility){[weak self] in
            do{
                let report=try Extract.build(u,folder:d){[weak self] i in
                    Task { @MainActor [weak self] in
                        guard let self,self.report==nil else{return};self.progress="解析 \(i)/\(self.count) 页"
                    }
                }
                await self?.finish(report)
            }catch{await self?.failed()}
        }
    }
    func failed(){progress="解析失败"}
    func finish(_ r:IndexReport){report=r;progress=r.label}
    func dispose(){indexing?.cancel();pending?.cancel();write?.cancel();flush();NotificationCenter.default.removeObserver(self)}
    func flush(){ save(state,dir.appendingPathComponent("reading.json")) }
    func persist(){
        write?.cancel()
        let item=DispatchWorkItem{[weak self] in self?.flush()}
        write=item;DispatchQueue.main.asyncAfter(deadline:.now()+0.35,execute:item)
    }
    func layout(_ size:CGFloat,force:Bool=false){
        trackScrolling()
        viewportChanged()
        guard size>100, force || abs(width-size)>1,let page=pdf.page(at:state.page) else{return}
        let first=width==0,target=state.page
        width=size
        let b=page.bounds(for:.cropBox)
        let w=abs(page.rotation)%180==90 ? b.height:b.width
        viewer.scaleFactor=state.scale*(size-26)/max(1,w)
        if first {jump(target)}
    }
    func zoom(_ amount:CGFloat){
        state.scale=amount==0 ? 1 : min(3,max(0.45,state.scale+amount))
        layout(viewer.bounds.width,force:true);persist()
    }
    @objc func pageChanged(){
        guard width>0,let page=viewer.currentPage else{return}
        let i=pdf.index(for:page)
        if i<count && i != state.page {state.page=i;persist()}
    }
    func jump(_ idx:Int){
        guard let p=pdf.page(at:max(0,min(count-1,idx))) else{return}
        dismiss();viewer.go(to:p);state.page=pdf.index(for:p);persist()
    }
    func locate(_ number:Int,phrase:String?=nil){
        guard (1...count).contains(number),let page=pdf.page(at:number-1) else{return}
        jump(number-1)
        if let phrase,let txt=page.string {
            let r=(txt as NSString).range(of:phrase,options:[.caseInsensitive,.diacriticInsensitive])
            if r.location != NSNotFound,let sel=page.selection(for:r){flash(sel)}
        }
    }
    func flash(_ sel:PDFSelection){
        suppress=true;viewer.setCurrentSelection(sel,animate:true);viewer.go(to:sel);suppress=false
    }
    func find(_ backwards:Bool=false){
        guard !clean(search).isEmpty else{return}
        let opt:NSString.CompareOptions=backwards ? [.caseInsensitive,.backwards]:[.caseInsensitive]
        let sel=pdf.findString(search,fromSelection:viewer.currentSelection,withOptions:opt) ?? pdf.findString(search,fromSelection:nil,withOptions:opt)
        if let sel {selection=nil;flash(sel);hint=""}else{hint="未找到"}
    }
    @objc func selectionChanged(){
        pending?.cancel()
        guard !suppress else{return}
        let block=DispatchWorkItem{[weak self] in
            guard let self else{return}
            if NSEvent.pressedMouseButtons&1 != 0 {self.selectionChanged();return}
            self.editingID=nil
            self.present(self.viewer.currentSelection)
        }
        pending=block;DispatchQueue.main.asyncAfter(deadline:.now()+0.22,execute:block)
    }
    func dismiss(){pending?.cancel();selection=nil;editingID=nil}
    func present(_ s:PDFSelection?){
        guard let s,let raw=s.string,!clean(raw).isEmpty else{selection=nil;return}
        let text=clean(raw).replacingOccurrences(of:"\u{00ad}",with:"").replacingOccurrences(of:"(?<=[a-z])-\\s*\\n(?=[a-z])",with:"",options:.regularExpression).replacingOccurrences(of:"\\s+",with:" ",options:.regularExpression)
        var boxes=[Box]()
        for line in s.selectionsByLine() {
            for page in line.pages {
                let b=line.bounds(for:page)
                if !b.isEmpty && !b.isInfinite {boxes.append(Box(page:pdf.index(for:page),rect:b))}
            }
        }
        if boxes.isEmpty,let p=s.pages.first {boxes=[Box(page:pdf.index(for:p),rect:s.bounds(for:p))]}
        show(Passage(text:text,boxes:boxes))
    }
    func show(_ input:Passage){
        guard !input.boxes.isEmpty else{dismiss();return}
        trackScrolling()
        var item=input
        item.visibleLines=project(input.boxes)
        selection=item
    }
    private func trackScrolling(){
        guard let clip=viewer.documentView?.enclosingScrollView?.contentView,clip !== observedClip else{return}
        let nc=NotificationCenter.default
        if let old=observedClip {nc.removeObserver(self,name:NSView.boundsDidChangeNotification,object:old)}
        observedClip=clip
        clip.postsBoundsChangedNotifications=true
        nc.addObserver(self,selector:#selector(viewportChanged),name:NSView.boundsDidChangeNotification,object:clip)
    }
    @objc func viewportChanged(){
        guard selection != nil,!refreshQueued else{return}
        refreshQueued=true
        // Let PDFKit finish its scroll / zoom pass. Keep the passage ID and translation task intact.
        DispatchQueue.main.async { [weak self] in
            guard let self else{return}
            self.refreshQueued=false
            guard var item=self.selection else{return}
            self.trackScrolling()
            let lines=self.project(item.boxes)
            guard lines != item.visibleLines else{return}
            item.visibleLines=lines
            self.selection=item
        }
    }
    private func project(_ boxes:[Box])->[CGRect]{
        let bounds=viewer.bounds
        let pages=Set(viewer.visiblePages.map{pdf.index(for:$0)})
        return boxes.compactMap{box in
            guard pages.isEmpty || pages.contains(box.page),let page=pdf.page(at:box.page) else{return nil}
            let r=viewer.convert(box.rect,from:page).intersection(bounds)
            guard !r.isNull,!r.isEmpty else{return nil}
            let top=viewer.isFlipped ? r.minY-bounds.minY : bounds.maxY-r.maxY
            return CGRect(x:r.minX-bounds.minX,y:top,width:r.width,height:r.height)
        }
    }
    func paragraph(){
        guard let item=selection,let first=item.boxes.first,let p=pdf.page(at:first.page),let text=p.string else{return}
        let ns=text as NSString
        let pos=p.characterIndex(at:CGPoint(x:first.rect.midX,y:first.rect.midY))
        guard pos != NSNotFound,pos>=0,pos<ns.length else{return}
        var r=ns.paragraphRange(for:NSRange(location:pos,length:1))
        func adjacent(_ a:NSRange,_ b:NSRange)->Bool{
            let prev=clean(ns.substring(with:a)),next=clean(ns.substring(with:b))
            guard !prev.isEmpty,!next.isEmpty, let x=p.selection(for:a)?.bounds(for:p),let y=p.selection(for:b)?.bounds(for:p) else{return false}
            let h=max(x.height,y.height)
            return abs(x.minY-y.maxY)<h*0.8 && abs(x.minX-y.minX)<h*2 && !(prev.count<52 && !prev.hasSuffix(",") && !prev.hasSuffix("-")) && !(prev.hasSuffix(".") && x.width<y.width*0.85)
        }
        var lo=r,hi=r
        for _ in 0..<12 where lo.location>0 {
            let prev=ns.paragraphRange(for:NSRange(location:lo.location-1,length:1))
            guard adjacent(prev,lo) else{break};lo=prev;r=NSUnionRange(r,lo)
        }
        for _ in 0..<12 where NSMaxRange(hi)<ns.length {
            let next=ns.paragraphRange(for:NSRange(location:NSMaxRange(hi),length:1))
            guard adjacent(hi,next) else{break};hi=next;r=NSUnionRange(r,hi)
        }
        if let s=p.selection(for:r){suppress=true;viewer.setCurrentSelection(s,animate:false);suppress=false;present(s)}
    }
    func mark(_ note:String,color:Int){
        guard let sel=selection else{return}
        let m=Mark(id:editingID ?? UUID().uuidString,boxes:sel.boxes,text:sel.text,note:clean(note),color:color)
        if let i=state.marks.firstIndex(where:{$0.id==m.id}) {state.marks[i]=m}else{state.marks.append(m)}
        drawMarks();flush();dismiss();viewer.clearSelection()
    }
    func edit(_ m:Mark){
        jump(m.number-1)
        if let b=m.boxes.first,let p=pdf.page(at:b.page) {viewer.go(to:b.rect,on:p)}
        if !m.external {editingID=m.id;show(Passage(text:m.text,boxes:m.boxes));viewportChanged()}
    }
    func remove(_ m:Mark){state.marks.removeAll{$0.id==m.id};drawMarks();flush();dismiss()}
    func drawMarks(){
        for a in added {a.page?.removeAnnotation(a)};added=[]
        for m in allMarks {
            for b in m.boxes {
                guard (0..<count).contains(b.page),let page=pdf.page(at:b.page),!b.rect.isEmpty,!b.rect.isInfinite else{continue}
                let underline=m.style=="underline"
                let a=PDFAnnotation(bounds:b.rect,forType:underline ? .underline:.highlight,withProperties:nil)
                a.color=markColors.indices.contains(m.color) ? markColors[m.color].withAlphaComponent(underline ? 1:0.55):.yellow
                a.contents=m.note;a.shouldPrint=false;page.addAnnotation(a);added.append(a)
            }
        }
    }
}
