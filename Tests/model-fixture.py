#!/usr/bin/env python3
"""Local CLI protocol fixture. No external services, no user settings."""
import sys,json,os
import time
if not os.environ.get("PAPERDESK_TEST_HOME"):sys.exit(3)
def emit(o):print(json.dumps(o),flush=True)
def model(key,levels,default,**extra):
    return dict(model=key,displayName=key,id=key,defaultReasoningEffort=default,
                supportedReasoningEfforts=[{"reasoningEffort":x} for x in levels],**extra)
held={}
interrupts={}
def event(method,tid,**payload):
    emit({"method":method,"params":{"threadId":tid,**payload}})

def ordering_probe(tid,method,request_id,args):
    """Drive out-of-order events under test control, without relying on sleeps."""
    turn="turn-"+tid
    def result(value):
        emit({"id":request_id,"result":value})
    if method=="thread/resume":
        result({"thread":{"id":tid}})
    elif method=="turn/start":
        if tid=="order-stop-empty":
            result({"turn":{}})
            return
        if tid=="order-stop-held":
            held[tid]=request_id
            return
        if tid=="order-diff":
            event("turn/diff/updated",tid,turnId=turn,diff="+ fixture")
        elif tid=="order-command":
            event("item/started",tid,turnId=turn,item={"type":"commandExecution","id":"cmd","command":"fixture"})
        else:
            event("item/agentMessage/delta",tid,turnId=turn,itemId="msg",delta="EARLY_ANSWER")
        if tid=="order-error":
            event("turn/completed",tid,turn={"id":turn,"status":"failed","error":{"message":"fixture failure"}})
            result({"turn":{"id":turn}})
            return
        event("turn/started",tid,turn={"id":turn})
        result({"turn":{"id":turn}})
        event("turn/completed",tid,turn={"id":turn,"status":"completed"})
    elif method=="fixture/reveal":
        event("turn/started",tid,turn={"id":turn})
        event("turn/started",tid,turn={"id":turn})
        if tid in held:
            emit({"id":held.pop(tid),"result":{"turn":{"id":turn}}})
        result({})
    elif method=="turn/interrupt":
        assert args["turnId"]==turn
        interrupts[tid]=interrupts.get(tid,0)+1
        result({})
    elif method=="fixture/finish":
        result({"count":interrupts.get(tid,0)})
        event("turn/completed",tid,turn={"id":turn,"status":"interrupted"})
    else:
        raise AssertionError(method)

for line in sys.stdin:
    request=json.loads(line)
    if "id" not in request or "method" not in request:continue
    method=request["method"]
    args=request["params"]
    if args.get("threadId","").startswith("order-"):
        ordering_probe(args["threadId"],method,request["id"],args)
        continue
    response={}
    if method=="config/read":
        response={"config":{"model":"local/alpha","model_reasoning_effort":"xhigh"}}
    if method=="model/list":
        if not args.get("cursor"):
            response={"data":[model("first",["medium"],"medium",isDefault=True),
                              model("hidden",["low"],"low",hidden=True),
                              model("local/alpha",["low","medium","high","xhigh","max","ultra","persistent"],"medium")],"nextCursor":"second"}
        else:
            assert args["cursor"]=="second"
            response={"data":[model("local/alpha",["low"],"low"),
                              model("custom/beta",["none","low","high","max","ultra","persistent"],"max"),
                              model("custom/gamma",["minimal","future-level"],"minimal"),
                              model("simple",[],"high")]}
    if method in ["thread/start","thread/resume","turn/start"]:
        with open(os.path.join(os.environ["PAPERDESK_TEST_HOME"],"config.jsonl"),"a") as f:
            f.write(json.dumps(args.get("config",{}))+"\n")
        if method=="thread/resume" and args.get("threadId") in ("missing","transient"):
            reason="thread not found" if args['threadId']=="missing" else "network offline"
            emit({"id":request["id"],"error":{"code":-1,"message":reason}})
            continue
        if method=="thread/start" and os.path.basename(os.path.dirname(args["cwd"]))=="slow":
            time.sleep(0.25)
        with open(os.path.join(os.environ["PAPERDESK_TEST_HOME"],"rpc.jsonl"),"a") as f:
            f.write(json.dumps([method,args.get("model"),args.get("effort",args.get("config",{}).get("model_reasoning_effort"))])+"\n")
        response={"turn":{"id":"fixture-turn"}} if method=="turn/start" else {"thread":{"id":"fixture-thread"}}
    emit({"id":request["id"],"result":response})
    if method=="turn/start":emit({"method":"turn/completed","params":{"threadId":"fixture-thread","turn":{"id":"fixture-turn","status":"completed"}}})
