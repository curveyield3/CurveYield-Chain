
const FZ_KEY='freezer-deployment-orbit-v7',FZ_CYD='0xcd01ee483a91177dfd70e4feea4f9dfe150f3078',FZ_ENDPOINT='0x1a44076050125825900e736c501f859c50fe728c';
async function freezerArtifacts(){
 const r=await fetch('https://raw.githubusercontent.com/curveyield3/CurveYield-Chain/5e667caaa0c62431afd04cdcbd35ba3306f3de65/contracts/deployment/freezer-artifacts-v1.b64');
 demand(r.ok,'Freezer artifact bundle unavailable');
 const gz=Uint8Array.from(atob(await r.text()),x=>x.charCodeAt(0));
 const contents=await new Response(new Blob([gz]).stream().pipeThrough(new DecompressionStream('gzip'))).text();
 demand(await sha256Text(contents)==='0x42e3a007774ffaafdfd71cc0d339397f6d70f84b82ad3669ca69f1b9a80050a2','Freezer artifact checksum mismatch');
 return JSON.parse(contents);
}
const fzRead=(env,chain,to,sig,args=[])=>jobRPC(env,'eth_call',[{to,data:callData(sig,args)},'latest'],chain);
const fzEvent=s=>toHex(keccak(enc.encode(s)));
function freezerView(j,extra={}){
 return j?{id:j.id,phase:j.phase,cursor:j.cursor,status:j.status,config:j.config,addresses:j.addresses,receipts:j.receipts,pending:j.pending?{id:j.pending.id,chain:j.pending.chain,hash:j.pending.hash||null,nonce:j.pending.nonce}:null,...extra}:{phase:'ready',cursor:0,status:'Enter verified vault addresses and start deployment.',...extra};
}
async function freezerVault(env,chain,vault,asset){
 demand(vault!==SAFE_ZERO&&await jobRPC(env,'eth_getCode',[vault,'latest'],chain)!=='0x','Missing '+chain+' wCYDx vault');
 demand(abiDecode(['address'],await fzRead(env,chain,vault,'asset()'))[0]===asset,'Wrong '+chain+' vault underlying');
 demand(BigInt(await fzRead(env,chain,vault,'decimals()'))===18n,'Wrong vault decimals');
 demand(BigInt(await fzRead(env,chain,vault,'convertToAssets(uint256)',['0']))===0n,'Vault conversion unavailable');
}
const fzMatch=(tx,t)=>tx&&lower(tx.from)===lower(t.from)&&lower(tx.to)===lower(t.to)&&lower(tx.input)===lower(t.data)&&BigInt(tx.value)===0n&&BigInt(tx.nonce)===BigInt(t.nonce);
async function freezerStep(storage,p,env,job,safe,dex,market){
 let j=await storage.get(FZ_KEY);
 if(p.command==='freezer-status')return json(freezerView(j));
 const save=async(extra={})=>{await storage.put(FZ_KEY,j);return json(freezerView(j,extra));};
 if(!j){
  const parentVault=ensureAddress(p.config.parentVault),childVault=ensureAddress(p.config.childVault);
  await freezerVault(env,'arbitrum',parentVault,FZ_CYD);
  if(childVault!==SAFE_ZERO)await freezerVault(env,'curveyield',childVault,DEX_WCYD);
  demand(BigInt(await jobRPC(env,'eth_chainId',[],'arbitrum'))===42161n&&BigInt(await jobRPC(env,'eth_chainId',[]))===7333n,'Wrong deployment networks');
  demand(BigInt(await fzRead(env,'arbitrum',FZ_ENDPOINT,'eid()'))===30110n,'Arbitrum Endpoint identity differs');
  demand(await jobRPC(env,'eth_getCode',[DEX_WCYD,'latest'])!=='0x','CurveYield wCYD missing');
  await dexSafeCheck(env);await freezerArtifacts();
  j={id:toHex(crypto.getRandomValues(new Uint8Array(12))).slice(2),phase:'running',cursor:0,status:'Ready to deploy Arbitrum Freezer.',config:{parentVault,childVault},addresses:{},receipts:{},signer:signerIdentity(env,1).address,attempt:0};
  await storage.put(FZ_KEY,j);
 }
 if(j.phase==='complete')return json(freezerView(j));
 const a=j.addresses,k=j.cursor,chain=[0,1,4,6,7].includes(k)?'arbitrum':'curveyield';
 if(k===8){
  const n=BigInt(await dexRead(env,a.CurveYieldFreezerReporterV7,'lastNonce()'));
  if(n<BigInt(j.snapshot.nonce)){j.phase='awaiting-redemption';j.status='Contracts configured. Native ticket '+j.snapshot.ticket+' awaiting redemption; click Publish / verify again.';return save();}
  const vals=abiDecode(['uint256','uint256'],await dexRead(env,a.CurveYieldFreezerReporterV7,'frozenBalances()'));
  vals.push(BigInt(await dexRead(env,a.CurveYieldFreezerReporterV7,'totalSupply()')).toString());
  if(n===BigInt(j.snapshot.nonce))demand(vals.every((x,i)=>x===j.snapshot.values[i]),'Child snapshot differs from published aggregate');
  else{
   const logs=await jobRPC(env,'eth_getLogs',[{address:a.ArbitrumFreezerReporterV7,fromBlock:j.snapshot.block,toBlock:'latest',topics:[fzEvent('SnapshotPublished(uint256,uint256,uint256,uint256,uint256)'), '0x'+word(n)]}],'arbitrum');
   demand(logs.length===1&&abiDecode(['uint256','uint256','uint256'],logs[0].data).every((x,i)=>x===vals[i]),'Newer child snapshot has no matching parent event');
  }
  const st=abiDecode(Array(15).fill('uint256'),await dexRead(env,a.MegaFreezerV7,'getStats()')).map(BigInt);
  demand(st[4]===st[0]&&st[5]===st[1]+BigInt(vals[0])&&st[6]===st[3]+BigInt(vals[1])&&st[7]===BigInt(vals[2])&&st[9]===st[4]+st[5]+st[6]&&st[10]===st[7]-st[9],'MegaFreezer aggregate readback differs');
  j.phase='complete';j.status='Freezers deployed and configured; native snapshot and MegaFreezer reads verified.';j.snapshot.verifiedNonce=n.toString();j.snapshot.verifiedValues=vals;j.receipts['Snapshot readback']=j.snapshot;return save();
 }
 if(chain==='curveyield'){
  requireWrite(env,'write');demand(signerIdentity(env,1).address===j.signer,'Hub signer changed');
  demand(!job?.recovery||job.recovery.phase==='complete','Existing Hub signer recovery is active');
  // Existing fixed-nonce deployments must not be interleaved with fresh child transactions.
  demand(![job,safe,dex,market].some(x=>x?.phase==='running'),'Another deployment is using Hub signer 1; finish that sequence before child Freezer transactions');
 }
 const from=chain==='arbitrum'?lower(CONSOLE_OWNER):j.signer;
 if(k===5&&!j.pending){
  if(!j.claimSignature){
   const nonce=await dexSafeCheck(env);
   if(!j.typed||j.typed.message.nonce!==nonce){
    const message={to:a.MegaFreezerV7,value:'0',data:callData('setMessagingContract(address)',[a.CurveYieldFreezerReporterV7]),operation:0,safeTxGas:'0',baseGas:'0',gasPrice:'0',gasToken:SAFE_ZERO,refundReceiver:SAFE_ZERO,nonce};
    j.typed={types:{EIP712Domain:[{name:'chainId',type:'uint256'},{name:'verifyingContract',type:'address'}],SafeTx:DEX_SAFE_FIELDS.map((name,i)=>({name,type:DEX_SAFE_TYPES[i]}))},primaryType:'SafeTx',domain:{chainId:7333,verifyingContract:DEX_DAO},message};
    j.claimHash=lower(await dexRead(env,DEX_DAO,'getTransactionHash(address,uint256,bytes,uint8,uint256,uint256,uint256,address,address,uint256)',DEX_SAFE_FIELDS.map(x=>message[x])));
   }
   j.phase='claim-authorize';j.status='Authorize MegaFreezer configuration; Hub signer pays gas.';
   if(!p.config.signature)return save({typed:j.typed});
   await dexAuthorize(env,j,p.config.signature);j.status='Safe configuration authorized.';await storage.put(FZ_KEY,j);
  }else if(await dexSafeCheck(env)!==j.typed.message.nonce){j.claimSignature=null;j.typed=null;j.phase='running';j.status='Safe nonce changed; refresh signature.';return save();}
 }
 if(!j.pending){
  const nonce=BigInt(await jobRPC(env,'eth_getTransactionCount',[from,'pending'],chain));
  if(chain==='curveyield')demand(nonce===BigInt(await jobRPC(env,'eth_getTransactionCount',[from,'latest'],chain)),'Wait for existing Hub signer transaction to settle');
  let id,to=null,data,artifact=null;
  if(k<4){
   id=['SidechainFreezerV2','ArbitrumFreezerReporterV7','CurveYieldFreezerReporterV7','MegaFreezerV7'][k];artifact=(await freezerArtifacts())[id];
   const args=[[FZ_CYD,j.config.parentVault],[FZ_ENDPOINT,lower(CONSOLE_OWNER),a.SidechainFreezerV2],[a.ArbitrumFreezerReporterV7],[DEX_WCYD,j.config.childVault,DEX_DAO]][k];
   data=artifact.creation+abiEncode(args.map(()=> 'address'),args).slice(2);
  }else if(k===4){id='Configure Arbitrum child receiver';to=a.ArbitrumFreezerReporterV7;data=callData('setChildReceiver(address)',[a.CurveYieldFreezerReporterV7]);}
  else if(k===5){id='Configure MegaFreezer reporter through Safe';to=DEX_DAO;data=callData('execTransaction(address,uint256,bytes,uint8,uint256,uint256,uint256,address,address,bytes)',[...DEX_SAFE_FIELDS.slice(0,9).map(x=>j.typed.message[x]),j.claimSignature]);}
  else{
   if(!j.gasPrice){j.gasPrice=BigInt(await jobRPC(env,'eth_gasPrice',[])).toString();j.gasLimit='500000';j.fee=(BigInt(j.gasLimit)*BigInt(j.gasPrice)).toString();}
   const bal=BigInt(await fzRead(env,'arbitrum',FZ_CYD,'balanceOf(address)',[from]));
   if(bal<BigInt(j.fee)){if(k===6)j.gasPrice=null;j.phase='awaiting-funds';j.status='Contracts configured. Arbitrum wallet needs '+j.fee+' CYD base units for retryable gas; balance '+bal+'. Fund wallet and resume publication.';return save();}
   if(k===6){id='Approve exact native retryable CYD fee';to=FZ_CYD;data=callData('approve(address,uint256)',[a.ArbitrumFreezerReporterV7,j.fee]);}
   else{id='Publish first aggregate snapshot';to=a.ArbitrumFreezerReporterV7;data=callData('publish(uint256,uint256)',[j.gasLimit,j.gasPrice]);}
  }
  j.pending={id,chain,from,to,data,nonce:nonce.toString(),expected:artifact?dexAddr(from,nonce):null,artifact:artifact?{runtimeBytes:artifact.runtimeBytes,refs:artifact.refs,normalizedSha256:artifact.normalizedSha256}:null};
  j.phase='running';j.status=id;await storage.put(FZ_KEY,j);
 }
 const t=j.pending;
 if(t.chain==='arbitrum'){
  const hash=p.config.hash;
  if(hash&&lower(hash)!==t.hash){
   demand(/^0x[0-9a-f]{64}$/i.test(hash),'Invalid recovery hash');
   const candidate=await txStatus(env,t.chain,hash);
   if(candidate.transaction)demand(fzMatch(candidate.transaction,t),'Wallet hash does not match the prepared operation');
   if(t.hash){
    const prior=await txStatus(env,t.chain,t.hash);
    demand(!prior.receipt&&candidate.transaction,'Existing hash already mined or replacement not yet visible');
   }
   t.hash=lower(hash);await storage.put(FZ_KEY,j);
  }
  if(!t.hash){
   if(BigInt(await jobRPC(env,'eth_getTransactionCount',[from,'pending'],chain))!==BigInt(t.nonce)){j.phase='recover';j.status='Arbitrum nonce moved. Enter the existing transaction hash for '+t.id+'; do not duplicate it.';return save();}
   j.phase='running';return save({walletTx:{to:t.to,data:t.data,nonce:hexQty(t.nonce)}});
  }
 }else{
  if(!t.prepared){
   const nonce=BigInt(await jobRPC(env,'eth_getTransactionCount',[from,'pending']));
   demand(nonce===BigInt(await jobRPC(env,'eth_getTransactionCount',[from,'latest'])),'Wait for pending Hub transactions');
   if(nonce!==BigInt(t.nonce)){t.nonce=nonce.toString();if(t.expected)t.expected=dexAddr(from,nonce);}
   const price=BigInt(await jobRPC(env,'eth_gasPrice',[]));
   const ready=await handleRoute('/api/v1/tx/prepare','POST',{chain:'curveyield',signerIndex:1,transaction:{from:t.from,to:t.to,data:t.data,valueWei:'0',nonce:t.nonce,type:'2',maxFeePerGasWei:price.toString(),maxPriorityFeePerGasWei:'0'}},env,'read');
   if(t.artifact)demand(await sha256Text(marketNormalize(ready.data.simulation.returnData,t.artifact.refs))===t.artifact.normalizedSha256,'Simulated freezer runtime differs');
   if(k===5)demand(BigInt(ready.data.simulation.returnData)===1n,'Safe configuration simulation failed');
   t.prepared={chain:'curveyield',signerIndex:1,transaction:ready.data.intent,intentSha256:ready.data.intentSha256,operationId:'freezer-orbit-v7-'+j.id+'-'+k+'-'+j.attempt};await storage.put(FZ_KEY,j);
  }
  if(!t.hash){
   const found=await callCoordinator(env,pickChain(env,'curveyield'),j.signer,{action:'status',chain:'curveyield',operationId:t.prepared.operationId,signerAddress:j.signer});
   if(found.data?.txHash)t.hash=found.data.txHash;
   else{const sent=await handleRoute('/api/v1/tx/agent-execute','POST',t.prepared,env,'write');demand(sent.data?.state!=='prebroadcast_failed',sent.data?.lastError?.message||'Hub signing preparation failed');t.hash=sent.data?.txHash;}
   await storage.put(FZ_KEY,j);
  }
  if(!t.hash)return save();
 }
 const rec=await txStatus(env,t.chain,t.hash);
 if(!['included','confirmed_by_depth','reverted'].includes(rec.state)){
  if(t.chain==='curveyield'&&rec.state==='not_found')await handleRoute('/api/v1/tx/agent-execute','POST',t.prepared,env,'write');
  j.status=t.id+' · '+rec.state+' · '+t.hash;return save();
 }
 const tx=rec.transaction,rc=rec.receipt;
 demand(fzMatch(tx,t)&&rc&&lower(tx.blockHash)===lower(rec.canonicalBlockHash),'Receipt does not match the prepared freezer operation');
 if(rec.state==='reverted'){
  j.receipts[t.id+' reverted '+j.attempt]={hash:t.hash};j.pending=null;j.attempt++;j.phase='recover';j.status=t.id+' reverted. Retry after repairing the reported cause.';if(k===5){j.claimSignature=null;j.typed=null;}return save();
 }
 const receipt={hash:t.hash,nonce:t.nonce,block:rc.blockNumber};
 if(t.artifact){
  demand(lower(rc.contractAddress)===lower(t.expected),'Unexpected freezer deployment address');
  const code=await jobRPC(env,'eth_getCode',[t.expected,'latest'],t.chain);
  demand((code.length-2)/2===t.artifact.runtimeBytes&&await sha256Text(marketNormalize(code,t.artifact.refs))===t.artifact.normalizedSha256,'Deployed freezer runtime mismatch');a[t.id]=receipt.address=t.expected;
 }
 if(k===4)demand(abiDecode(['address'],await fzRead(env,'arbitrum',a.ArbitrumFreezerReporterV7,'childReceiver()'))[0]===a.CurveYieldFreezerReporterV7,'Child receiver configuration did not take effect');
 if(k===5)demand(rc.logs.some(l=>lower(l.address)===a.MegaFreezerV7&&lower(l.topics[0])===fzEvent('MessagingContractConfigured(address)')&&lower(l.topics[1])==='0x'+word(BigInt(a.CurveYieldFreezerReporterV7))),'MegaFreezer configuration event missing');
 if(k===6)demand(BigInt(await fzRead(env,'arbitrum',FZ_CYD,'allowance(address,address)',[from,a.ArbitrumFreezerReporterV7]))===BigInt(j.fee),'Retryable gas allowance mismatch');
 if(k===7){
  const l=rc.logs.find(l=>lower(l.address)===a.ArbitrumFreezerReporterV7&&lower(l.topics[0])===fzEvent('SnapshotPublished(uint256,uint256,uint256,uint256,uint256)'));
  demand(!!l,'Snapshot publication event missing');
  j.snapshot={nonce:BigInt(l.topics[1]).toString(),ticket:BigInt(l.topics[2]).toString(),values:abiDecode(['uint256','uint256','uint256'],l.data),block:rc.blockNumber};receipt.snapshot=j.snapshot;
 }
 j.receipts[t.id]=receipt;j.pending=null;j.cursor++;j.attempt=0;
 j.phase=k===5?'configured':'running';j.status=k===5?'All four contracts deployed and linked; preparing initial snapshot.':t.id+' verified.';
 return save({cursorChanged:true});
}
