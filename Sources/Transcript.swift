import SwiftUI
import WebKit

/// A single scrolling document for the active conversation. Neither the PDF nor the
/// chat directory is in WebKit's read-access scope. Messages are always data.
struct RenderedTranscript:NSViewRepresentable{
    @ObservedObject var chat:Conversation
    @ObservedObject var lib:Library
    @Binding var failed:Bool

    func makeCoordinator()->TranscriptBridge{
        TranscriptBridge(chat:chat,library:lib){failed=true}
    }
    func makeNSView(context:Context)->WKWebView{
        let bridge=context.coordinator
        guard let assets=Bundle.main.resourceURL?.appendingPathComponent("Renderer") else{
            DispatchQueue.main.async{bridge.fail()}
            return WKWebView()
        }
        return bridge.makeWebView(assets:assets)
    }
    func updateNSView(_ view:WKWebView,context:Context){
        context.coordinator.update(chat.history.messages,revision:chat.revision)
    }
    static func dismantleNSView(_ nsView:WKWebView,coordinator:TranscriptBridge){coordinator.detach()}
}

@MainActor final class TranscriptBridge:NSObject,WKScriptMessageHandler,WKNavigationDelegate {
    private weak var chat:Conversation?
    private weak var library:Library?
    private let fallback:()->Void
    private weak var web:WKWebView?
    private var document:URL?
    private var latest=[ChatEntry](),sent=[ChatEntry]()
    private var running=false,queued=false,ready=false,disposed=false
    private var version:Int?
    private var retries=0
    private var timer:DispatchWorkItem?
    init(chat:Conversation,library:Library,fallback:@escaping()->Void){
        self.chat=chat;self.library=library;self.fallback=fallback
    }
    func makeWebView(assets:URL)->WKWebView{
        let config=WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.userContentController.add(self,name:"paper")
        config.preferences.javaScriptCanOpenWindowsAutomatically=false
        let view=WKWebView(frame:.zero,configuration:config)
        view.navigationDelegate=self
        view.allowsBackForwardNavigationGestures=false
        view.underPageBackgroundColor = .textBackgroundColor
        web=view
        let index=assets.appendingPathComponent("index.html")
        document=index
        view.loadFileURL(index,allowingReadAccessTo:assets)
        watchStartup()
        return view
    }
    private func watchStartup(){
        timer?.cancel()
        let t=DispatchWorkItem{[weak self] in
            guard let self,!self.ready else{return}
            self.fail()
        }
        timer=t;DispatchQueue.main.asyncAfter(deadline:.now()+12,execute:t)
    }
    func detach(){
        disposed=true;timer?.cancel()
        web?.configuration.userContentController.removeScriptMessageHandler(forName:"paper")
        web?.navigationDelegate=nil
        web?.stopLoading()
    }
    func fail(){
        guard !disposed else{return}
        detach();fallback()
    }
    func webView(_ webView:WKWebView,decidePolicyFor action:WKNavigationAction,decisionHandler:@escaping(WKNavigationActionPolicy)->Void){
        let url=action.request.url
        let local=action.targetFrame?.isMainFrame==true && url?.isFileURL==true && url?.standardizedFileURL==document?.standardizedFileURL
        decisionHandler(local ? .allow:.cancel)
    }
    func webView(_ webView:WKWebView,didFailProvisionalNavigation navigation:WKNavigation!,withError error:Error){fail()}
    func webView(_ webView:WKWebView,didFail navigation:WKNavigation!,withError error:Error){fail()}
    func webViewWebContentProcessDidTerminate(_ webView:WKWebView){
        guard retries<1,let document else{fail();return}
        retries+=1;ready=false;running=false;queued=false;sent=[]
        webView.loadFileURL(document,allowingReadAccessTo:document.deletingLastPathComponent())
        watchStartup()
    }
    func update(_ messages:[ChatEntry],revision:Int){
        guard !disposed,version != revision || messages.count != latest.count else{return}
        version=revision;latest=messages;schedule()
    }
    private func schedule(){
        guard ready,!queued,!running,!disposed else{return}
        queued=true
        let delay=sent.isEmpty ? 0.0:0.065
        DispatchQueue.main.asyncAfter(deadline:.now()+delay){[weak self] in
            self?.queued=false;self?.draw()
        }
    }
    private func draw(){
        guard let web,ready,!running,!disposed else{return}
        let batch=latest
        var start=0
        while start<min(sent.count,batch.count) {
            let a=sent[start],b=batch[start]
            if a.id != b.id || a.phase != b.phase || a.kind != b.kind || a.title != b.title || a.text != b.text {break}
            start+=1
        }
        guard start != batch.count || sent.count != batch.count else{return}
        let items=batch.dropFirst(start).map{["id":$0.id,"kind":$0.kind,"title":$0.title,"text":$0.text,"phase":$0.phase]}
        let params:Obj=["start":start,"items":items,"total":batch.count,"initial":sent.isEmpty]
        running=true
        web.callAsyncJavaScript("return window.paperDesk.apply(start,items,total,initial)",arguments:params,in:nil,in:.page){[weak self] result in
            guard let self,!self.disposed else{return}
            self.running=false
            if case .failure = result {self.fail();return}
            self.sent=batch
            self.schedule()
        }
    }
    func userContentController(_ userContentController:WKUserContentController,didReceive message:WKScriptMessage){
        guard !disposed,message.frameInfo.isMainFrame,message.webView===web,
              let info=message.body as? Obj,let action=info["action"] as? String else{return}
        if action=="ready"{timer?.cancel();ready=true;schedule();return}
        guard let chat,let library,chat===library.session else{return}
        switch action {
        case "page":
            if let letter=info["letter"] as? String,letter.utf8.count==1,let page=info["page"] as? Int{
                library.selectCitation(letter,number:page)
            }
        case "copyText":
            if let value=info["text"] as? String {clipboard(value)}
        case "copy","save":
            guard let id=info["id"] as? String,let entry=chat.history.messages.first(where:{$0.id==id && $0.kind=="answer"}) else{return}
            if action=="copy"{clipboard(entry.text);return}
            let target=chat.workspace.appendingPathComponent("笔记-"+String(UUID().uuidString.prefix(8))+".md")
            do{try entry.text.write(to:target,atomically:true,encoding:.utf8);NSWorkspace.shared.activateFileViewerSelecting([target])}
            catch{library.issue=error.localizedDescription}
        case "url":
            guard let raw=info["url"] as? String,let url=URL(string:raw),
                  let scheme=url.scheme?.lowercased(),["https","http"].contains(scheme),url.host != nil,url.user==nil else{return}
            NSWorkspace.shared.open(url)
        default:break
        }
    }
}
