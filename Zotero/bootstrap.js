/* PaperDesk connects the Zotero reader to the Mac app. No library writes. */
var PLUGIN_ID = "reader@paperdesk.local";
var installed = false;
var generation = 0;
var pendingTickets = new Map();
function discard(file) {
    try {if(file.exists() && !file.isSymlink() && file.isFile())file.remove(false);}
    catch(err){Zotero.logError(err);}
}
function install() {}
function uninstall() {}
function annotations(item) {
    const list = [];
    for (const a of item.getAnnotations?.() || []) {
        try {
            if (!["highlight", "underline"].includes(a.annotationType)) continue;
            const pos = JSON.parse(a.annotationPosition);
            if (!Number.isInteger(pos?.pageIndex)) continue;
            const boxes = [];
            function add(rects, page) {
                for (const r of rects || []) {
                    if (r.length !== 4 || !r.every(Number.isFinite)) continue;
                    const [x, y, X, Y] = r;
                    if (X > x && Y > y) boxes.push({page, rect: [[x,y],[X-x,Y-y]]});
                }
            }
            add(pos.rects,pos.pageIndex);
            add(pos.nextPageRects,pos.pageIndex+1);
            if (!boxes.length) continue;
            const colors = {"#5fb236":1,"#2ea8e5":2,"#a28ae5":2,"#ff8c19":0,"#ff6666":3,"#e56eee":3};
            const color=colors[(a.annotationColor || "").toLowerCase()] || 0;
            list.push({id:"zotero-"+a.key,boxes,text:a.annotationText || "",note:a.annotationComment || "",color,style:a.annotationType,external:true});
        } catch (err) { Zotero.logError(err); }
    }
    return list;
}
function locationOf(reader,item,selection) {
    if (Number.isInteger(selection?.position?.pageIndex)) return selection.position.pageIndex;
    try {
        const state = reader._internalReader?._state;
        const view = state?.primary === false ? state.secondaryViewStats : state?.primaryViewStats;
        if (Number.isInteger(view?.pageIndex)) return view.pageIndex;
    } catch (_) {}
    const saved=item.getAttachmentLastPageIndex?.();
    return Number.isInteger(saved) ? saved : 0;
}
async function handoff(reader, selection) {
    if(!installed)return;
    const epoch=generation;
    const item=Zotero.Items.get(reader.itemID);
    if (!item?.isPDFAttachment?.()) throw new Error("请在 PDF 阅读器中打开论文。");
    const path=await item.getFilePathAsync();
    if (!path) throw new Error("找不到本机附件。请先在 Zotero 下载 PDF。");
    const parent=item.parentItem;
    const group=Zotero.Libraries.get(item.libraryID);
    const data={path,title:parent?.getField("title") || item.getField("title") || "",
        pageIndex:locationOf(reader,item,selection),quote:(selection?.text || "").slice(0,12000),
        itemKey:item.key,parentKey:parent?.key || null,groupID:group?.libraryType==="group"?group.groupID:null,
        marks:annotations(item)};
    const token=crypto.randomUUID().toLowerCase();
    const file=Services.dirsvc.get("TmpD",Components.interfaces.nsIFile);
    file.append("paperdesk-"+token+".json");
    if(!installed || epoch!==generation)return;
    file.create(Components.interfaces.nsIFile.NORMAL_FILE_TYPE,0o600);
    try {
        // Create the file privately before writing any selected text.
        await IOUtils.writeUTF8(file.path,JSON.stringify(data));
        file.permissions=0o600;
        if ((file.permissions & 0o777)!==0o600)throw new Error("无法限制交接文件权限。");
        if(!installed || epoch!==generation){discard(file);return;}
        Zotero.launchURL("paperdesk://open/"+token);
        const timer=setTimeout(()=>{pendingTickets.delete(token);discard(file);},300000);
        pendingTickets.set(token,{file,timer});
    } catch (e) {
        discard(file);
        throw new Error("交接失败，请检查临时目录权限并先打开一次 PaperDesk.app。");
    }
}
function render(event,withSelection) {
    const {reader,doc,params,append}=event;
    const item=Zotero.Items.get(reader.itemID);
    if (!item?.isPDFAttachment?.()) return;
    const selection=withSelection ? params?.annotation : null;
    if (withSelection && !selection?.text) return;
    const btn=doc.createElement("button");
    btn.type="button";
    btn.className="paperdesk-open";
    btn.textContent=withSelection?"问 Codex":"打开精读";
    btn.title=withSelection?"带选段跳转到 PaperDesk，不会自动发送":"在 PaperDesk 打开此页";
    btn.style.cssText="width:auto;min-width:max-content;height:25px;margin:0 3px;padding:0 9px;border:0;border-radius:6px;color:white;background:#126b62;cursor:pointer;font-size:12px;font-weight:500;white-space:nowrap;";
    btn.addEventListener("mousedown",e=>e.preventDefault());
    btn.addEventListener("click",async e=>{
        e.stopPropagation();btn.disabled=true;
        try{await handoff(reader,selection);}
        catch(err){Zotero.logError(err);Zotero.alert(Zotero.getMainWindow(),"PaperDesk",String(err.message || err));}
        finally{btn.disabled=false;}
    });
    append(btn);
}
function toolbar(ev){render(ev,false);}
function popup(ev){render(ev,true);}
async function startup({id}) {
    const epoch=++generation;
    await Zotero.initializationPromise;
    if(installed || generation!==epoch)return;
    Zotero.Reader.registerEventListener("renderToolbar",toolbar,id || PLUGIN_ID);
    Zotero.Reader.registerEventListener("renderTextSelectionPopup",popup,id || PLUGIN_ID);
    installed=true;
}
function shutdown(){
    generation++;
    for(const {file,timer} of pendingTickets.values()){clearTimeout(timer);discard(file);}
    pendingTickets.clear();
    if(!installed)return;
    Zotero.Reader.unregisterEventListener("renderToolbar",toolbar);
    Zotero.Reader.unregisterEventListener("renderTextSelectionPopup",popup);
    installed=false;
}
