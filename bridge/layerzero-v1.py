#!/usr/bin/env python3
"""Produce unsigned LayerZero V2 configuration transactions or verify effective configuration.
Usage: python3 bridge/layerzero-v1.py deployments.json plan|verify
The deployment file supplies base/arbitrum: owner, verifier, dvn, executor, confirmations,
maxMessageSize, messenger, tokenApp, rpc (only for verify).
Token roles: canonical adapter on one chain, zero-supply OFT on the other.
No private keys or transactions are submitted.
"""
import json
import pathlib
import re
import subprocess
import sys

CONFIG = json.loads(pathlib.Path(__file__).with_name("layerzero-config-v1.json").read_text())
deployment = json.loads(pathlib.Path(sys.argv[1]).read_text())
mode = sys.argv[2]
if mode not in ("plan", "verify"):
    raise ValueError("mode must be plan or verify")

def addr(x):
    if not isinstance(x, str) or not re.fullmatch(r"0x[0-9a-fA-F]{40}", x) or int(x, 16) == 0:
        raise ValueError("invalid nonzero address")
    return x.lower()

def number(x, limit):
    if type(x) is not int or not 0 < x < limit:
        raise ValueError("invalid explicit numeric setting")
    return x

def cast(*args):
    return subprocess.check_output(["cast", *map(str, args)], text=True).strip()

def abi(sig, *args):
    return cast("abi-encode", sig, *args)

def calldata(sig, *args):
    return cast("calldata", sig, *args)

def peer(a):
    return "0x" + addr(a)[2:].zfill(64)

def uln(count, dvns, optional):
    return f"({count},4,{optional},0,[{','.join(dvns)}],[])"

result = {}
for name, c in CONFIG["chains"].items():
    other = "arbitrum" if name == "base" else "base"
    d, remote = deployment[name], deployment[other]
    own, verifier, dvn, executor = map(addr, (d["owner"],d["verifier"],d["dvn"],d["executor"]))
    if dvn == executor:
        raise ValueError("DVN and executor must be distinct contracts")
    count = number(d["confirmations"], 2**64-1)
    incoming = number(remote["confirmations"], 2**64-1)
    size = number(d["maxMessageSize"], 2**32)
    dvns = sorted([dvn, *map(addr,c["externalDVNs"].values())])
    if len(set(dvns)) != 4:
        raise ValueError("exactly four distinct DVNs required")
    e = c["remoteEid"]
    ep, send, recv = map(addr,(c["endpoint"],c["sendLibrary"],c["receiveLibrary"]))
    ulntype = "(uint64,uint8,uint8,uint8,address[],address[])"
    outgoing = abi("f("+ulntype+")",uln(count,dvns,255))
    inbound = abi("f("+ulntype+")",uln(incoming,dvns,255))
    execdata = abi("f((uint32,address))",f"({size},{executor})")
    steps, activate, peer_states = [], [], {}
    if mode == "verify":
        rpc = d["rpc"]
        def read(to,sig,*args):
            return cast("call",to,sig,*args,"--rpc-url",rpc).lower()
        def raw(to,sig,*args):
            return read(to,sig,*args)
        def equal(actual, expected):
            if actual.lower() != expected.lower():
                raise RuntimeError(f"{name}: expected {expected}, got {actual}")
        equal(cast("chain-id","--rpc-url",rpc),str(c["chainId"]))
        equal(raw(ep,"eid()"),"0x"+hex(c["eid"])[2:].zfill(64))
        for to in [ep,send,recv,*dvns,executor,addr(d["messenger"]),addr(d["tokenApp"])]:
            if cast("code",to,"--rpc-url",rpc) == "0x":
                raise RuntimeError(f"{name}: no code at {to}")
        equal(raw(dvn,"owner()"),peer(own))
        equal(raw(dvn,"verifier()"),peer(verifier))
        equal(raw(dvn,"sendLibrary()"),peer(send))
        equal(raw(dvn,"receiveLibrary()"),peer(recv))
        equal(raw(executor,"owner()"),peer(own))
        equal(raw(executor,"sendLibrary()"),peer(send))
        for worker in (dvn,executor):
            equal(raw(worker,"remoteEid()"),"0x"+hex(e)[2:].zfill(64))
    for key in ("messenger","tokenApp"):
        app, counterpart = addr(d[key]),addr(remote[key])
        if app == addr(d["dvn"]) or app == executor:
            raise ValueError("invalid app")
        def tx(to,sig,*args):
            return {"chainId":c["chainId"],"from":own,"to":to,"value":"0","data":calldata(sig,*args)}
        steps += [
            tx(ep,"setSendLibrary(address,uint32,address)",app,e,send),
            tx(ep,"setReceiveLibrary(address,uint32,address,uint256)",app,e,recv,0),
            tx(ep,"setConfig(address,address,(uint32,uint32,bytes)[])",app,send,f"[({e},2,{outgoing}),({e},1,{execdata})]"),
            tx(ep,"setConfig(address,address,(uint32,uint32,bytes)[])",app,recv,f"[({e},2,{inbound})]"),
        ]
        activate.append(tx(app,"setPeer(uint32,bytes32)",e,peer(counterpart)))
        if mode == "verify":
            equal(raw(app,"endpoint()"),peer(ep))
            equal(raw(app,"owner()"),peer(own))
            equal(raw(ep,"delegates(address)",app),peer(own))
            equal(raw(ep,"getSendLibrary(address,uint32)",app,e),peer(send))
            equal(raw(ep,"isDefaultSendLibrary(address,uint32)",app,e),"0x"+"0"*64)
            equal(raw(ep,"getReceiveLibrary(address,uint32)",app,e),peer(recv)+"0"*64)
            equal(raw(ep,"receiveLibraryTimeout(address,uint32)",app,e),"0x"+"0"*128)
            for lib, conf in [(send,count),(recv,incoming)]:
                equal(raw(lib,"getUlnConfig(address,uint32)",app,e),abi("f("+ulntype+")",uln(conf,dvns,0)))
            equal(raw(send,"getExecutorConfig(address,uint32)",app,e),execdata)
            # Peer is either absent (safe staged configuration) or exactly the intended peer.
            p=raw(app,"peers(uint32)",e)
            if p not in ("0x"+"0"*64,peer(counterpart)):
                raise RuntimeError("unexpected peer")
            peer_states[key] = {"actual":p,"expected":peer(counterpart),"active":p==peer(counterpart)}
    if addr(d["messenger"]) == addr(d["tokenApp"]):
        raise ValueError("message and token applications must be separate")
    result[name]={"requiredDVNs":dvns,"sendConfirmations":count,"receiveConfirmations":incoming,"configuration":steps,"peerActivation":activate,"peerStates":peer_states}
    if mode == "verify":
        app = addr(d["tokenApp"])
        approval = raw(app,"approvalRequired()")
        if approval not in ("0x"+"0"*64,"0x"+"0"*63+"1"):
            raise RuntimeError("unexpected OFT approvalRequired ABI")
        asset = addr("0x"+raw(app,"token()")[-40:])
        adapter = int(approval,16)==1
        if adapter == (asset==app):
            raise RuntimeError("OFT/adapter token identity mismatch")
        result[name]["tokenRole"] = "canonical_adapter" if adapter else "remote_oft"
        result[name]["localToken"] = asset
if mode == "verify" and {v["tokenRole"] for v in result.values()} != {"canonical_adapter","remote_oft"}:
    raise RuntimeError("expected one canonical adapter and one remote OFT")
active = mode == "verify" and all(p["active"] for v in result.values() for p in v["peerStates"].values())
print(json.dumps({"mode":mode,"verifiedConfiguration":mode=="verify","verifiedReciprocalPeers":active,"chains":result},indent=2))
