"""Launch a second, offline Zotero with disposable profile and data, never the main library."""
from pathlib import Path
import json, zipfile, tempfile, subprocess, time, sys
root=Path(__file__).resolve().parents[1]
test=Path(tempfile.mkdtemp(prefix="ZoteroCheck-",dir=root/"Build"))
profile=test/"profile"
data=test/"data"
ext=profile/"extensions"
ext.mkdir(parents=True)
data.mkdir()
fixture=root/"dist/PaperDesk.app/Contents/Resources/Samples/Speech Screening.pdf"
result=test/"result.json"
probe=r"""
async function pdTest(){
    let dataDir=DATA_PLACEHOLDER;
    let report={stage:"start"};
    const save=async()=>IOUtils.writeUTF8(REPORT_PLACEHOLDER,JSON.stringify(report));
    try{
        await Zotero.initializationPromise;
        if(Zotero.DataDirectory.dir!==dataDir) throw new Error("Test data path mismatch");
        report.stage="isolated";await save();
        await Zotero.uiReadyPromise;
        await Zotero.Promise.delay(900);
        let a=await Zotero.Attachments.linkFromFile({file:SAMPLE_PLACEHOLDER,title:"Speech Screening",contentType:"application/pdf"});
        report.stage="linked";await save();
        const r=await Zotero.Reader.open(a.id,{pageIndex:1});
        await r._initPromise;
        await Zotero.Promise.delay(2000);
        const doc=r._iframeWindow.document;
        const btn=doc.querySelector(".paperdesk-open");
        report.toolbar=btn?.textContent;
        report.current=locationOf(r,a,null);
        if(!btn)throw new Error("Missing toolbar");
        const delivered=[];
        await handoff(r,null);
        const select={text:"held-out site",position:{pageIndex:0}};
        let action=null;
        popup({doc,reader:r,params:{annotation:select},append:b=>action=b});
        report.popup=action?.textContent;
        await handoff(r,select);
        report.payloads=globalThis.testPayloads;
        report.stage="done";
    }catch(err){report.error=String(err)+" "+String(err.stack).slice(0,500);}
    await save();
    if(Zotero.DataDirectory.dir===dataDir)Services.startup.quit(Components.interfaces.nsIAppStartup.eAttemptQuit);
}
globalThis.testPayloads=[];
setTimeout(pdTest,350);
"""
probe=probe.replace("DATA_PLACEHOLDER",json.dumps(str(data))).replace("REPORT_PLACEHOLDER",json.dumps(str(result))).replace("SAMPLE_PLACEHOLDER",json.dumps(str(fixture)))
with zipfile.ZipFile(root/"dist/PaperDesk.xpi") as src,zipfile.ZipFile(ext/"reader@paperdesk.local.xpi","w") as dest:
    for f in src.namelist():
        content=src.read(f)
        if f=='bootstrap.js':
            hook='const obj=JSON.parse(await IOUtils.readUTF8(file.path)); if((file.permissions & 0o777)!==0o600)throw new Error("ticket permissions"); globalThis.testPayloads.push([obj.pageIndex,obj.quote,obj.path===SAMPLE]); file.remove(false);'.replace("SAMPLE",json.dumps(str(fixture)))
            assert 'Zotero.launchURL("paperdesk://open/"+token);' in content.decode()
            content=content.decode().replace('Zotero.launchURL("paperdesk://open/"+token);',hook)+probe
        dest.writestr(f,content)
(profile/"user.js").write_text('user_pref("extensions.zotero.firstRun",false);\nuser_pref("extensions.zotero.httpServer.enabled",false);\nuser_pref("extensions.zotero.sync.autoSync",false);\n')
with (profile/"user.js").open("a") as f:
    f.write('user_pref("extensions.startupScanScopes",1);\nuser_pref("extensions.autoDisableScopes",14);\n')
print(test,flush=True)
with (test/"console.log").open("w") as log:
    proc=subprocess.Popen(["/Applications/Zotero.app/Contents/MacOS/zotero","-no-remote","-profile",str(profile),"-datadir",str(data),"-offline","-debug-text"],cwd=str(test),stdout=log,stderr=log)
    try:
        proc.wait(timeout=38)
    except subprocess.TimeoutExpired:
        proc.terminate()
        proc.wait(timeout=10)
if result.exists():
    obj=json.loads(result.read_text())
    print(obj)
    sys.exit(0 if obj.get("stage")=="done" and obj.get("payloads")==[[1,"",True],[0,"held-out site",True]] and obj.get("popup")=="问 Codex" else 1)
print("No report from test profile")
sys.exit(1)
