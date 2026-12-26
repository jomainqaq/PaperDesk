const fs=require("node:fs"),vm=require("node:vm"),path=require("node:path"),os=require("node:os");
const assert=require("node:assert/strict");
const handoff=process.argv.includes("--handoff");
const sample=path.resolve("dist/PaperDesk.app/Contents/Resources/Samples/Speech Screening.pdf");
const buttons=[],events=new Map();
let url,sent;
const item={key:"TESTPDF1",parentItem:{key:"ARTICLE1",getField:()=>"Speech Screening · 试读"},libraryID:1,
    isPDFAttachment:()=>true,getFilePathAsync:async()=>sample,getAttachmentLastPageIndex:()=>0,
    getAnnotations:()=>[{key:"NOTE",annotationText:"Decision threshold",annotationComment:"test",annotationColor:"#ff6666",annotationType:"highlight",annotationPosition:'{"pageIndex":1,"rects":[[48,240,92,251]]}'}]};
const created=new Map(),timers=new Set();
function file(){
    return {
        append(s){this.path=path.join(os.tmpdir(),s)},
        create(_,permissions){
            assert.equal(permissions,0o600);
            this.permissions=permissions;created.set(this.path,this);
            if(handoff)fs.closeSync(fs.openSync(this.path,'wx',permissions));
        },
        isSymlink(){return false},isFile(){return true},
        exists(){return created.has(this.path)},remove(){created.delete(this.path)}
    }
}
const env={
    Zotero:{initializationPromise:Promise.resolve(),Reader:{registerEventListener:(k,v)=>events.set(k,v),unregisterEventListener:k=>events.delete(k)},
        Items:{get:()=>item},Libraries:{get:()=>({libraryType:"user"})},
        launchURL:u=>{url=u},logError:e=>{throw e}},
    IOUtils:{async writeUTF8(p,s){assert.equal(created.get(p).permissions,0o600);sent=JSON.parse(s);if(handoff)fs.writeFileSync(p,s)}},
    Components:{interfaces:{nsIFile:{NORMAL_FILE_TYPE:0}}},Services:{dirsvc:{get:file}},crypto:require("node:crypto").webcrypto,
    setTimeout(fn){timers.add(fn);return fn},clearTimeout(fn){timers.delete(fn)}
};
vm.createContext(env);
vm.runInContext(fs.readFileSync("Zotero/bootstrap.js","utf8"),env);
(async()=>{
    let go
    env.Zotero.initializationPromise=new Promise(r=>{go=r})
    const waiting=env.startup({id:"reader@paperdesk.local"})
    env.shutdown();go();await waiting;assert.equal(events.size,0)
    await env.startup({id:"reader@paperdesk.local"});
    const doc={createElement(){return {style:{},addEventListener(k,v){this[k]=v}}}};
    const reader={itemID:10,_internalReader:{_state:{primary:true,primaryViewStats:{pageIndex:1}}}};
    for(const [key,fn] of events)fn({reader,doc,params:{annotation:{position:{pageIndex:0},text:"held-out site"}},append:b=>buttons.push(b)});
    const e={stopPropagation(){}};
    assert.equal(buttons.length,2);
    if(!handoff){
        await buttons[0].click(e);
        assert.equal(sent.pageIndex,1);assert.equal(sent.quote,"");assert.equal(sent.marks.length,1);
        assert.deepEqual(sent.marks[0].boxes[0].rect,[[48,240],[44,11]]);
        assert.equal(sent.marks[0].style,"highlight")
        const a=item.getAnnotations()[0]
        item.getAnnotations=()=>[{...a,annotationColor:"#2EA8E5",annotationType:"underline"}]
    }else{
        item.getAnnotations=()=>[];
        delete item.key;
        delete item.parentItem;
        item.getField=()=>"Speech Screening";
    }
    await buttons[1].click(e);
    assert.equal(sent.quote,"held-out site");assert.equal(sent.pageIndex,0);
    assert.match(url,/^paperdesk:\/\/open\/[a-f0-9-]{36}$/);
    if(!handoff){
        assert.equal(sent.marks[0].style,"underline");assert.equal(sent.marks[0].color,2);
        assert.equal(timers.size,2)
        const pending=env.handoff(reader,null)
        env.shutdown();await pending
        assert.equal(events.size,0);assert.equal(timers.size,0);assert.equal(created.size,0)
    }
    console.log(handoff?url:"PASS · toolbar, selection, annotation conversion, ticket, shutdown");
})().catch(err=>{console.error(err);process.exitCode=1})
