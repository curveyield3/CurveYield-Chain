// CurveYield public L3 RPC adapter v3. No signer, durable storage or scheduled work.
// Until a verified origin is configured, the endpoint deliberately reports unavailable.
const VERSION = "3";
// Best-effort isolate-local scalar caches; no request-scoped I/O is shared.
const originStates = new Map();
const HEALTH_TTL = 15000;
const READ_TTL = new Map([["eth_chainId",15000],["net_version",15000],["eth_blockNumber",250],["eth_gasPrice",1000]]);
const TRANSIENT = new Set([429,502,503,504]);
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
  const raw = (hostname==="rpc.curveyield.org" || hostname==="rpc.curveyield.com") ? env.MAINNET_ORIGIN : env.TESTNET_ORIGIN;
  if (!raw) return null;
  try {
    const c=JSON.parse(raw), u=new URL(c.url);
    if((hostname==="rpc.curveyield.org" || hostname==="rpc.curveyield.com") && !Object.hasOwn(c,"accessClientSecret"))
      c.accessClientSecret=env.MAINNET_ACCESS_CLIENT_SECRET;
    if(u.protocol!=="https:" || u.username || u.password || u.hash ||
       ["rpc.curveyield.org","rpc.curveyield.com","testnet-rpc.curveyield.org"].includes(u.hostname) ||
       !/^0x[1-9a-f][0-9a-f]*$/i.test(c.chainId) ||
       typeof c.accessClientId!=="string" || !c.accessClientId ||
       typeof c.accessClientSecret!=="string" || !c.accessClientSecret) return null;
    const slot=(hostname==="rpc.curveyield.org" || hostname==="rpc.curveyield.com")?"mainnet":"testnet";
    const key=JSON.stringify([c.url,c.chainId,c.accessClientId,c.accessClientSecret]);
    let state=originStates.get(slot);
    if(!state || state.key!==key) {
      state={key,healthyUntil:0,reads:new Map()};
      originStates.set(slot,state);
    }
    c.state=state;
    return c;
  } catch { return null; }
}
async function upstream(c,payload,deadline=Infinity) {
  const timeout=Math.min(12000,deadline-Date.now());
  if(timeout<=0) throw Error("origin deadline exceeded");
  let r;
  try {
    r=await fetch(c.url,{
      method:"POST",redirect:"manual",signal:AbortSignal.timeout(timeout),
      headers:{"content-type":"application/json","CF-Access-Client-Id":c.accessClientId,
        "CF-Access-Client-Secret":c.accessClientSecret},
      body:JSON.stringify(payload)
    });
  } catch {
    throw Object.assign(Error("origin transport unavailable"),{retryable:true,delay:0});
  }
  if(!r.ok) {
    const retryAfter=r.headers.get("retry-after");
    const seconds=retryAfter===null?0:Number(retryAfter);
    const delay=retryAfter===null?0:Number.isFinite(seconds)?Math.max(0,seconds*1000):Math.max(0,Date.parse(retryAfter)-Date.now());
    const retryable=TRANSIENT.has(r.status);
    await r.body?.cancel();
    throw Object.assign(Error("origin unavailable"),{retryable,delay:Number.isFinite(delay)?delay:0});
  }
  try { return await r.json(); }
  catch { throw Error("invalid origin response"); }
}
function invalidate(c) {
  if(c) { c.state.healthyUntil=0; c.state.reads.clear(); }
}
async function retryDelay(e,attempt,deadline) {
  if(!e.retryable || attempt>=2 || e.delay>2000) return false;
  const delay=Math.max(e.delay,250*2**attempt)+Math.floor(Math.random()*100);
  if(Date.now()+delay>=deadline) return false;
  await new Promise(resolve=>setTimeout(resolve,delay));
  return true;
}
async function ready(c,force,deadline) {
  if(!c) return false;
  if(!force && c.state.healthyUntil>Date.now()) return true;
  try {
    const r=await upstream(c,{jsonrpc:"2.0",id:"cy-chain-check",method:"eth_chainId",params:[]},deadline);
    const ok=r?.jsonrpc==="2.0" && r.id==="cy-chain-check" && typeof r.result==="string" &&
      /^0x[0-9a-f]+$/i.test(r.result) && BigInt(r.result)===BigInt(c.chainId);
    if(ok) { c.state.healthyUntil=Date.now()+HEALTH_TTL; cacheRead(c,"eth_chainId",r.result); }
    else invalidate(c);
    return ok;
  } catch(e) { invalidate(c); throw e; }
}
async function readyWithRetry(c,force,deadline) {
  for(let attempt=0;;attempt++) {
    try { return await ready(c,force,deadline); }
    catch(e) { if(!await retryDelay(e,attempt,deadline)) return false; }
  }
}
async function forwardRead(c,payload,deadline) {
  for(let attempt=0;;attempt++) {
    try { return await upstream(c,payload,deadline); }
    catch(e) {
      invalidate(c);
      if(!await retryDelay(e,attempt,deadline) || !await readyWithRetry(c,true,deadline)) throw e;
    }
  }
}
function readKey(r) {
  return READ_TTL.has(r.method) && (r.params===undefined || r.params.length===0)?r.method:null;
}
function cacheRead(c,key,result) {
  if(!key || typeof result!=="string") return;
  if(key==="net_version"? !/^\d+$/.test(result): !/^0x[0-9a-f]+$/i.test(result)) return;
  if(key==="eth_chainId" && BigInt(result)!==BigInt(c.chainId)) { invalidate(c); return; }
  if(key==="net_version" && BigInt(result)!==BigInt(c.chainId)) return;
  c.state.reads.set(key,{result,until:Date.now()+READ_TTL.get(key)});
}
function valid(r) {
  return r && typeof r==="object" && !Array.isArray(r) && r.jsonrpc==="2.0" &&
    typeof r.method==="string" && (r.params===undefined || Array.isArray(r.params)) &&
    (r.id===undefined || r.id===null || typeof r.id==="string" || typeof r.id==="number");
}

async function traceTransaction(c,hash){
  if(!await readyWithRetry(c,false,Date.now()+12000))return json({status:"unavailable",error:"CurveYield node unavailable"},503);
  try{
    const receipt=await upstream(c,{jsonrpc:"2.0",id:1,method:"eth_getTransactionReceipt",params:[hash]});
    const row=receipt?.result;
    if(!row?.blockHash||row.transactionHash?.toLowerCase()!==hash)return json({status:"not_found",error:"Confirmed transaction receipt unavailable"},404);
    const key=new Request("https://rpc.curveyield.org/trace-cache/"+hash+"/"+row.blockHash);
    const cached=await caches.default.match(key);
    if(cached)return json(await cached.json());
    const response=await fetch(c.url,{method:"POST",redirect:"manual",signal:AbortSignal.timeout(10000),headers:{"content-type":"application/json","CF-Access-Client-Id":c.accessClientId,"CF-Access-Client-Secret":c.accessClientSecret},body:JSON.stringify({jsonrpc:"2.0",id:2,method:"debug_traceTransaction",params:[hash,{tracer:"callTracer",timeout:"5s",reexec:0}]})});
    if(!response.ok){await response.body?.cancel();return json({status:"unavailable",error:"Trace origin unavailable"},503);}
    const reader=response.body.getReader(),parts=[];let size=0;
    for(;;){const {done,value}=await reader.read();if(done)break;size+=value.length;if(size>1048576){await reader.cancel();return json({status:"unavailable",error:"Trace exceeds response size limit"},413);}parts.push(value);}
    const bytes=new Uint8Array(size);let pos=0;for(const p of parts){bytes.set(p,pos);pos+=p.length;}
    const reply=JSON.parse(new TextDecoder().decode(bytes));
    if(reply?.error){const msg=String(reply.error.message??"");return json({status:"unavailable",error:reply.error.code===-32601||/not available|does not exist/i.test(msg)?"Nitro trace namespace is not active or historical state is unavailable":/missing trie|historical state|reexec/i.test(msg)?"Historical execution state unavailable":"Node could not complete bounded call trace"},503);}
    if(reply?.id!==2||!reply.result||typeof reply.result!=="object")return json({status:"unavailable",error:"Trace result unavailable"},503);
    const latest=await upstream(c,{jsonrpc:"2.0",id:3,method:"eth_getTransactionReceipt",params:[hash]});
    if(latest?.result?.blockHash!==row.blockHash)return json({status:"unavailable",error:"Transaction block changed during trace"},503);
    const result={status:"available",transactionHash:hash,blockHash:row.blockHash,trace:reply.result};
    try{await caches.default.put(key,new Response(JSON.stringify(result),{headers:{"content-type":"application/json","cache-control":"public,max-age=3600"}}));}catch{}
    return json(result);
  }catch{return json({status:"unavailable",error:"Bounded transaction trace unavailable"},503);}
}

export default {
  async fetch(request,env) {
    const u=new URL(request.url);
    const c=config(env,u.hostname);
    if(request.method==="OPTIONS") return new Response(null,{status:204,headers});
    if(request.method==="GET" && (u.pathname==="/" || u.pathname==="/health")) {
      const online=await readyWithRetry(c,true,Date.now()+12000);
      return json({service:"curveyield-l3-rpc",version:VERSION,network:(u.hostname==="rpc.curveyield.org" || u.hostname==="rpc.curveyield.com")?"mainnet":"testnet",
        status:online?"ready":"unavailable",chainId:online?c.chainId:null},online?200:503);
    }
    const trace=u.pathname.match(/^\/trace\/(0x[0-9a-fA-F]{64})$/);
    if(request.method==="GET"&&trace&&["rpc.curveyield.org","rpc.curveyield.com"].includes(u.hostname))return traceTransaction(c,trace[1].toLowerCase());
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
      const readOnly=forward.every(({r})=>r.method!=="eth_sendRawTransaction");
      const deadline=Date.now()+12000;
      if(!await readyWithRetry(c,!readOnly,deadline)) {
        for(const {i,r} of forward) if("id" in r) answers[i]=error(r.id,-32002,"L3 node unavailable");
        const out=answers.filter(x=>x!==undefined);
        return out.length?json(batch?out:out[0],503):new Response(null,{status:204,headers});
      }
      // Never replay a batch containing a write. Cache and coalesce only safe scalar reads.
      const payload=[], aliases=new Map(), duplicates=new Map();
      for(const {i,r} of forward) {
        const key=readOnly?readKey(r):null;
        const cached=key?c.state.reads.get(key):null;
        if(cached && cached.until>Date.now()) {
          if("id" in r) answers[i]={jsonrpc:"2.0",id:r.id,result:cached.result};
          continue;
        }
        if(key && duplicates.has(key)) { aliases.set(i,duplicates.get(key)); continue; }
        if(key) duplicates.set(key,i);
        payload.push({jsonrpc:"2.0",id:i,method:r.method,params:r.params??[]});
      }
      try {
        if(!readOnly) invalidate(c);
        const result=payload.length?await (readOnly?forwardRead(c,batch?payload:payload[0],deadline):upstream(c,batch?payload:payload[0])):[];
        if(!readOnly) invalidate(c);
        const responses=new Map();
        for(const x of Array.isArray(result)?result:[result])
          if(x?.jsonrpc==="2.0" && !responses.has(x.id)) responses.set(x.id,x);
        for(const {i,r} of forward) {
          if(answers[i]!==undefined) continue;
          const answer=responses.get(aliases.get(i)??i);
          if(readOnly && answer && Object.hasOwn(answer,"result")) cacheRead(c,readKey(r),answer.result);
          if(!("id" in r)) continue;
          if(answer && Object.hasOwn(answer,"result")) answers[i]={jsonrpc:"2.0",id:r.id,result:answer.result};
          else if(answer?.error && Number.isInteger(answer.error.code)) {
            // Preserve useful JSON-RPC diagnostics without exposing origin credentials or URLs.
            const e=answer.error;
            let message=typeof e.message==="string" && e.message ? e.message : "Origin RPC error";
            for(const secret of [c.accessClientSecret,c.accessClientId,c.url,new URL(c.url).hostname]) {
              if(secret) message=message.split(secret).join("[redacted]");
            }
            message=message.replace(/\b(?:https?|wss?):\/\/[^\s"'<>]+/gi,"[redacted URL]");
            const reply=error(r.id,e.code,message);
            // Standard EVM revert bytes are public execution diagnostics; omit arbitrary upstream objects.
            if(typeof e.data==="string" && /^0x(?:[0-9a-f]{2})*$/i.test(e.data))
              reply.error.data=e.data;
            answers[i]=reply;
          } else answers[i]=error(r.id,-32002,"Origin response unavailable; transaction status may be unknown");
        }
      } catch {
        invalidate(c);
        for(const {i,r} of forward) if("id" in r) answers[i]=error(r.id,-32002,"Origin response unavailable; transaction status may be unknown");
        const out=answers.filter(x=>x!==undefined);
        return out.length?json(batch?out:out[0],503):new Response(null,{status:204,headers});
      }
    }
    const out=answers.filter(x=>x!==undefined);
    return out.length?json(batch?out:out[0]):new Response(null,{status:204,headers});
  }
};
