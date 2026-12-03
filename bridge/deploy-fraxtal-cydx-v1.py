#!/usr/bin/env python3
"""Fraxtal CYD/CYDx expansion. Generates exact UNSIGNED creation/configuration calls.
Run from a checkout containing GitHub-built contracts/out-modern artifacts.
Usage: python3 bridge/deploy-fraxtal-cydx-v1.py INPUT.json deploy|configure|activate|verify|report
INPUT: arb/fraxtal deployer, verifier, confirmations, dvnFeeWei, executorFeeWei, maxMessageSize;
       fraxtal owner, requestFeeWei, optional requestDelay/requestDuration;
       receipts {deployment step ID: confirmed tx hash}; optional report options and payer.
RPC URLs are supplied by LZ_ARB_RPC and LZ_FRAX_RPC (not persisted in output).
No secret keys, signing, broadcasting, or existing contract redeployment.
"""
import base64, gzip, hashlib, json, os, pathlib, re, subprocess, sys

ROOT=pathlib.Path(__file__).resolve().parent.parent
M=json.loads((ROOT/"bridge/fraxtal-cydx-config-v1.json").read_text())
D=json.loads(pathlib.Path(sys.argv[1]).read_text())
mode=sys.argv[2]
if mode not in ("deploy","configure","activate","verify","report"):
    raise ValueError("invalid mode")
C=M["chains"]; E=M["existing"]
RPC={"arbitrum":os.environ.get("LZ_ARB_RPC","https://arb1.arbitrum.io/rpc"),
     "fraxtal":os.environ.get("LZ_FRAX_RPC","https://rpc.frax.com")}
S=D["chains"]
S["arbitrum"]["owner"]=E["arbitrumOwner"]
delay=D.get("requestDelay",M["requestDelay"])
duration=D.get("requestDuration",M["requestDuration"])
# Owner-configurable initial settings. CYDx flat amount is in canonical share units.
F=dict(M["bridgeFees"]); F.update(D.get("bridgeFees",{}))
for k in ("ethWei","fraxWei","cydWei","cydxShares","bps"): F[k]=int(F[k])
if not 0<=F["bps"]<=10000 or any(not 0<=F[k]<2**256 for k in ("ethWei","fraxWei","cydWei","cydxShares")): raise ValueError("invalid bridge fees")
F["safe"]=M["bridgeFees"]["safe"]

def cast(*a):
    return subprocess.check_output(["cast",*map(str,a)],text=True).strip().lower()
def addr(a):
    if not isinstance(a,str) or not re.fullmatch("0x[0-9a-fA-F]{40}",a) or int(a,16)==0:
        raise ValueError("expected nonzero EVM address")
    return a.lower()
def num(v,bits,positive=False):
    if type(v)!=int or not (int(positive)<=v<2**bits): raise ValueError("invalid numeric input")
    return v
def word(x): return "0x"+format(x,"064x")
def peer(a): return "0x"+addr(a)[2:].zfill(64)
def enc(sig,*args): return cast("abi-encode",sig,*args)
def data(sig,*args): return cast("calldata",sig,*args)
def read(n,to,sig,*args): return cast("call",to,sig,*args,"--rpc-url",RPC[n])
def equal(got,want,label):
    if got.lower()!=want.lower(): raise RuntimeError(f"{label}: {got} != {want}")
def emit(x): print(json.dumps(x,indent=2))
def code(n,a):
    v=cast("code",a,"--rpc-url",RPC[n])
    if v=="0x": raise RuntimeError(f"no code on {n}: {a}")
    return v
def tx(n,actor,to,calldata,value=0):
    return {"chain":n,"chainId":C[n]["chainId"],"from":addr(actor),"to":to,"data":calldata,"valueWei":str(value)}
def readaddr(n,to,sig,*args): return addr("0x"+read(n,to,sig,*args)[-40:])
def rpc(n,method,*params):
    return json.loads(subprocess.check_output(["cast","rpc",method,*[json.dumps(x) if not isinstance(x,str) else x for x in params],"--rpc-url",RPC[n]],text=True))
def artifact(file,contract):
    a=json.loads((ROOT/"contracts/out-modern"/file/(contract+".json")).read_text())
    return a["bytecode"]["object"]
def init(file,contract,sig,*args):
    return artifact(file,contract)+enc(sig,*args)[2:]
def check_receipt(n,h,expected):
    if not re.fullmatch("0x[0-9a-fA-F]{64}",h): raise ValueError("invalid receipt hash")
    r=rpc(n,"eth_getTransactionReceipt",h)
    t=rpc(n,"eth_getTransactionByHash",h)
    if not r or not t or int(r["status"],16)!=1 or not r.get("contractAddress"):
        raise RuntimeError("deployment receipt not successful: "+h)
    equal(t["from"],expected["from"],"deployer")
    if t.get("to") is not None or int(t["value"],16)!=0: raise RuntimeError("not expected creation")
    equal(t["input"],expected["data"],"creation data")
    a=addr(r["contractAddress"]);code(n,a)
    return a

for n,c in C.items():
    s=S[n]
    for k in ("owner","deployer","verifier"): s[k]=addr(s[k])
    for k,bits,positive in (("confirmations",64,True),("dvnFeeWei",256,False),("executorFeeWei",256,False),("maxMessageSize",32,True)):
        num(s[k],bits,positive)
    if s["confirmations"]==2**64-1: raise ValueError("invalid nil confirmations")
    equal(cast("chain-id","--rpc-url",RPC[n]),str(c["chainId"]),n)
    equal(read(n,c["endpoint"],"eid()"),word(c["eid"]),n+" EID")
    for a in [c["send"],c["receive"],*c["externalDVNs"]]: code(n,a)
num(delay,64);num(duration,64,True);num(D["requestFeeWei"],256)
a=E["arbitrumCYDx"]; n="arbitrum"
equal(read(n,a,"owner()"),peer(E["arbitrumOwner"]),"existing CYDx owner")
equal(read(n,E["arbitrumBurner"],"cydx()"),peer(a),"existing Burner asset")
# The designated Safe already receives Arbitrum public exemption fees; verify it remains so.
for chain in C:
    code(chain,F["safe"])
equal(read(n,C[n]["endpoint"],"delegates(address)",E["arbitrumReporter"]),peer(E["reporterAdmin"]),"existing reporter delegate")
bundle=gzip.decompress(base64.b64decode((ROOT/"contracts/deployment/freezer-artifacts-v7.b64").read_text()))
equal(hashlib.sha256(bundle).hexdigest(),M["freezerBundleSha256"],"accepted freezer bundle")
FREEZER=json.loads(bundle)["SidechainFreezerV4"]["creation"]
A={}
def deploy(n,id,creation):
    request=tx(n,S[n]["deployer"],None,creation)
    h=D.get("receipts",{}).get(id)
    if not h:
        if mode!="deploy": raise RuntimeError("missing deployment receipt: "+id)
        emit({"phase":"deploy","step":id,"transaction":request,"confirmedAddresses":A})
        sys.exit(0)
    A[id]=check_receipt(n,h,request)
    return A[id]
for n,c in C.items():
    s=S[n]; e=c["remoteEid"]; p=n+"_"
    deploy(n,p+"dvn",init("CurveYieldLayerZeroWorkersV1.sol","CurveYieldDVNV1","f(address,address,address,uint32,address,uint256)",s["owner"],c["send"],c["receive"],e,s["verifier"],s["dvnFeeWei"]))
    deploy(n,p+"executor",init("CurveYieldLayerZeroWorkersV1.sol","CurveYieldExecutorV1","f(address,address,uint32,uint256)",s["owner"],c["send"],e,s["executorFeeWei"]))
    if n=="arbitrum":
        deploy(n,p+"cydApp",init("FraxtalBridgeFeesV1.sol","FraxtalCYDAdapterV1","f(address,address,address)",E["arbitrumCYD"],c["endpoint"],s["owner"]))
    else:
        deploy(n,p+"cydApp",init("FraxtalBridgeFeesV1.sol","FraxtalCYDOFTV1","f(string,string,address,address)","CurveYield","CYD",c["endpoint"],s["owner"]))
    deploy(n,p+"cydxApp",init("CurveYieldCYDxFraxtalV1.sol","CurveYieldCYDxFraxtalGatewayV1","f(address,address,address,address,uint64,uint64)",c["endpoint"],s["owner"],E["arbitrumCYDx"],E["arbitrumBurner"],delay,duration))
n="fraxtal"; c=C[n]; s=S[n]
A["fraxtal_cydx"]=readaddr(n,A["fraxtal_cydxApp"],"token()")
code(n,A["fraxtal_cydx"])
equal(read(n,A["fraxtal_cydx"],"gateway()"),peer(A["fraxtal_cydxApp"]),"CYDx mint authority")
equal(read(n,A["fraxtal_cydx"],"l1Address()"),peer(E["arbitrumCYDx"]),"CYDx parent")
deploy(n,"fraxtal_freezer",FREEZER+enc("f(address,address)",A["fraxtal_cydApp"],A["fraxtal_cydx"])[2:])
deploy(n,"fraxtal_burner",init("CurveYieldCYDxFraxtalV1.sol","FraxtalBurnerV1","f(address)",A["fraxtal_cydxApp"]))
deploy(n,"fraxtal_reporter",init("CurveYieldCYDxFraxtalV1.sol","FraxtalFreezerReportSenderV1","f(address,address,address,address)",c["endpoint"],s["owner"],A["fraxtal_freezer"],E["arbitrumReporter"]))
if mode=="deploy":
    emit({"phase":"deploy","complete":True,"addresses":A});sys.exit(0)

# Configure only the fresh CYD/CYDx apps and new EID on the existing reporter.
# Native ULN NIL optional count=255 prevents default optional-DVN inheritance.
configs=[];activations=[];state={}
T="(uint64,uint8,uint8,uint8,address[],address[])"
def uln(conf,dvns,opt):
    return enc("f("+T+")",f"({conf},{len(dvns)},{opt},0,[{','.join(dvns)}],[])")
def route(n,app,actor,otherapp,send,receive,peerSetter,reportOnly=False):
    c=C[n]; s=S[n]; e=c["remoteEid"]; ep=c["endpoint"]
    other="fraxtal" if n=="arbitrum" else "arbitrum"
    dvns=sorted([A[n+"_dvn"]] if reportOnly else [A[n+"_dvn"],*c["externalDVNs"]])
    expected=M["reportRequiredDVNs"] if reportOnly else M["requiredDVNs"]
    if len(dvns)!=expected or len(set(dvns))!=expected: raise RuntimeError("incorrect required DVN set")
    equal(read(n,ep,"delegates(address)",app),peer(actor),"endpoint delegate")
    ex=enc("f((uint32,address))",f"({s['maxMessageSize']},{A[n+'_executor']})")
    checks=[]
    for side,enabled in (("send",send),("receive",receive)):
        if not enabled: continue
        lib=c[side]; conf=s["confirmations"] if side=="send" else S[other]["confirmations"]
        explicit=uln(conf,dvns,255); effective=uln(conf,dvns,0)
        if side=="send":
            libok=read(n,ep,"getSendLibrary(address,uint32)",app,e)==peer(lib) and read(n,ep,"isDefaultSendLibrary(address,uint32)",app,e)==word(0)
            if not libok: configs.append(tx(n,actor,ep,data("setSendLibrary(address,uint32,address)",app,e,lib)))
        else:
            libok=read(n,ep,"getReceiveLibrary(address,uint32)",app,e)==peer(lib)+"0"*64
            if not libok: configs.append(tx(n,actor,ep,data("setReceiveLibrary(address,uint32,address,uint256)",app,e,lib,0)))
            if libok: equal(read(n,ep,"receiveLibraryTimeout(address,uint32)",app,e),"0x"+"0"*128,"old receive library grace period")
        exact=read(n,lib,"getAppUlnConfig(address,uint32)",app,e)==explicit
        effectiveOK=read(n,lib,"getUlnConfig(address,uint32)",app,e)==effective
        executorOK=side!="send" or read(n,lib,"getExecutorConfig(address,uint32)",app,e)==ex
        if not (exact and effectiveOK and executorOK):
            items=f"({e},2,{explicit})"+(f",({e},1,{ex})" if side=="send" else "")
            configs.append(tx(n,actor,ep,data("setConfig(address,address,(uint32,uint32,bytes)[])",app,lib,"["+items+"]")))
        checks.append(libok and exact and effectiveOK and executorOK)
    pactive=True
    if peerSetter:
        current=read(n,app,"peers(uint32)",e)
        pactive=current==peer(otherapp)
        if not pactive:
            if current!=word(0): raise RuntimeError("unexpected existing peer; preserve it")
            activations.append(tx(n,actor,app,data("setPeer(uint32,bytes32)",e,peer(otherapp))))
    state[n+":"+app]={"librariesAnd1of1" if reportOnly else "librariesAnd4of4":all(checks),"peerActive":pactive,"requiredDVNs":dvns}

for n,c in C.items():
    other="fraxtal" if n=="arbitrum" else "arbitrum";s=S[n]
    for key in ("cydApp","cydxApp"):
        app=A[n+"_"+key]
        equal(read(n,app,"owner()"),peer(s["owner"]),"app owner")
        route(n,app,s["owner"],A[other+"_"+key],True,True,True)
    for key in ("dvn","executor"):
        w=A[n+"_"+key]
        equal(read(n,w,"owner()"),peer(s["owner"]),"worker owner")
        equal(read(n,w,"remoteEid()"),word(c["remoteEid"]),"worker EID")
        equal(read(n,w,"sendLibrary()"),peer(c["send"]),"worker send library")
        equal(read(n,w,"fee()"),word(s[key+"FeeWei"]),"worker fee")
    equal(read(n,A[n+"_dvn"],"receiveLibrary()"),peer(c["receive"]),"DVN receive library")
    equal(read(n,A[n+"_dvn"],"verifier()"),peer(s["verifier"]),"DVN verifier")
route("fraxtal",A["fraxtal_reporter"],S["fraxtal"]["owner"],E["arbitrumReporter"],True,False,False,reportOnly=True)
route("arbitrum",E["arbitrumReporter"],E["reporterAdmin"],A["fraxtal_reporter"],False,True,True,reportOnly=True)
n="fraxtal"; owner=S[n]["owner"]; token=A["fraxtal_cydx"]
if (read(n,token,"taxRecipient1()")!=peer(A["fraxtal_freezer"]) or read(n,token,"taxRecipient2()")!=peer(A["fraxtal_burner"])):
    # For fresh deployment only: preserve any subsequently selected rates when setting recipients.
    rate1=int(read(n,token,"transferTaxRate1()"),16); rate2=int(read(n,token,"transferTaxRate2()"),16)
    configs.append(tx(n,owner,token,data("setTransferTaxes(address,uint16,address,uint16)",A["fraxtal_freezer"],rate1,A["fraxtal_burner"],rate2)))
if (read(n,token,"requestFee()")!=word(D["requestFeeWei"]) or read(n,token,"requestDelay()")!=word(delay) or read(n,token,"requestDuration()")!=word(duration)):
    configs.append(tx(n,owner,token,data("setRequestTerms(uint256,uint64,uint64)",D["requestFeeWei"],delay,duration)))
# Set only fee-related state on the fresh bridge apps and the existing token's native setter.
for n in C:
    owner=S[n]["owner"]
    freezer=E["arbitrumFreezer"] if n=="arbitrum" else A["fraxtal_freezer"]
    burner=E["arbitrumBurner"] if n=="arbitrum" else A["fraxtal_burner"]
    token=E["arbitrumCYDx"] if n=="arbitrum" else A["fraxtal_cydx"]
    if read(n,token,"gasFeeRecipient()")!=peer(F["safe"]):
        configs.append(tx(n,owner,token,data("setGasFeeRecipient(address)",F["safe"])))
    native_fee=F["ethWei"] if n=="arbitrum" else F["fraxWei"]
    for key,flat in (("cydApp",F["cydWei"]),("cydxApp",F["cydxShares"])):
        app=A[n+"_"+key]
        if read(n,app,"feeFreezer()")!=peer(freezer) or read(n,app,"feeBurner()")!=peer(burner):
            configs.append(tx(n,owner,app,data("setBridgeFeeRecipients(address,address)",freezer,burner)))
        for account in (F["safe"],burner):
            if read(n,app,"feeExempt(address)",account)!=word(1):
                configs.append(tx(n,owner,app,data("setBridgeFeeExempt(address,bool)",account,"true")))
        if (read(n,app,"bridgeEthFee()")!=word(native_fee) or read(n,app,"bridgeFlatTokenFee()")!=word(flat) or read(n,app,"bridgeFeeBps()")!=word(F["bps"])):
            configs.append(tx(n,owner,app,data("setBridgeFees(uint256,uint256,uint16)",native_fee,flat,F["bps"])))
if mode=="configure":
    emit({"phase":"configure","transactions":configs,"addresses":A,"readback":state,"bridgeFees":F});sys.exit(0)
if configs: raise RuntimeError("configuration incomplete; run configure first")
if mode=="activate":
    # Reporter peer is last: V9 blocks publication until the first snapshot arrives.
    emit({"phase":"activate","transactions":activations,"addresses":A,"readback":state});sys.exit(0)
if activations: raise RuntimeError("peer activation incomplete")
if mode=="report":
    options=D["reportOptions"]; payer=addr(D["reportPayer"])
    reporter=A["fraxtal_reporter"]
    quote=read(n,reporter,"quoteReport(bytes)",options)
    fee=int(quote[2:66],16)
    emit({"phase":"report","transaction":tx(n,payer,reporter,data("sendReport(bytes)",options),fee),"addresses":A,
          "next":"Confirm LayerZero delivery and Arbitrum SnapshotAccepted; invoke existing Arbitrum reporter publish() with caller-funded CYD."})
else:
    emit({"phase":"verify","verifiedConfigurationAndPeers":True,"addresses":A,"readback":state,
          "bridgeFees":F,"operationalDeliveryVerified":False,"note":"Configuration only. Confirm first snapshot with CurveYield-only DVN delivery and actual four-DVN token delivery separately."})
