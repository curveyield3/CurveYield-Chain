// CurveYield public L3 RPC adapter v1. No signer, storage, cache or scheduled work.
// Until a verified origin is configured, the endpoint deliberately reports unavailable.
const VERSION = "1";
const METHODS = new Set([
  "web3_clientVersion","net_version","net_listening","net_peerCount",
  "eth_chainId","eth_blockNumber","eth_syncing","eth_gasPrice","eth_maxPriorityFeePerGas",
  "eth_feeHistory","eth_getBalance","eth_getCode","eth_getStorageAt","eth_getProof",
  "eth_getTransactionCount","eth_getBlockByNumber","eth_getBlockByHash",
  "eth_getBlockTransactionCountByNumber","eth_getBlockTransactionCountByHash",
  "eth_getTransactionByHash","eth_getTransactionByBlockNumberAndIndex",
  "eth_getTransactionByBlockHashAndIndex","eth_getTransactionReceipt","eth_getBlockReceipts",
  "eth_getLogs","eth_call","eth_estimateGas","eth_createAccessList","eth_sendRawTransaction"
]);
const headers = {
  "content-type":"application/json; charset=utf-8",
  "cache-control":"no-store",
  "access-control-allow-origin":"*",
  "access-control-allow-methods":"GET, POST, OPTIONS",
  "access-control-allow-headers":"content-type"
};
const json = (value,status=200) => new Response(JSON.stringify(value),{status,headers});
const error = (id,code,message) => ({jsonrpc:"2.0",id:id??null,error:{code,message}});
function config(env,hostname) {
  const raw = hostname==="rpc.curveyield.org" ? env.MAINNET_ORIGIN : env.TESTNET_ORIGIN;
  if (!raw) return null;
  try {
    const c=JSON.parse(raw), u=new URL(c.url);
    if(hostname==="rpc.curveyield.org" && !Object.hasOwn(c,"accessClientSecret"))
      c.accessClientSecret=env.MAINNET_ACCESS_CLIENT_SECRET;
    if(u.protocol!=="https:" || u.username || u.password || u.hash ||
       ["rpc.curveyield.org","testnet-rpc.curveyield.org"].includes(u.hostname) ||
       !/^0x[1-9a-f][0-9a-f]*$/i.test(c.chainId) ||
       typeof c.accessClientId!=="string" || !c.accessClientId ||
       typeof c.accessClientSecret!=="string" || !c.accessClientSecret) return null;
    return c;
  } catch { return null; }
}
async function upstream(c,payload) {
  const r=await fetch(c.url,{
    method:"POST",redirect:"manual",signal:AbortSignal.timeout(12000),
    headers:{"content-type":"application/json","CF-Access-Client-Id":c.accessClientId,
      "CF-Access-Client-Secret":c.accessClientSecret},
    body:JSON.stringify(payload)
  });
  if(!r.ok) { await r.body?.cancel(); throw Error("origin unavailable"); }
  return await r.json();
}
async function ready(c) {
  if(!c) return false;
  try {
    const r=await upstream(c,{jsonrpc:"2.0",id:"cy-chain-check",method:"eth_chainId",params:[]});
    return r?.jsonrpc==="2.0" && r.id==="cy-chain-check" && typeof r.result==="string" &&
      /^0x[0-9a-f]+$/i.test(r.result) && BigInt(r.result)===BigInt(c.chainId);
  } catch { return false; }
}
function valid(r) {
  return r && typeof r==="object" && !Array.isArray(r) && r.jsonrpc==="2.0" &&
    typeof r.method==="string" && (r.params===undefined || Array.isArray(r.params)) &&
    (r.id===undefined || r.id===null || typeof r.id==="string" || typeof r.id==="number");
}
export default {
  async fetch(request,env) {
    const u=new URL(request.url);
    const c=config(env,u.hostname);
    if(request.method==="OPTIONS") return new Response(null,{status:204,headers});
    if(request.method==="GET" && (u.pathname==="/" || u.pathname==="/health")) {
      const online=await ready(c);
      return json({service:"curveyield-l3-rpc",version:VERSION,network:u.hostname==="rpc.curveyield.org"?"mainnet":"testnet",
        status:online?"ready":"unavailable",chainId:online?c.chainId:null},online?200:503);
    }
    if(u.pathname!=="/") return json({error:"not found"},404);
    if(request.method!=="POST") return json({error:"method not allowed"},405);
    // Bound input memory. No client headers, cookies or arbitrary URLs forwarded.
    let body;
    try {
      const reader=request.body?.getReader();
      if(!reader) throw Error("empty body");
      const chunks=[]; let size=0;
      for (;;) {
        const {done,value}=await reader.read();
        if(done) break;
        size+=value.byteLength;
        if(size>1048576) { await reader.cancel(); return json(error(null,-32600,"Request too large"),413); }
        chunks.push(value);
      }
      const bytes=new Uint8Array(size); let offset=0;
      for(const chunk of chunks) { bytes.set(chunk,offset); offset+=chunk.byteLength; }
      body=JSON.parse(new TextDecoder().decode(bytes));
    } catch { return json(error(null,-32700,"Parse error"),400); }
    const batch=Array.isArray(body);
    const requests=batch?body:[body];
    if(!requests.length) return json(error(null,-32600,"Invalid Request"),400);
    const answers=new Array(requests.length);
    const forward=[];
    for(let i=0;i<requests.length;i++) {
      const r=requests[i];
      if(!valid(r)) { answers[i]=error(null,-32600,"Invalid Request"); continue; }
      if(!METHODS.has(r.method)) {
        if("id" in r) answers[i]=error(r.id,-32601,"Method not found");
        continue;
      }
      forward.push({i,r});
    }
    if(forward.length) {
      if(!await ready(c)) {
        for(const {i,r} of forward) if("id" in r) answers[i]=error(r.id,-32002,"L3 node unavailable");
        const out=answers.filter(x=>x!==undefined);
        return out.length?json(batch?out:out[0],503):new Response(null,{status:204,headers});
      }
      // Single upstream submission; no automatic write retry or invented success.
      // Unique internal IDs prevent collisions in client batches.
      const payload=forward.map(({i,r})=>({jsonrpc:"2.0",id:i,method:r.method,params:r.params??[]}));
      try {
        const result=await upstream(c,batch?payload:payload[0]);
        const responses=Array.isArray(result)?result:[result];
        for(const {i,r} of forward) {
          if(!("id" in r)) continue;
          const answer=responses.find(x=>x?.jsonrpc==="2.0" && x.id===i);
          if(answer && Object.hasOwn(answer,"result")) answers[i]={jsonrpc:"2.0",id:r.id,result:answer.result};
          else if(answer?.error && Number.isInteger(answer.error.code)) {
            // Origin errors may include private endpoint details; do not expose them.
            answers[i]=error(r.id,answer.error.code,"Origin RPC error");
          } else answers[i]=error(r.id,-32002,"Origin response unavailable; transaction status may be unknown");
        }
      } catch {
        for(const {i,r} of forward) if("id" in r) answers[i]=error(r.id,-32002,"Origin response unavailable; transaction status may be unknown");
        const out=answers.filter(x=>x!==undefined);
        return out.length?json(batch?out:out[0],503):new Response(null,{status:204,headers});
      }
    }
    const out=answers.filter(x=>x!==undefined);
    return out.length?json(batch?out:out[0]):new Response(null,{status:204,headers});
  }
};
