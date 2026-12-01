// CurveYield Scan indexing foundation v3. Native Cloudflare SQLite index.
// The upstream Blockscout frontend and its API adapter are separate, unfinished work.
const RPC="https://rpc.curveyield.org/";
const CHAIN="0x1ca5";
const json=(value,status=200)=>Response.json(value,{status,headers:{"cache-control":"no-store"}});
const num=x=>Number(BigInt(x));
const hex=n=>"0x"+n.toString(16);
async function batch(calls){
  const payload=calls.map(([method,params],id)=>({jsonrpc:"2.0",id,method,params}));
  const response=await fetch(RPC,{method:"POST",headers:{"content-type":"application/json"},body:JSON.stringify(payload),signal:AbortSignal.timeout(20000)});
  if(!response.ok)throw Error("Chain RPC HTTP "+response.status);
  const out=await response.json();
  if(!Array.isArray(out))throw Error("Invalid RPC batch response");
  return payload.map(q=>{const a=out.find(x=>x.id===q.id);if(!a||a.error||!Object.hasOwn(a,"result"))throw Error(q.method+" failed: "+(a?.error?.code??"missing result"));return a.result;});
}
async function rpc(method,params=[]){return (await batch([[method,params]]))[0];}
export class ScanIndex{
  constructor(ctx,env){
    this.ctx=ctx;this.sql=ctx.storage.sql;
    this.sql.exec("CREATE TABLE IF NOT EXISTS blocks (height INTEGER PRIMARY KEY, hash TEXT UNIQUE NOT NULL, parent TEXT NOT NULL, timestamp INTEGER NOT NULL, raw TEXT NOT NULL)");
    this.sql.exec("CREATE TABLE IF NOT EXISTS transactions (hash TEXT PRIMARY KEY, height INTEGER NOT NULL, position INTEGER NOT NULL, sender TEXT, recipient TEXT, created TEXT, raw TEXT NOT NULL, receipt TEXT NOT NULL)");
    this.sql.exec("CREATE INDEX IF NOT EXISTS tx_height ON transactions(height,position)");
    this.sql.exec("CREATE INDEX IF NOT EXISTS tx_sender ON transactions(sender,height)");
    this.sql.exec("CREATE INDEX IF NOT EXISTS tx_recipient ON transactions(recipient,height)");
    this.sql.exec("CREATE TABLE IF NOT EXISTS metadata (key TEXT PRIMARY KEY, value TEXT NOT NULL)");
    ctx.blockConcurrencyWhile(async()=>{if(await ctx.storage.getAlarm()===null)await ctx.storage.setAlarm(Date.now()+1000);});
  }
  one(q,...p){return this.sql.exec(q,...p).toArray()[0];}
  set(k,v){this.sql.exec("INSERT INTO metadata VALUES (?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value",k,String(v));}
  meta(k){return this.one("SELECT value FROM metadata WHERE key=?",k)?.value??null;}
  tip(){return this.one("SELECT height,hash FROM blocks ORDER BY height DESC LIMIT 1");}
  async index(){
    if(this.running)return;
    this.running=true;
    this.lastAttempt=new Date().toISOString();
    let requests=0;
    const request=async calls=>{if(++requests>45)throw Error("Index RPC budget exhausted");return batch(calls);};
    const read=async(method,params)=>(await request([[method,params]]))[0];
    try{
      // One batch on idle: verify chain ID and latest block hash, not merely height.
      const [chain,latest]=await request([["eth_chainId",[]],["eth_getBlockByNumber",["latest",false]]]);
      if(chain!==CHAIN)throw Error("Unexpected chain ID");
      if(!latest?.hash||!latest.number)throw Error("Invalid latest block response");
      const head=num(latest.number);let tip=this.tip();
      this.rpcHead=head;
      const idle=tip?.height===head&&tip.hash===latest.hash;
      if(!idle){
        this.set("last_attempt",this.lastAttempt);
        this.set("rpc_head",head);
        // Reconcile before extending; keep the existing bounded rollback and atomic deletes.
        let matched=false;
        for(let i=0;tip&&i<8;i++){
          const live=tip.height===head?latest:tip.height<head?await read("eth_getBlockByNumber",[hex(tip.height),false]):null;
          if(live?.hash===tip.hash){matched=true;break;}
          if(tip.height===0)throw Error("Genesis mismatch");
          this.ctx.storage.transactionSync(()=>{this.sql.exec("DELETE FROM transactions WHERE height=?",tip.height);this.sql.exec("DELETE FROM blocks WHERE height=?",tip.height);});
          tip=this.tip();
        }
        if(tip&&!matched){
          const confirmed=tip.height===head?latest:tip.height<head?await read("eth_getBlockByNumber",[hex(tip.height),false]):null;
          if(confirmed?.hash!==tip.hash)throw Error("Canonical rollback continuing on next schedule");
        }
        const start=(tip?.height??-1)+1,end=Math.min(head,start+29);
        // Batch requests for small groups to stay below the free-tier fetch budget.
        for(let height=start;height<=end&&requests<43;){
          const heights=Array.from({length:Math.min(5,end-height+1)},(_,i)=>height+i);
          const blocks=await request(heights.map(h=>["eth_getBlockByNumber",[hex(h),true]]));
          let parent=tip?.hash;
          for(let i=0;i<blocks.length;i++){
            const block=blocks[i];
            if(!block||num(block.number)!==heights[i]||!Array.isArray(block.transactions))throw Error("Invalid block response");
            if(parent&&block.parentHash!==parent)throw Error("Chain changed during indexing");
            parent=block.hash;
          }
          // Choose the largest prefix that fits the remaining receipt/verification requests.
          let count=0,total=0;
          for(const block of blocks){
            const n=total+block.transactions.length;
            if(requests+Math.ceil(n/20)+1>45)break;
            total=n;count++;
          }
          if(!count){
            if(height===start)throw Error("Single block exceeds receipt fetch budget");
            break;
          }
          const selected=blocks.slice(0,count),txs=selected.flatMap(b=>b.transactions),receipts=[];
          for(let i=0;i<txs.length;i+=20)receipts.push(...await request(txs.slice(i,i+20).map(t=>["eth_getTransactionReceipt",[t.hash]])));
          const verified=await request(selected.map(b=>["eth_getBlockByNumber",[b.number,false]]));
          let offset=0;
          for(let j=0;j<selected.length;j++){
            const block=selected[j],bt=block.transactions,br=receipts.slice(offset,offset+bt.length),h=height+j;
            if(verified[j]?.hash!==block.hash)throw Error("Block changed during indexing");
            for(let i=0;i<bt.length;i++)if(!br[i]||br[i].transactionHash!==bt[i].hash||br[i].blockHash!==block.hash)throw Error("Receipt mismatch");
            this.ctx.storage.transactionSync(()=>{
              this.sql.exec("INSERT INTO blocks VALUES (?,?,?,?,?)",h,block.hash,block.parentHash,num(block.timestamp),JSON.stringify({...block,transactions:bt.map(t=>t.hash)}));
              for(let i=0;i<bt.length;i++){
                const t=bt[i],r=br[i];
                this.sql.exec("INSERT INTO transactions VALUES (?,?,?,?,?,?,?,?)",t.hash,h,i,t.from?.toLowerCase()??null,t.to?.toLowerCase()??null,r.contractAddress?.toLowerCase()??null,JSON.stringify(t),JSON.stringify(r));
              }
            });
            tip={height:h,hash:block.hash};offset+=bt.length;
          }
          height+=count;
        }
      }
      this.lastSuccess=new Date().toISOString();
      this.lastError="";
      // Persist progress/recovery and a sparse hourly idle heartbeat; otherwise no SQLite metadata writes.
      const saved=this.meta("last_success"),hadError=!!this.meta("last_error");
      if(!idle||hadError||!saved||Date.now()-Date.parse(saved)>=3600000){
        if(idle){this.set("last_attempt",this.lastAttempt);if(this.meta("rpc_head")!==String(head))this.set("rpc_head",head);}
        this.set("last_success",this.lastSuccess);
        if(hadError)this.set("last_error","");
      }
    }catch(e){
      this.lastError=String(e.message??e).slice(0,200);
      this.set("last_attempt",this.lastAttempt);
      if(this.meta("last_error")!==this.lastError)this.set("last_error",this.lastError);
      throw e;
    }
    finally{this.running=false;}
  }
  async alarm(){
    await this.ctx.storage.setAlarm(Date.now()+60000);
    await this.index();
  }
  async fetch(request){
    const u=new URL(request.url),p=u.pathname;
    if(request.method!=="GET")return json({error:"Method not allowed"},405);
    if(p==="/"||p==="/health"){
      const tip=this.tip(),head=this.rpcHead??this.meta("rpc_head");
      return json({service:"CurveYield Scan",stage:"indexing foundation; Blockscout frontend not deployed",chain_id:7333,native_currency:"CYD",indexed_height:tip?.height??null,indexed_hash:tip?.hash??null,rpc_head:head===null?null:Number(head),last_attempt:this.lastAttempt??this.meta("last_attempt"),last_success:this.lastSuccess??this.meta("last_success"),last_error:(this.lastError??this.meta("last_error"))||null,last_persisted_success:this.meta("last_success"),schedule:"durable alarm every minute",max_blocks_per_cycle:30,index_version:3,blocks:this.one("SELECT COUNT(*) AS n FROM blocks").n,transactions:this.one("SELECT COUNT(*) AS n FROM transactions").n});
    }
    const limit=Math.min(50,Math.max(1,Number(u.searchParams.get("limit"))||20));
    const before=Number(u.searchParams.get("before")??Number.MAX_SAFE_INTEGER);
    if(!Number.isSafeInteger(before)||before<0)return json({error:"Invalid before"},400);
    if(p==="/api/index/blocks")return json({items:this.sql.exec("SELECT raw FROM blocks WHERE height<? ORDER BY height DESC LIMIT ?",before,limit).toArray().map(r=>JSON.parse(r.raw))});
    if(p==="/api/index/transactions")return json({items:this.sql.exec("SELECT raw,receipt FROM transactions WHERE height<? ORDER BY height DESC,position DESC LIMIT ?",before,limit).toArray().map(r=>({transaction:JSON.parse(r.raw),receipt:JSON.parse(r.receipt)}))});
    const b=p.match(/^\/api\/index\/blocks\/([0-9]{1,12})$/);
    if(b){const row=this.one("SELECT raw FROM blocks WHERE height=?",Number(b[1]));return row?json(JSON.parse(row.raw)):json({error:"Block not indexed"},404);}
    const t=p.match(/^\/api\/index\/transactions\/(0x[0-9a-fA-F]{64})$/);
    if(t){const row=this.one("SELECT raw,receipt FROM transactions WHERE hash=?",t[1].toLowerCase());return row?json({transaction:JSON.parse(row.raw),receipt:JSON.parse(row.receipt)}):json({error:"Transaction not indexed"},404);}
    return json({error:"Not found"},404);
  }
}
function index(env){return env.SCAN_INDEX.get(env.SCAN_INDEX.idFromName("curveyield-mainnet-7333"));}
export default{
  async fetch(request,env){
    const u=new URL(request.url);
    if(request.method!=="GET"||u.pathname.startsWith("/internal/"))return json({error:"Not found"},404);
    return index(env).fetch(request);
  }
};