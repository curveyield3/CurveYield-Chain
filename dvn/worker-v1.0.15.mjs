import { DurableObject } from "cloudflare:workers";
const VERSION="1.0.15";
const NETWORKS=[
 {name:"Arbitrum One",chainId:"42161",rpc:"https://arb1.arbitrum.io/rpc",eid:30110},
 {name:"Base",chainId:"8453",rpc:"https://mainnet.base.org",fallbackRpc:"https://base-rpc.publicnode.com",eid:30184},
 {name:"CurveYield Chain",chainId:"7333",rpc:"https://rpc.curveyield.org",eid:null}
];
const headers={"content-type":"application/json; charset=utf-8","cache-control":"no-store","x-content-type-options":"nosniff"};
const json=(data,status=200)=>new Response(JSON.stringify(data),{status,headers});
async function rpc(url,method,params=[],budget){
 if(budget){if(budget.remaining<=0)throw Error("RPC cycle budget exhausted");budget.remaining--;}
 const endpoint=new URL(url);const credentialed=!!(endpoint.search||endpoint.username||endpoint.password||endpoint.hostname==="lb.drpc.org");let r;try{r=await fetch(url,{method:"POST",headers:{"content-type":"application/json"},body:JSON.stringify({jsonrpc:"2.0",id:1,method,params}),signal:AbortSignal.timeout(8000),...(credentialed?{redirect:"manual"}:{})});}catch(e){throw Error("RPC transport failure: "+String(e.name??"Error"));}
 if(!r.ok)throw Error("RPC HTTP "+r.status);
 const j=await r.json();
 if(j.error)throw Error("RPC "+String(j.error.code)+": "+String(j.error.message).replace(/https?:\/\/[^\s]+/gi,"[redacted URL]").replace(/[a-zA-Z0-9_-]{28,}/g,"[redacted token]").slice(0,180));
 if(j.id!==1||j.result==null)throw Error("Missing or mismatched RPC result");
 return j.result;
}
function quantity(v){if(typeof v!=="string"||!/^0x[0-9a-f]+$/i.test(v))throw Error("Invalid RPC quantity");return BigInt(v).toString();}
const MASK = (1n << 64n) - 1n;
const ROT = [0,1,62,28,27,36,44,6,55,20,3,10,43,25,39,41,45,15,21,8,18,2,61,56,14];
const RC = [
  0x0000000000000001n,0x0000000000008082n,0x800000000000808an,0x8000000080008000n,
  0x000000000000808bn,0x0000000080000001n,0x8000000080008081n,0x8000000000008009n,
  0x000000000000008an,0x0000000000000088n,0x0000000080008009n,0x000000008000000an,
  0x000000008000808bn,0x800000000000008bn,0x8000000000008089n,0x8000000000008003n,
  0x8000000000008002n,0x8000000000000080n,0x000000000000800an,0x800000008000000an,
  0x8000000080008081n,0x8000000000008080n,0x0000000080000001n,0x8000000080008008n,
];
const rotl = (x, n) => n ? ((x << BigInt(n)) | (x >> BigInt(64 - n))) & MASK : x;
function keccak(bytes) {
  const st = Array(25).fill(0n), padded = Array.from(bytes);
  if (padded.length % 136 === 135) padded.push(129);
  else { padded.push(1); while (padded.length % 136 !== 135) padded.push(0); padded.push(128); }
  for (let p = 0; p < padded.length; p += 136) {
    for (let i = 0; i < 136; ++i) st[i >> 3] ^= BigInt(padded[p + i]) << BigInt((i & 7) * 8);
    for (const round of RC) {
      const c = Array(5), d = Array(5), b = Array(25);
      for (let x = 0; x < 5; x++) c[x] = st[x] ^ st[x+5] ^ st[x+10] ^ st[x+15] ^ st[x+20];
      for (let x = 0; x < 5; x++) d[x] = c[(x+4)%5] ^ rotl(c[(x+1)%5], 1);
      for (let y = 0; y < 5; y++) for (let x = 0; x < 5; x++) st[x+5*y] ^= d[x];
      for (let y = 0; y < 5; y++) for (let x = 0; x < 5; x++) b[y+5*((2*x+3*y)%5)] = rotl(st[x+5*y], ROT[x+5*y]);
      for (let y = 0; y < 5; y++) for (let x = 0; x < 5; x++) st[x+5*y] = b[x+5*y] ^ ((~b[(x+1)%5+5*y]) & b[(x+2)%5+5*y]);
      st[0] ^= round;
    }
  }
  const out = new Uint8Array(32);
  for (let i = 0; i < 32; ++i) out[i] = Number((st[i >> 3] >> BigInt(8 * (i & 7))) & 255n);
  return out;
}

const LZ_ENDPOINT="0x1a44076050125825900e736c501f859c50fe728c";
const SCAN={42161:{endpoint:LZ_ENDPOINT,secondary:"https://arbitrum-one-rpc.blockreq.com/v1/rpc/public",alternates:["https://arbitrum.api.onfinality.io/public","https://arbitrum.drpc.org"],span:2048},8453:{endpoint:LZ_ENDPOINT,secondary:"https://base.public.blockpi.network/v1/rpc/public",alternates:["https://base.api.onfinality.io/public","https://base.drpc.org"],span:1024}};
const hashHex=s=>"0x"+Array.from(keccak(Uint8Array.from(s.replace(/^0x/,"").match(/../g)||[],x=>parseInt(x,16))),x=>x.toString(16).padStart(2,"0")).join("");
const sig=s=>hashHex(Array.from(new TextEncoder().encode(s),x=>x.toString(16).padStart(2,"0")).join(""));
const PACKET_TOPIC=sig("PacketSent(bytes,bytes,address)");
const FEE_TOPIC=sig("DVNFeePaid(address[],address[],uint256[])");
const callSig=s=>sig(s).slice(0,10);
const lower=s=>String(s??"").toLowerCase();
const hexNum=n=>"0x"+BigInt(n).toString(16);
const pad=n=>BigInt(n).toString(16).padStart(64,"0");
function cleanHex(x){if(typeof x!=="string"||!/^0x(?:[0-9a-f]{2})*$/i.test(x))throw Error("Invalid hex");return x.slice(2).toLowerCase();}
function abiWord(h,i){if(!Number.isSafeInteger(i)||i<0||i+64>h.length)throw Error("ABI word outside data");return h.slice(i,i+64);}
function abiNum(h,i){return BigInt("0x"+abiWord(h,i));}
function abiAddress(h,i){const w=abiWord(h,i);if(!/^0{24}[0-9a-f]{40}$/.test(w))throw Error("Invalid ABI address");return "0x"+w.slice(24);}
function abiOffset(h,i){const n=abiNum(h,i);if(n>BigInt(h.length/2)||n%32n)throw Error("Invalid ABI offset");return Number(n)*2;}
function abiBytes(h,i){const off=abiOffset(h,i),n=abiNum(h,off);if(n>BigInt((h.length-off-64)/2))throw Error("Invalid ABI bytes length");return h.slice(off+64,off+64+Number(n)*2);}
function abiArray(h,i,addresses){const off=abiOffset(h,i),n=abiNum(h,off);if(n>256n||off+64+Number(n)*64>h.length)throw Error("Invalid ABI array");return Array.from({length:Number(n)},(_,j)=>addresses?abiAddress(h,off+64+j*64):abiNum(h,off+64+j*64).toString());}
function packetDecode(log,n){
 const h=cleanHex(log.data),packet=abiBytes(h,0),options=abiBytes(h,64),sendLibrary=abiAddress(h,128);
 if(packet.length<226||packet.slice(0,2)!=="01")throw Error("Unsupported or truncated V1 packet");
 const header=packet.slice(0,162),nonce=BigInt("0x"+packet.slice(2,18)).toString(),srcEid=Number(BigInt("0x"+packet.slice(18,26))),sender="0x"+packet.slice(26,90),dstEid=Number(BigInt("0x"+packet.slice(90,98))),receiver="0x"+packet.slice(98,162),guid="0x"+packet.slice(162,226);
 if(srcEid!==n.eid||!/^0x0{24}[0-9a-f]{40}$/.test(sender))throw Error("Packet source identity mismatch");
 return {nonce,srcEid,sender,dstEid,receiver,guid,sendLibrary,header:"0x"+header,headerHash:hashHex(header),payloadHash:hashHex(packet.slice(162)),guidMatches:hashHex(header.slice(2))===guid,messageBytes:(packet.length-226)/2,optionsBytes:options.length/2};
}
function feeDecode(log){const h=cleanHex(log.data),required=abiArray(h,0,true),optional=abiArray(h,64,true),fees=abiArray(h,128,false);if(fees.length!==required.length+optional.length)throw Error("Fee array length mismatch");return {required,optional,feesWei:fees,totalWei:fees.reduce((a,b)=>a+BigInt(b),0n).toString()};}
function sameLog(a,b){return lower(a.address)===lower(b.address)&&lower(a.data)===lower(b.data)&&lower(a.blockHash)===lower(b.blockHash)&&lower(a.transactionHash)===lower(b.transactionHash)&&quantity(a.logIndex)===quantity(b.logIndex)&&JSON.stringify(a.topics.map(lower))===JSON.stringify(b.topics.map(lower));}
function blockInfo(b){if(!b||!/^0x[0-9a-f]{64}$/i.test(b.hash))throw Error("Missing canonical block hash");return {number:quantity(b.number),hash:lower(b.hash)};}
const ETH_DEST={name:"Ethereum",chainId:"1",eid:30101,rpc:"https://ethereum-rpc.publicnode.com",fallbackRpc:"https://eth.drpc.org",alternates:["https://rpc.flashbots.net"]};
function destinationNetwork(eid){return eid===30101?ETH_DEST:NETWORKS.find(n=>n.eid===eid&&SCAN[n.chainId]);}
function runtimeNetwork(n,env){const url=env?.["DVN_RPC_"+n.chainId];if(typeof url!=="string")return n;try{if(new URL(url).protocol==="https:")return {...n,privateRpc:url};}catch{}return n;}
function rpcCandidates(n){const c=SCAN[n.chainId];return [...new Set([n.privateRpc,...(n.chainId==="8453"?[c?.secondary,n.fallbackRpc,n.rpc]:[n.rpc,c?.secondary,n.fallbackRpc]),...(c?.alternates??[]),...(n.alternates??[])].filter(Boolean))];}
async function readOn(n,method,params=[]){const errors=[];for(const u of rpcCandidates(n)){try{return {value:await rpc(u,method,params,n.budget),url:u};}catch(e){errors.push(new URL(u).hostname+": "+String(e.message??e).slice(0,140));}}throw Error(errors.join("; "));}
async function contractCall(n,to,data){return cleanHex((await readOn(n,"eth_call",[{to,data},"latest"])).value);}
async function destinationConfig(p,budget,env){
 const network=destinationNetwork(p.dstEid);if(!network)return {state:"destination_not_configured"};
 const n={...runtimeNetwork(network,env),budget};
 if(!/^0x0{24}[0-9a-f]{40}$/.test(p.receiver))return {state:"receiver_not_evm"};
 const args=p.receiver.slice(2)+pad(p.srcEid);
 const result=await contractCall(n,(SCAN[n.chainId]?.endpoint??LZ_ENDPOINT),callSig("getReceiveLibrary(address,uint32)")+args),library=abiAddress(result,0);
 const cfg=await contractCall(n,library,callSig("getUlnConfig(address,uint32)")+args);
 const off=abiOffset(cfg,0),tuple=cfg.slice(off),confirmations=abiNum(tuple,0),required=abiArray(tuple,256,true),optional=abiArray(tuple,320,true);
 if(abiNum(tuple,64)!==BigInt(required.length)||abiNum(tuple,128)!==BigInt(optional.length)||abiNum(tuple,192)>BigInt(optional.length))throw Error("ULN config count mismatch");
 return {state:"read_only",library,confirmations:confirmations.toString(),required,optional,optionalThreshold:abiNum(tuple,192).toString(),assignment:"curve_yield_dvn_not_deployed",observedAt:new Date().toISOString()};
}

// Candidate encoding only: no authorization, signature, expiration, or transaction.
function unsignedVerification(p,confirmations,destination){
 const header=cleanHex(p.header),payload=cleanHex(p.payloadHash);
 if(header.length!==162||payload.length!==64||confirmations<0n||confirmations>0xffffffffffffffffn||!p.guidMatches)throw Error("Invalid verification encoding inputs");
 const selector=callSig("verify(bytes,bytes32,uint64)");
 const data=selector+pad(96)+payload+pad(confirmations)+pad(81)+header.padEnd(192,"0");
 return {state:"unsigned_observation_only",target:destination?.state==="read_only"?destination.library:null,sourceEid:p.srcEid,destinationEid:p.dstEid,observedConfirmations:confirmations.toString(),calldata:data,calldataHash:hashHex(data),authorized:false,signature:null};
}

/* CurveYield Base <-> Arbitrum bridge v1: unsigned-only extension of existing
 * packet observation. This deliberately has no key handling or submission path.
 * CURVEYIELD_LZ_DEPLOYMENTS_V1 is optional public deployment metadata, not a secret.
 * The recorded evidence is not a fresh independent finality proof.
 */
const BRIDGE_V1_ROUTES={"30110":{"name":"arbitrum","chainId":42161,"remoteEid":30184,"endpoint":"0x1a44076050125825900e736c501f859c50fe728c","sendLibrary":"0x975bcd720be66659e3eb3c0e4f1866a3020e493a","receiveLibrary":"0x7b9e184e07a6ee1ac23eae0fe8d6be2f663f05e6","externalDVNs":["0xd56e4eab23cb81f43168f9f45211eb027b9ac7cc","0xeae839784e5f6c79bbaf34b6023a2f62e134ab39","0x2f55c492897526677c5b68fb199ea31e2c126416"]},"30184":{"name":"base","chainId":8453,"remoteEid":30110,"endpoint":"0x1a44076050125825900e736c501f859c50fe728c","sendLibrary":"0xb5320b0b3a13cc860893e2bd79fcd7e13484dda2","receiveLibrary":"0xc70ab6f32772f59fbfc23889caf4ba3376c84baf","externalDVNs":["0xd56e4eab23cb81f43168f9f45211eb027b9ac7cc","0xc2a0c36f5939a14966705c7cec813163faeea1f0","0x9e059a54699a285714207b43b055483e78faac25"]}};
function bridgeV1Address(a){
 const s=lower(a);
 if(!/^0x[0-9a-f]{40}$/.test(s)||/^0x0{40}$/.test(s))throw Error("Invalid configured bridge address");
 return s;
}
function bridgeV1SetEqual(a,b){return Array.isArray(a)&&a.length===b.length&&a.map(lower).sort().every((x,i)=>x===b[i]);}
function bridgeV1Plan(item,env){
 if(!env?.CURVEYIELD_LZ_DEPLOYMENTS_V1)return {state:"deployment_unconfigured",authorized:false};
 try{
  const cfg=typeof env.CURVEYIELD_LZ_DEPLOYMENTS_V1==="string"?JSON.parse(env.CURVEYIELD_LZ_DEPLOYMENTS_V1):env.CURVEYIELD_LZ_DEPLOYMENTS_V1;
  const p=item.packet,s=BRIDGE_V1_ROUTES[p?.srcEid],d=BRIDGE_V1_ROUTES[p?.dstEid];
  if(!s||!d||s.remoteEid!==p.dstEid)return {state:"outside_bridge_routes",authorized:false};
  const sc=cfg[s.name],dc=cfg[d.name];
  const sourceDvn=bridgeV1Address(sc.dvn),destDvn=bridgeV1Address(dc.dvn),verifier=bridgeV1Address(dc.verifier);
  const sourceDVNs=[sourceDvn,...s.externalDVNs].sort(),destDVNs=[destDvn,...d.externalDVNs].sort();
  if(new Set(sourceDVNs).size!==4||new Set(destDVNs).size!==4)throw Error("Expected four distinct DVNs per side");
  const asWord=a=>"0x"+bridgeV1Address(a).slice(2).padStart(64,"0");
  const app=["messenger","tokenApp"].find(k=>p.sender===asWord(sc[k])&&p.receiver===asWord(dc[k]));
  if(!app||lower(p.sendLibrary)!==s.sendLibrary)return {state:"outside_configured_apps",authorized:false};
  if(!item.receiptCorroborated||item.feeObservation?.state!=="candidate_not_assignment"||!p.guidMatches)
   return {state:"awaiting_corroborated_packet_and_fee_event",authorized:false};
  if(!bridgeV1SetEqual(item.feeObservation.required,sourceDVNs)||item.feeObservation.optional?.length!==0)
   return {state:"source_assignment_mismatch",authorized:false};
  const receive=item.destination;
  if(receive?.state!=="read_only"||lower(receive.library)!==d.receiveLibrary||!bridgeV1SetEqual(receive.required,destDVNs)||receive.optional?.length!==0||receive.optionalThreshold!=="0")
   return {state:"destination_config_mismatch",authorized:false};
  const expected=BigInt(sc.confirmations);
  if(expected<=0n||expected>=0xffffffffffffffffn||BigInt(receive.confirmations)!==expected)
   return {state:"confirmation_policy_mismatch",authorized:false};
  if(item.finalizedConfirmations===null||item.finalizedConfirmations===undefined||BigInt(item.finalizedConfirmations)<expected)
   return {state:"awaiting_observed_confirmation_depth",authorized:false};
  const confirmations=BigInt(item.finalizedConfirmations);
  const original=unsignedVerification(p,confirmations,receive);
  const attest={chainId:d.chainId,from:verifier,to:destDvn,data:callSig("attest(bytes,bytes32,uint64)")+original.calldata.slice(10),value:"0"};
  const packet=abiBytes(cleanHex(item.log.data),0);
  if(hashHex(packet.slice(162))!==p.payloadHash||"0x"+packet.slice(162,226)!==p.guid)throw Error("Stored packet bytes mismatch");
  const header=cleanHex(p.header),payload=cleanHex(p.payloadHash),message=packet.slice(226);
  const tail=x=>pad(x.length/2)+x.padEnd(Math.ceil(x.length/64)*64,"0");
  const commit={chainId:d.chainId,to:d.receiveLibrary,value:"0",data:callSig("commitVerification(bytes,bytes32)")+pad(64)+payload+tail(header)};
  // Exact native EndpointV2 lzReceive ABI, including static Origin tuple and two dynamic bytes fields.
  const msgTail=tail(message);
  const data=callSig("lzReceive((uint32,bytes32,uint64),address,bytes32,bytes,bytes)")+
    pad(p.srcEid)+cleanHex(p.sender)+pad(p.nonce)+cleanHex(p.receiver)+cleanHex(p.guid)+pad(224)+pad(224+msgTail.length/2)+msgTail+pad(0);
  return {state:"candidate_unsigned_only",authorized:false,signingActive:false,submissionActive:false,
   app,sourceEid:p.srcEid,destinationEid:p.dstEid,sourceDVNs,destinationDVNs:destDVNs,
   observedConfirmations:confirmations.toString(),requiredConfirmations:expected.toString(),
   sourceReceiptProviders:item.receiptProviders??[],attest,commit,
   delivery:{chainId:d.chainId,to:d.endpoint,data,value:null,options:"0x"+abiBytes(cleanHex(item.log.data),64)},
   limitations:["Recheck canonical source receipt and finality independently before attestation",
     "Confirm native hashLookup for all four required DVNs before commit",
     "Determine bounded gas and native value from actual execution options before delivery",
     "Check inbound payload and receipt status; no execution or compose submission in read-only mode"]};
 }catch(e){return {state:"invalid_bridge_evidence_or_configuration",authorized:false,error:String(e.message??e).slice(0,180)};}
}

const SETTLEMENT={
 "42161":{kind:"nitro",parent:"1",rollup:"0x4dceb440657f21083db8add07665f8ddbe1dcfc0",minBlock:0},
 "7333":{kind:"nitro",parent:"42161",rollup:"0xac3ec15201a21feed4600424ffa36531ac29a9b0",minBlock:528827944},
 "8453":{kind:"op_stack",parent:"1",portal:"0x49048044d57e1c92a77f79988d21fa8faf74e97e"}
};
const ETH_PARENT=["https://ethereum-rpc.publicnode.com","https://eth.drpc.org","https://rpc.flashbots.net"];
async function settlementObservation(n,prior,budget,env){
 const c=SETTLEMENT[n.chainId],out={chain:n.name,chainId:n.chainId,parentChainId:c.parent,kind:c.kind,observedAt:new Date().toISOString(),packetFinalityProven:false,contract:c.rollup??c.portal};
 let url,parentBlock,errors=[];
 const urls=c.parent==="1"?[...new Set([runtimeNetwork(ETH_DEST,env).privateRpc,...ETH_PARENT].filter(Boolean))]:rpcCandidates(runtimeNetwork(NETWORKS.find(x=>x.chainId===c.parent),env));
 for(const u of urls){try{if(quantity(await rpc(u,"eth_chainId",[],budget))!==c.parent)throw Error("Parent chain identity mismatch");parentBlock=blockInfo(await rpc(u,"eth_getBlockByNumber",["finalized",false],budget));url=u;break;}catch(e){errors.push(new URL(u).hostname+": "+String(e.message??e).slice(0,100));if(budget.remaining<4)break;}}
 if(!url)return {...out,state:"parent_rpc_unavailable",errors};
 out.parentBlock=parentBlock;out.parentProvider=new URL(url).hostname;const tag=hexNum(parentBlock.number);
 const validated=new Set([url]);const parentRpc=async(method,params)=>{
 const failures=[];
 for(const u of [...new Set([url,...urls])]){
  if(budget.remaining<=0)break;
  try{
   if(!validated.has(u)){
    if(budget.remaining<3)break;
    if(quantity(await rpc(u,"eth_chainId",[],budget))!==c.parent)throw Error("Alternate parent chain mismatch");
    const b=blockInfo(await rpc(u,"eth_getBlockByNumber",[tag,false],budget));
    if(b.number!==parentBlock.number||b.hash!==parentBlock.hash)throw Error("Alternate parent block mismatch");
    validated.add(u);
   }
   const value=await rpc(u,method,params,budget);url=u;out.parentReadProvider=new URL(u).hostname;return value;
  }catch(e){failures.push(new URL(u).hostname+": "+String(e.message??e).slice(0,100));}
 }
 throw Error(failures.join("; ")||"Parent RPC cycle budget exhausted");
 };
 const read=async(to,data)=>cleanHex(await parentRpc("eth_call",[{to,data},tag]));
 try{
  if(c.kind==="nitro"){
   const latest=await read(c.rollup,callSig("latestConfirmed()"));
   if(latest.length!==64||/^0+$/.test(latest))throw Error("Invalid or empty latestConfirmed result");
   out.assertionHash="0x"+latest;
   const a=await read(c.rollup,callSig("getAssertion(bytes32)")+latest);
   if(a.length!==384)throw Error("Unexpected BoLD assertion ABI");
   const status=abiNum(a,256);out.assertionStatus=status.toString();out.assertionCreatedAtParentBlock=abiNum(a,128).toString();
   out.state=status===2n?"confirmed_assertion_observed":"assertion_status_not_confirmed";
   if(status===2n){
    if(prior?.assertionHash===out.assertionHash&&prior.confirmationEvent){out.confirmationEvent=prior.confirmationEvent;out.childAnchor=prior.childAnchor??null;if(!out.childAnchor&&budget.remaining>0){try{const b=await readOn({...n,budget},"eth_getBlockByHash",[out.confirmationEvent.childBlockHash,false]);const child=blockInfo(b.value);if(child.hash!==out.confirmationEvent.childBlockHash)throw Error("Child block hash mismatch");out.childAnchor=child;}catch(e){out.childAnchorError=String(e.message??e).slice(0,200);}}}
    else if(budget.remaining>=2){
     const end=Math.min(Number(parentBlock.number),prior?.assertionHash===out.assertionHash&&Number.isSafeInteger(prior.nextSearchEnd)?prior.nextSearchEnd:Number(parentBlock.number));
     const floor=Math.max(c.minBlock,Number(out.assertionCreatedAtParentBlock)),start=Math.max(floor,end-1999);
     if(end>=start){const logs=await parentRpc("eth_getLogs",[{address:c.rollup,topics:[sig("AssertionConfirmed(bytes32,bytes32,bytes32)"),out.assertionHash],fromBlock:hexNum(start),toBlock:hexNum(end)}]);if(!Array.isArray(logs))throw Error("Invalid assertion event response");
      const l=logs.find(x=>lower(x.address)===c.rollup&&lower(x.topics?.[0])===sig("AssertionConfirmed(bytes32,bytes32,bytes32)")&&lower(x.topics?.[1])===out.assertionHash&&!x.removed);
      if(l){const data=cleanHex(l.data);if(data.length!==128)throw Error("Unexpected assertion confirmation event");out.confirmationEvent={parentBlock:quantity(l.blockNumber),parentBlockHash:l.blockHash,transactionHash:l.transactionHash,childBlockHash:"0x"+data.slice(0,64),sendRoot:"0x"+data.slice(64)};
       try{const b=await readOn({...n,budget},"eth_getBlockByHash",[out.confirmationEvent.childBlockHash,false]);const child=blockInfo(b.value);if(child.hash!==out.confirmationEvent.childBlockHash)throw Error("Child block hash mismatch");out.childAnchor=child;}catch(e){out.childAnchorError=String(e.message??e).slice(0,200);}
      }else out.nextSearchEnd=start-1;
     }else out.eventSearchExhausted=true;
    }
   }
  }else{
   const registry=abiAddress(await read(c.portal,callSig("anchorStateRegistry()")),0);
   if(/^0x0{40}$/.test(registry))throw Error("Zero anchor registry");
   const a=await read(registry,callSig("getAnchorRoot()"));
   if(a.length!==128)throw Error("Unexpected anchor-root ABI");
   out.anchorRegistry=registry;out.anchorRoot="0x"+abiWord(a,0);out.l2SequenceNumber=abiNum(a,64).toString();out.state="anchor_root_observed";
  }
 }catch(e){out.error=String(e.message??e).slice(0,500);out.state=out.state??"settlement_read_error";}
 return out;
}
export class DVNState extends DurableObject{
 constructor(ctx,env){super(ctx,env);this.env=env;this.storage=ctx.storage;this.sql=ctx.storage.sql;this.sql.exec("CREATE TABLE IF NOT EXISTS network_health (name TEXT PRIMARY KEY, observed_at TEXT NOT NULL, data TEXT NOT NULL)");this.sql.exec("CREATE TABLE IF NOT EXISTS lz_scan (chain TEXT PRIMARY KEY, data TEXT NOT NULL)");this.sql.exec("CREATE TABLE IF NOT EXISTS lz_packet (id TEXT PRIMARY KEY, chain TEXT NOT NULL, block_no INTEGER NOT NULL, state TEXT NOT NULL, data TEXT NOT NULL)");this.sql.exec("CREATE INDEX IF NOT EXISTS lz_packet_queue ON lz_packet(chain,state,block_no)");this.sql.exec("CREATE TABLE IF NOT EXISTS lz_chain_observation (chain TEXT PRIMARY KEY, data TEXT NOT NULL)");this.sql.exec("CREATE TABLE IF NOT EXISTS lz_settlement (chain TEXT PRIMARY KEY, data TEXT NOT NULL)");ctx.blockConcurrencyWhile(async()=>{if(await this.storage.get("monitorVersion")!==VERSION||await this.storage.getAlarm()===null){await this.storage.setAlarm(Date.now()+1000);await this.storage.put("monitorVersion",VERSION);}});}
 async status(){
 const rows=[...this.sql.exec("SELECT name, observed_at, data FROM network_health")];
 return {project:"CurveYield DVN",version:VERSION,stage:"read_only_discovery",verificationActive:false,signingActive:false,submissionActive:false,quorum:"1-of-1 planned",bridgeV1:{requiredDVNs:4,optionalDVNs:0,configured:!!this.env.CURVEYIELD_LZ_DEPLOYMENTS_V1,signingActive:false,submissionActive:false},officialCurveYieldOnboarding:false,networks:NETWORKS.map(n=>{const row=rows.find(r=>r.name===n.name);return {name:n.name,expectedChainId:n.chainId,endpointId:n.eid,health:row?JSON.parse(row.data):null,observedAt:row?.observed_at??null};})};
 }
 async alarm(){await this.storage.setAlarm(Date.now()+60000);await this.refresh();await this.observeLayerZero();await this.observeSettlement();}
 async observeSettlement(){
 const prior=[...this.sql.exec("SELECT chain,data FROM lz_settlement")].map(r=>({chain:r.chain,data:JSON.parse(r.data)}));
 const n=[...NETWORKS].sort((a,b)=>(prior.find(r=>r.chain===a.chainId)?.data?.observedAt??"").localeCompare(prior.find(r=>r.chain===b.chainId)?.data?.observedAt??""))[0];
 const result=await settlementObservation(runtimeNetwork(n,this.env),prior.find(r=>r.chain===n.chainId)?.data,{remaining:8},this.env);
 this.sql.exec("INSERT INTO lz_settlement VALUES(?,?) ON CONFLICT(chain) DO UPDATE SET data=excluded.data",n.chainId,JSON.stringify(result));
 }
 async observeLayerZero(){
  for(const network of NETWORKS){
   const n={...runtimeNetwork(network,this.env),budget:{remaining:SCAN[network.chainId]?14:3}};
   const observation={observedAt:new Date().toISOString(),chain:n.name,policy:"RPC finalized tag observation only",assertionConfirmed:false};
   const results=await Promise.allSettled([readOn(n,"eth_getBlockByNumber",["safe",false]),readOn(n,"eth_getBlockByNumber",["finalized",false]),readOn(n,"eth_gasPrice")]);
   for(const [i,k] of ["safe","finalized","gasPriceWei"].entries()){const r=results[i];try{if(r.status!=="fulfilled")throw r.reason;observation[k]=i===2?quantity(r.value.value):blockInfo(r.value.value);observation[k+"Provider"]=new URL(r.value.url).hostname;}catch(e){observation[k+"Error"]=String(e.message??e).slice(0,400);}}
   this.sql.exec("INSERT INTO lz_chain_observation VALUES(?,?) ON CONFLICT(chain) DO UPDATE SET data=excluded.data",n.chainId,JSON.stringify(observation));
   if(!SCAN[n.chainId])continue;
   try{if(observation.finalized)await this.scan(n,observation.finalized);else throw Error("Finalized tag unavailable");}
   catch(e){const state=this.scanState(n);state.error=String(e.message??e).slice(0,500);this.saveScan(n,state);}
   try{if(n.budget.remaining>=4)await this.inspectPacket(n,"corroborate");if(n.budget.remaining>=4)await this.refreshUnsignedPlan(n);for(let i=0;i<3&&n.budget.remaining>=3;i++){if(!await this.inspectPacket(n,"primary"))break;}}catch(e){console.error("DVN packet inspection",n.name,String(e.message??e));}
  }
 }
 scanState(n){const row=[...this.sql.exec("SELECT data FROM lz_scan WHERE chain=?",n.chainId)][0];return row?JSON.parse(row.data):{};}
 saveScan(n,s){this.sql.exec("INSERT INTO lz_scan VALUES(?,?) ON CONFLICT(chain) DO UPDATE SET data=excluded.data",n.chainId,JSON.stringify(s));}
 async scan(n,finalized){
  const cfg=SCAN[n.chainId],s=this.scanState(n),end=Number(finalized.number);
  if(!Number.isSafeInteger(end))throw Error("Invalid finalized height");
  if(s.anchor){const canonical=blockInfo((await readOn(n,"eth_getBlockByNumber",[hexNum(s.next-1),false])).value);if(canonical.hash!==s.anchor){s.reorgDetected=true;this.saveScan(n,s);throw Error("Finalized cursor anchor changed; retained observations are not trusted");}}
  if(s.reorgDetected)throw Error("Finalized cursor requires reconciliation");
  const from=s.next??Math.max(0,end-127);if(from>end){s.error=null;this.saveScan(n,s);return;}
  const span=s.span??cfg.span,to=Math.min(end,from+span-1);
  const logs=(await readOn(n,"eth_getLogs",[{address:cfg.endpoint,topics:[PACKET_TOPIC],fromBlock:hexNum(from),toBlock:hexNum(to)}])).value;
  if(!Array.isArray(logs))throw Error("Invalid log response");
  if(logs.length>48&&span>1){s.span=Math.max(1,Math.floor(span/2));s.error="Dense range; narrowing scan without advancing cursor";this.saveScan(n,s);return;}
  if(logs.length>48)throw Error("Single block exceeds current per-cycle observation budget");
  const anchor=blockInfo((await readOn(n,"eth_getBlockByNumber",[hexNum(to),false])).value);
  if(Number(anchor.number)!==to)throw Error("Cursor anchor height mismatch");
  for(const l of logs){const height=Number(quantity(l.blockNumber));if(lower(l.address)!==cfg.endpoint||lower(l.topics?.[0])!==PACKET_TOPIC||l.removed||height<from||height>to||!/^0x[0-9a-f]{64}$/i.test(l.transactionHash)||!/^0x[0-9a-f]{64}$/i.test(l.blockHash))throw Error("Unexpected packet log");}
  this.storage.transactionSync(()=>{for(const l of logs){const id=n.chainId+":"+lower(l.transactionHash)+":"+quantity(l.logIndex);this.sql.exec("INSERT OR IGNORE INTO lz_packet VALUES(?,?,?,?,?)",id,n.chainId,Number(quantity(l.blockNumber)),"observed",JSON.stringify({log:l,assignment:"curve_yield_dvn_not_deployed",observedAt:new Date().toISOString()}));}
   s.start=s.start??from;s.next=to+1;s.anchor=anchor.hash;s.error=null;s.lastScanAt=new Date().toISOString();s.lastRange={from,to,packets:logs.length};s.span=Math.min(cfg.span,span*2);this.saveScan(n,s);});
 }
 async estimatePlan(item,budget){
  const plan=item.unsignedPlan,dn=destinationNetwork(item.packet?.dstEid);if(!plan?.target||!dn||budget.remaining<2)return;
  try{
   const est=await readOn({...runtimeNetwork(dn,this.env),budget},"eth_estimateGas",[{to:plan.target,data:plan.calldata}]);
   const o=[...this.sql.exec("SELECT data FROM lz_chain_observation WHERE chain=?",dn.chainId)][0],g=o?JSON.parse(o.data):null;
   let price=g?.gasPriceWei??null,at=g?.observedAt??null;
   if(price===null&&budget.remaining>0){try{price=quantity((await readOn({...runtimeNetwork(dn,this.env),budget},"eth_gasPrice")).value);at=new Date().toISOString();}catch{}}
   const gas=quantity(est.value);plan.directCallGasEstimate={gas,provider:new URL(est.url).hostname,gasPriceWei:price,executionCostWei:price?(BigInt(gas)*BigInt(price)).toString():null,priceObservedAt:at,scope:"direct library call only, not DVN execute; excludes additional rollup fees"};
   delete plan.gasEstimateError;
  }catch(e){plan.gasEstimateError=String(e.message??e).slice(0,300);}
 }
 async refreshUnsignedPlan(n){
  if(n.budget.remaining<4||this.scanState(n).reorgDetected)return false;
  const cutoff=new Date(Date.now()-300000).toISOString();
  const row=[...this.sql.exec("SELECT id,data FROM lz_packet WHERE chain=? AND json_extract(data,'$.primaryReceiptObserved')=1 AND json_extract(data,'$.packet.dstEid') IN (30101,30110,30184) AND (json_extract(data,'$.unsignedPlan.target') IS NULL OR (json_extract(data,'$.unsignedPlan.directCallGasEstimate') IS NULL)) AND (json_extract(data,'$.planAttemptAt') IS NULL OR json_extract(data,'$.planAttemptAt')<?) ORDER BY COALESCE(json_extract(data,'$.planAttemptAt'),''),block_no LIMIT 1",n.chainId,cutoff)][0];if(!row)return false;
  const item=JSON.parse(row.data);item.planAttemptAt=new Date().toISOString();
  try{
   const p=item.packet,record=[...this.sql.exec("SELECT data FROM lz_chain_observation WHERE chain=?",n.chainId)][0],f=record?JSON.parse(record.data).finalized:null;
   if(!f||BigInt(f.number)<BigInt(item.log.blockNumber))throw Error("Source finalized observation insufficient");
   item.finalizedConfirmations=(BigInt(f.number)-BigInt(item.log.blockNumber)+1n).toString();
   item.destination=await destinationConfig(p,n.budget,this.env);
   item.unsignedPlan=unsignedVerification(p,BigInt(item.finalizedConfirmations),item.destination);
   await this.estimatePlan(item,n.budget);
   delete item.planError;
  }catch(e){item.planError=String(e.message??e).slice(0,500);}
  this.sql.exec("UPDATE lz_packet SET data=? WHERE id=?",JSON.stringify(item),row.id);return true;
 }
 async inspectPacket(n,mode="primary"){
  const s=this.scanState(n);if(s.reorgDetected)return;
  const cutoff=new Date(Date.now()-300000).toISOString();
  const query=mode==="primary"?"SELECT id,data FROM lz_packet WHERE chain=? AND state IN ('observed','inspection_error') AND COALESCE(json_extract(data,'$.primaryReceiptObserved'),0)=0 AND (json_extract(data,'$.lastAttemptAt') IS NULL OR json_extract(data,'$.lastAttemptAt')<?) ORDER BY block_no,id LIMIT 1":"SELECT id,data FROM lz_packet WHERE chain=? AND state IN ('observed','inspection_error','primary_observed') AND json_extract(data,'$.primaryReceiptObserved')=1 AND (json_extract(data,'$.lastCorroborationAt') IS NULL OR json_extract(data,'$.lastCorroborationAt')<?) ORDER BY COALESCE(json_extract(data,'$.lastCorroborationAt'),''),block_no,id LIMIT 1";
  const row=[...this.sql.exec(query,n.chainId,cutoff)][0];if(!row)return false;
  const item=JSON.parse(row.data),l=item.log,cfg=SCAN[n.chainId];let state=mode==="primary"?"observed":"primary_observed";
  try{
   const p=packetDecode(l,n);item.packet=p;if(!p.guidMatches)throw Error("GUID mismatch");
   const primary=await readOn(n,"eth_getTransactionReceipt",[l.transactionHash]);
   const primaryReceipt=primary.value;if(lower(primaryReceipt.transactionHash)!==lower(l.transactionHash)||lower(primaryReceipt.blockHash)!==lower(l.blockHash)||quantity(primaryReceipt.status)!=="1"||!primaryReceipt.logs.some(x=>sameLog(x,l)))throw Error("Primary receipt evidence mismatch");
   item.primaryReceiptObserved=true;item.primaryReceiptProvider=new URL(primary.url).hostname;
   const prior=primaryReceipt.logs.filter(x=>lower(x.address)===cfg.endpoint&&lower(x.topics?.[0])===PACKET_TOPIC&&BigInt(x.logIndex)<BigInt(l.logIndex)).reduce((m,x)=>BigInt(x.logIndex)>m?BigInt(x.logIndex):m,-1n);
   const primaryFees=primaryReceipt.logs.filter(x=>lower(x.address)===p.sendLibrary&&lower(x.topics?.[0])===FEE_TOPIC&&BigInt(x.logIndex)>prior&&BigInt(x.logIndex)<BigInt(l.logIndex));
   try{item.feeObservation=primaryFees.length===1?{state:"single_provider_candidate_not_assignment",...feeDecode(primaryFees[0])}:{state:"missing_or_ambiguous",candidates:primaryFees.length};}catch(e){item.feeObservation={state:"decode_error",error:String(e.message??e).slice(0,200)};}
   const f=[...this.sql.exec("SELECT data FROM lz_chain_observation WHERE chain=?",n.chainId)][0],finalized=f?JSON.parse(f.data).finalized:null;
   item.finalizedConfirmations=finalized&&BigInt(finalized.number)>=BigInt(l.blockNumber)?(BigInt(finalized.number)-BigInt(l.blockNumber)+1n).toString():null;
   if(!item.destination||item.destination.state==="read_error"||(item.destination.state==="destination_not_configured"&&destinationNetwork(p.dstEid))){try{item.destination=await destinationConfig(p,n.budget,this.env);}catch(e){item.destination={state:"read_error",error:String(e.message??e).slice(0,500)};}}
   if(item.finalizedConfirmations!==null&&!item.unsignedPlan?.directCallGasEstimate){const c=BigInt(item.finalizedConfirmations);item.unsignedPlan=unsignedVerification(p,c,item.destination);}
   if(mode==="primary"){
    await this.estimatePlan(item,n.budget);
    item.primaryObservedAt=new Date().toISOString();item.error=null;this.sql.exec("UPDATE lz_packet SET state=?,data=? WHERE id=?","primary_observed",JSON.stringify(item),row.id);return true;}
   item.lastCorroborationAt=new Date().toISOString();
   let other,receipt2,block2;const errors=[];
   for(const candidate of rpcCandidates(n).filter(u=>new URL(u).hostname!==new URL(primary.url).hostname)){try{
    if(quantity(await rpc(candidate,"eth_chainId",[],n.budget))!==n.chainId)throw Error("Independent RPC identity mismatch");
    [receipt2,block2]=await Promise.all([rpc(candidate,"eth_getTransactionReceipt",[l.transactionHash],n.budget),rpc(candidate,"eth_getBlockByNumber",[l.blockNumber,false],n.budget)]);
    other=candidate;break;
   }catch(e){errors.push(new URL(candidate).hostname+": "+String(e.message??e).slice(0,150));}}
   if(!other)throw Error("Independent receipt RPC unavailable: "+errors.join("; "));
   const receipt=primary.value,canonical=blockInfo(block2);
   for(const rr of [receipt,receipt2]){if(lower(rr.transactionHash)!==lower(l.transactionHash)||lower(rr.blockHash)!==lower(l.blockHash)||quantity(rr.status)!=="1"||!rr.logs.some(x=>sameLog(x,l)))throw Error("Receipt evidence mismatch");}
   if(canonical.hash!==lower(l.blockHash)||canonical.number!==quantity(l.blockNumber))throw Error("Independent canonical block mismatch");
   item.receiptProviders=[new URL(primary.url).hostname,new URL(other).hostname];item.receiptProviderErrors=errors;item.receiptCorroborated=true;
   const previous=receipt.logs.filter(x=>lower(x.address)===cfg.endpoint&&lower(x.topics?.[0])===PACKET_TOPIC&&BigInt(x.logIndex)<BigInt(l.logIndex)).reduce((m,x)=>BigInt(x.logIndex)>m?BigInt(x.logIndex):m,-1n);
   const candidates=receipt.logs.filter(x=>lower(x.address)===p.sendLibrary&&lower(x.topics?.[0])===FEE_TOPIC&&BigInt(x.logIndex)>previous&&BigInt(x.logIndex)<BigInt(l.logIndex));
   if(candidates.length===1&&receipt2.logs.some(x=>sameLog(x,candidates[0])))item.feeObservation={state:"candidate_not_assignment",...feeDecode(candidates[0])};else item.feeObservation={state:"missing_or_ambiguous",candidates:candidates.length};
   try{item.destination=await destinationConfig(p,n.budget,this.env);if(item.destination.state==="read_only"&&item.finalizedConfirmations!==null)item.destination.observedConfirmationThresholdMet=BigInt(item.finalizedConfirmations)>=BigInt(item.destination.confirmations);}catch(e){item.destination={state:"read_error",error:String(e.message??e).slice(0,500)};}
   item.inspectedAt=new Date().toISOString();item.error=null;state="evidence_observed";
  }catch(e){item.error=String(e.message??e).slice(0,500);item.attempts=(item.attempts??0)+1;item.lastAttemptAt=new Date().toISOString();if(mode==="corroborate"){item.lastCorroborationAt=new Date().toISOString();state="primary_observed";}else if(item.attempts>=3)state="inspection_error";}
  this.sql.exec("UPDATE lz_packet SET state=?,data=? WHERE id=?",state,JSON.stringify(item),row.id);return true;
 }
 discovery(){
  const observations=[...this.sql.exec("SELECT chain,data FROM lz_chain_observation")].map(r=>JSON.parse(r.data));
  const scans=NETWORKS.map(n=>({name:n.name,chainId:n.chainId,endpoint:SCAN[n.chainId]?.endpoint??null,...this.scanState(n)}));
  const counts=[...this.sql.exec("SELECT chain,state,COUNT(*) AS count FROM lz_packet GROUP BY chain,state")];
  const formatPacket=r=>{const d=JSON.parse(r.data);return {id:r.id,chainId:r.chain,block:r.block_no,state:r.state,transactionHash:d.log.transactionHash,packet:d.packet??null,primaryReceiptObserved:d.primaryReceiptObserved??false,primaryReceiptProvider:d.primaryReceiptProvider??null,receiptCorroborated:d.receiptCorroborated??false,receiptProviders:d.receiptProviders??[],finalizedConfirmations:d.finalizedConfirmations??null,unsignedPlan:d.unsignedPlan??null,bridgeV1:bridgeV1Plan(d,this.env),feeObservation:d.feeObservation??null,destination:d.destination??null,error:d.error??null};};
  const recent=NETWORKS.flatMap(n=>[...this.sql.exec("SELECT id,chain,block_no,state,data FROM lz_packet WHERE chain=? ORDER BY block_no DESC LIMIT 10",n.chainId)].map(formatPacket));
  const inspected=NETWORKS.flatMap(n=>[...this.sql.exec("SELECT id,chain,block_no,state,data FROM lz_packet WHERE chain=? AND json_extract(data,'$.packet') IS NOT NULL ORDER BY block_no DESC LIMIT 10",n.chainId)].map(formatPacket));
  const settlement=[...this.sql.exec("SELECT data FROM lz_settlement")].map(r=>JSON.parse(r.data));
  return {version:VERSION,mode:"read_only_observation",assignmentActive:false,verificationActive:false,signingActive:false,submissionActive:false,observations,settlement,scans,counts,recent,inspected};
 }
 planning(){
 const observations=[...this.sql.exec("SELECT chain,data FROM lz_chain_observation")].map(r=>({chainId:r.chain,...JSON.parse(r.data)}));
 const settlement=[...this.sql.exec("SELECT data FROM lz_settlement")].map(r=>JSON.parse(r.data));
 const counts=[...this.sql.exec("SELECT chain,state,COUNT(*) AS count, SUM(COALESCE(json_extract(data,'$.primaryReceiptObserved'),0)) AS primaryCount, SUM(COALESCE(json_extract(data,'$.receiptCorroborated'),0)) AS corroboratedCount, SUM(CASE WHEN json_extract(data,'$.unsignedPlan') IS NULL THEN 0 ELSE 1 END) AS planCount FROM lz_packet GROUP BY chain,state")];
 const samples=NETWORKS.flatMap(n=>[...this.sql.exec("SELECT id,data FROM lz_packet WHERE chain=? AND json_extract(data,'$.unsignedPlan') IS NOT NULL ORDER BY (json_extract(data,'$.unsignedPlan.directCallGasEstimate') IS NOT NULL) DESC,(json_extract(data,'$.unsignedPlan.target') IS NOT NULL) DESC,block_no DESC LIMIT 1",n.chainId)].map(r=>{const d=JSON.parse(r.data);return {id:r.id,packet:d.packet,plan:d.unsignedPlan,bridgeV1:bridgeV1Plan(d,this.env),feeObservation:d.feeObservation,destination:d.destination};}));
 return {version:VERSION,mode:"unsigned_only",pollIntervalSeconds:60,privateRpcConfigured:[1,42161,8453,7333].map(chainId=>({chainId,configured:!!runtimeNetwork({chainId},this.env).privateRpc})),destinationReadOnlyEids:[30101,30110,30184],settlementRefresh:"one chain per cycle, oldest first",rpcBudgetPerCycle:{health:"existing up to 8",discovery:31,settlement:8},counts,settlement,gasPrices:observations.map(o=>({chainId:o.chainId,chain:o.chain,observedAt:o.observedAt,gasPriceWei:o.gasPriceWei??null})),samples,feeModel:{status:"unconfigured",source:"observed third-party DVN fees only",markupBps:null,priceFeed:null,fullExecuteGas:null,sourceDestinationConversion:null},contractIntegration:{reference:"CurveYieldDVNV1 + CurveYieldExecutorV1",source:"https://github.com/curveyield3/CurveYield-Chain/blob/main/contracts/src/CurveYieldLayerZeroWorkersV1.sol",required:["sendLibrary","receiveLibrary","remoteEid","verifier","owner","fee"],quorum:1,bridgeRequiredDVNs:4,bridgeConfigurationPresent:!!this.env.CURVEYIELD_LZ_DEPLOYMENTS_V1,curveYieldEndpointId:null,signingActive:false,submissionActive:false}};
 }
 async refresh(){
 await Promise.all(NETWORKS.map(async n=>{
 let data;const errors=[];
 for(const url of [n.rpc,n.fallbackRpc].filter(Boolean)){try{const [id,head]=await Promise.all([rpc(url,"eth_chainId"),rpc(url,"eth_blockNumber")]);const chainId=quantity(id);data={status:n.chainId===null?"identity_unconfigured":chainId===n.chainId?"reachable":"chain_id_mismatch",chainId,head:quantity(head),provider:new URL(url).hostname,error:null,previousErrors:errors};break;}catch(e){errors.push(new URL(url).hostname+": "+String(e.message??e).slice(0,220));}}
 if(!data)data={status:"rpc_error",error:errors.join("; ")};
 this.sql.exec("INSERT INTO network_health(name,observed_at,data) VALUES(?,?,?) ON CONFLICT(name) DO UPDATE SET observed_at=excluded.observed_at,data=excluded.data",n.name,new Date().toISOString(),JSON.stringify(data));
 }));
 }
 async fetch(request){const p=new URL(request.url).pathname;if(p==="/status"&&request.method==="GET")return json(await this.status());if(p==="/discovery"&&request.method==="GET")return json(this.discovery());if(p==="/planning"&&request.method==="GET")return json(this.planning());return json({error:"Not found"},404);}
}
const HTML=`<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>CurveYield DVN</title><style>body{font:16px system-ui;background:#0c1420;color:#e8eef5;margin:0}main{max-width:920px;margin:48px auto;padding:24px}h1{font-size:36px;margin:0 0 8px}p{color:#9faec0;line-height:1.6}.panel{padding:20px;border:1px solid #2a394a;background:#142031;border-radius:12px;margin:16px 0}table{width:100%;border-collapse:collapse}th,td{text-align:left;padding:12px 8px;border-bottom:1px solid #2a394a;overflow-wrap:anywhere}th{font-size:13px;color:#9faec0}a{color:#72ddc2}.tag{color:#f2c677;font-size:13px}@media(max-width:600px){main{margin:12px auto;padding:14px}td,th{font-size:12px;padding:8px 4px}}</style><main><div class="tag">INFRASTRUCTURE · VERSION 1.0.15</div><h1>CurveYield DVN</h1><p>Independent LayerZero V2 verifier infrastructure. No live verification, signing or transaction submission is enabled.</p><div class="panel"><h2>Network connectivity</h2><table><thead><tr><th>Network</th><th>Chain ID</th><th>Head</th><th>Status</th></tr></thead><tbody id="rows"></tbody></table><p id="status" role="status">Loading persisted observations…</p></div><div class="panel"><h2>Deployment state</h2><p>One Worker · SQLite Durable Object · One planned signer · Official CurveYield onboarding deferred.</p><a href="/api/status">Status API</a> · <a href="/api/discovery">Packet discovery, finality and fee observations</a> · <a href="/api/planning">Unsigned plans and settlement</a></div></main><script>async function refresh(){try{const r=await fetch('/api/status');if(!r.ok)throw Error('HTTP '+r.status);const s=await r.json();const rows=document.getElementById('rows');rows.replaceChildren();for(const n of s.networks){const tr=document.createElement('tr');for(const value of [n.name,n.health?.chainId??n.expectedChainId??'Not configured',n.health?.head??'—',n.health?.status??'Awaiting observation']){const td=document.createElement('td');td.textContent=value;tr.append(td)}rows.append(tr)}document.getElementById('status').textContent='Read-only infrastructure status. RPC reachability is not message verification.'}catch(e){document.getElementById('status').textContent='Status unavailable: '+e.message}}refresh();setInterval(refresh,30000)</script></html>`;
function state(env){return env.DVN_STATE.get(env.DVN_STATE.idFromName("primary"));}
export default {
 async fetch(request,env){const p=new URL(request.url).pathname;if(request.method!=="GET")return json({error:"Method not allowed"},405);if(p==="/")return new Response(HTML,{headers:{"content-type":"text/html; charset=utf-8","cache-control":"no-store","x-content-type-options":"nosniff","content-security-policy":"default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'"}});if(p==="/api/status")return state(env).fetch("https://internal/status");if(p==="/api/discovery")return state(env).fetch("https://internal/discovery");if(p==="/api/planning")return state(env).fetch("https://internal/planning");return json({error:"Not found"},404);}
};
