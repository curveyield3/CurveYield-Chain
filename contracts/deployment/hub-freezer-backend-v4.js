
const FZ_KEY='freezer-deployment-orbit-v7',FZ_CYD='0xcd01ee483a91177dfd70e4feea4f9dfe150f3078',FZ_ENDPOINT='0x1a44076050125825900e736c501f859c50fe728c';
async function freezerArtifacts(version=1){
 const r=await fetch('https://raw.githubusercontent.com/curveyield3/CurveYield-Chain/'+(version===4?'0a4e5307b743dbe1f7b0e2705ec1668c860ebc01/contracts/deployment/freezer-artifacts-v4.b64':version===3?'70563771532c3a7c89989a6c38fb8d60a03e059f/contracts/deployment/freezer-artifacts-v3.b64':version===2?'0a3014766d4be998d4307442f184d450ef49a094/contracts/deployment/freezer-artifacts-v2.b64':'5e667caaa0c62431afd04cdcbd35ba3306f3de65/contracts/deployment/freezer-artifacts-v1.b64'));
 demand(r.ok,'Freezer artifact bundle unavailable');
 const gz=Uint8Array.from(atob(await r.text()),x=>x.charCodeAt(0));
 const contents=await new Response(new Blob([gz]).stream().pipeThrough(new DecompressionStream('gzip'))).text();
 demand(await sha256Text(contents)===(version===4?'0x39da860a5e09e41c872c6e950d4a8db5123083a106e9a6c9641648bac7b35150':version===3?'0x6aca27fb85445b17cd35f62946b051e0926a0ad734e7c40be6370610ed56a8aa':version===2?'0xdd43a40809a937d2eeff30a8ec3a6640d73bf33baf55ee3629dc5559b27aa698':'0x42e3a007774ffaafdfd71cc0d339397f6d70f84b82ad3669ca69f1b9a80050a2'),'Freezer artifact checksum mismatch');
 return JSON.parse(contents);
}
const fzRead=(env,chain,to,sig,args=[])=>jobRPC(env,'eth_call',[{to,data:callData(sig,args)},'latest'],chain);
const fzEvent=s=>toHex(keccak(enc.encode(s)));
function freezerView(j,extra={}){
 return j?{id:j.id,version:j.version||1,phase:j.phase,cursor:j.cursor,status:j.status,config:j.config,addresses:j.addresses,receipts:j.receipts,pending:j.pending?{id:j.pending.id,chain:j.pending.chain,hash:j.pending.hash||null,nonce:j.pending.nonce}:null,...extra}:{phase:'ready',cursor:0,status:'Deploy CYDx vaults automatically or enter existing verified CYDx addresses.',...extra};
}
async function freezerVault(env,chain,vault,asset){
 demand(vault!==SAFE_ZERO&&await jobRPC(env,'eth_getCode',[vault,'latest'],chain)!=='0x','Missing '+chain+' CYDx vault');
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
  const parentVault=p.config.parentVault?ensureAddress(p.config.parentVault):null,childVault=p.config.childVault?ensureAddress(p.config.childVault):null;
  const requestDelay=qty(p.config.requestDelay??'0').toString(),requestDuration=qty(p.config.requestDuration??'1').toString();
  demand(BigInt(requestDuration)>0n&&BigInt(requestDuration)<(1n<<64n)&&BigInt(requestDelay)<(1n<<64n),'Invalid CYDx exemption block terms');
  demand(BigInt(await jobRPC(env,'eth_chainId',[],'arbitrum'))===42161n&&BigInt(await jobRPC(env,'eth_chainId',[]))===7333n,'Wrong deployment networks');
  demand(BigInt(await fzRead(env,'arbitrum',FZ_ENDPOINT,'eid()'))===30110n,'Arbitrum Endpoint identity differs');
  demand(await jobRPC(env,'eth_getCode',[DEX_WCYD,'latest'])!=='0x','CurveYield wCYD missing');
  const rewardUnlockTime=p.config.rewardUnlockTime==null||p.config.rewardUnlockTime===''?null:qty(p.config.rewardUnlockTime).toString();
  demand(rewardUnlockTime===null||BigInt(rewardUnlockTime)<(1n<<64n),'Reward unlock duration exceeds uint64 seconds');
  await dexSafeCheck(env);await freezerArtifacts(4);
  j={id:toHex(crypto.getRandomValues(new Uint8Array(12))).slice(2),version:4,phase:'running',cursor:0,status:'Ready to deploy Arbitrum CYDx.',config:{parentVault,childVault,requestDelay,requestDuration,rewardUnlockTime},addresses:{},receipts:{},signer:signerIdentity(env,1).address,attempt:0};
  await storage.put(FZ_KEY,j);
 }
 if(j.phase==='complete')return json(freezerView(j));
 const modern=j.version>=2,rewards=j.version>=3&&j.config.rewardUnlockTime!=null,names=modern?['SidechainFreezerV3','ArbitrumFreezerReporterV8','CurveYieldFreezerReporterV8','MegaFreezerV8']:['SidechainFreezerV2','ArbitrumFreezerReporterV7','CurveYieldFreezerReporterV7','MegaFreezerV7'];
 const a=j.addresses,k=modern?[-2,-1,0,1,2,3,4,9,...(rewards?[10]:[]),5,6,7,8][j.cursor]:j.cursor,chain=[-2,0,1,4,6,7,9,10].includes(k)?'arbitrum':'curveyield';
 if(k===8){
  const n=BigInt(await dexRead(env,a[names[2]],'lastNonce()'));
  if(n<BigInt(j.snapshot.nonce)){j.phase='awaiting-redemption';j.status='Contracts configured. Native ticket '+j.snapshot.ticket+' awaiting redemption; click Publish / verify again.';return save();}
  const vals=abiDecode(['uint256','uint256'],await dexRead(env,a[names[2]],'frozenBalances()'));
  vals.push(BigInt(await dexRead(env,a[names[2]],'totalSupply()')).toString());
  if(n===BigInt(j.snapshot.nonce))demand(vals.every((x,i)=>x===j.snapshot.values[i]),'Child snapshot differs from published aggregate');
  else{
   const logs=await jobRPC(env,'eth_getLogs',[{address:a[names[1]],fromBlock:j.snapshot.block,toBlock:'latest',topics:[fzEvent('SnapshotPublished(uint256,uint256,uint256,uint256,uint256)'), '0x'+word(n)]}],'arbitrum');
   demand(logs.length===1&&abiDecode(['uint256','uint256','uint256'],logs[0].data).every((x,i)=>x===vals[i]),'Newer child snapshot has no matching parent event');
  }
  const st=abiDecode(Array(15).fill('uint256'),await dexRead(env,a[names[3]],'getStats()')).map(BigInt);
  demand(st[4]===st[0]+(modern?BigInt(vals[0]):0n)&&st[5]===st[1]+(modern?0n:BigInt(vals[0]))&&st[6]===st[3]+BigInt(vals[1])&&st[7]===BigInt(vals[2])&&st[9]===st[4]+st[5]+st[6]&&st[10]===st[7]-st[9],'MegaFreezer aggregate readback differs');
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
    const message={to:a[names[3]],value:'0',data:callData('setMessagingContract(address)',[a[names[2]]]),operation:0,safeTxGas:'0',baseGas:'0',gasPrice:'0',gasToken:SAFE_ZERO,refundReceiver:SAFE_ZERO,nonce};
    if(modern){
     const multi=SAFE_DEPLOY_V1.find(c=>c.name==='MultiSendCallOnly');
     demand(safeHash(await jobRPC(env,'eth_getCode',[multi.address,'latest']))===multi.runtimeHash,'Safe MultiSendCallOnly runtime mismatch');
     const calls=[[message.to,message.data],[j.config.childVault,callData('setFeeRecipient(address)',[a[names[3]]])]];
     if(rewards)calls.push([j.config.childVault,callData('setRewardUnlockTime(uint64)',[j.config.rewardUnlockTime])]);
     const packed='0x'+calls.map(([to,data])=>'00'+to.slice(2)+word(0)+word((data.length-2)/2)+data.slice(2)).join('');
     message.to=multi.address;message.data=callData('multiSend(bytes)',[packed]);message.operation=1;
    }
    j.typed={types:{EIP712Domain:[{name:'chainId',type:'uint256'},{name:'verifyingContract',type:'address'}],SafeTx:DEX_SAFE_FIELDS.map((name,i)=>({name,type:DEX_SAFE_TYPES[i]}))},primaryType:'SafeTx',domain:{chainId:7333,verifyingContract:DEX_DAO},message};
    j.claimHash=lower(await dexRead(env,DEX_DAO,'getTransactionHash(address,uint256,bytes,uint8,uint256,uint256,uint256,address,address,uint256)',DEX_SAFE_FIELDS.map(x=>message[x])));
   }
   j.phase='claim-authorize';j.status=modern?'Authorize MegaFreezer reporter and CYDx configuration; Hub signer pays gas.':'Authorize MegaFreezer configuration; Hub signer pays gas.';
   if(!p.config.signature)return save({typed:j.typed});
   await dexAuthorize(env,j,p.config.signature);j.status='Safe configuration authorized.';await storage.put(FZ_KEY,j);
  }else if(await dexSafeCheck(env)!==j.typed.message.nonce){j.claimSignature=null;j.typed=null;j.phase='running';j.status='Safe nonce changed; refresh signature.';return save();}
 }
 if(!j.pending){
  const nonce=BigInt(await jobRPC(env,'eth_getTransactionCount',[from,'pending'],chain));
  if(chain==='curveyield')demand(nonce===BigInt(await jobRPC(env,'eth_getTransactionCount',[from,'latest'],chain)),'Wait for existing Hub signer transaction to settle');
  let id,to=null,data,artifact=null;
  if(k<0){
   const parent=k===-2,key=parent?'parentVault':'childVault',asset=parent?FZ_CYD:DEX_WCYD,owner=parent?lower(CONSOLE_OWNER):DEX_DAO;
   id=parent?'Arbitrum CYDx':'CurveYield CYDx';artifact=(await freezerArtifacts(j.version)).CurveYieldXToken;
   const existing=j.config[key];
   if(existing){
    await freezerVault(env,chain,existing,asset);
    const code=await jobRPC(env,'eth_getCode',[existing,'latest'],chain);
    demand(await sha256Text(marketNormalize(code,artifact.refs))===artifact.normalizedSha256,'Existing CYDx runtime differs from accepted build');
    demand(abiDecode(['string'],await fzRead(env,chain,existing,'symbol()'))[0]==='CYDx'&&abiDecode(['address'],await fzRead(env,chain,existing,'owner()'))[0]===owner,'Existing vault symbol or owner differs');
    a[id]=existing;j.receipts[id]={address:existing,reused:true};j.cursor++;j.status=id+' verified and reused.';return save({cursorChanged:true});
   }
   data=artifact.creation+abiEncode(['address','string','string','address','address','uint256','uint64','uint64'],[asset,'CurveYield Vault','CYDx',owner,owner,'0',j.config.requestDelay,j.config.requestDuration]).slice(2);
  }else if(k<4){
   id=names[k];artifact=(await freezerArtifacts(j.version||1))[id];
   const args=[[FZ_CYD,j.config.parentVault],[FZ_ENDPOINT,lower(CONSOLE_OWNER),a[names[0]]],[a[names[1]]],[DEX_WCYD,j.config.childVault,DEX_DAO]][k];
   data=artifact.creation+abiEncode(args.map(()=> 'address'),args).slice(2);
  }else if(k===9){id='Set Arbitrum CYDx fee recipient';to=j.config.parentVault;data=callData('setFeeRecipient(address)',[a[names[0]]]);}
  else if(k===10){id='Configure Arbitrum CYDx reward unlock time';to=j.config.parentVault;data=callData('setRewardUnlockTime(uint64)',[j.config.rewardUnlockTime]);}
  else if(k===4){id='Configure Arbitrum child receiver';to=a[names[1]];data=callData('setChildReceiver(address)',[a[names[2]]]);}
  else if(k===5){id='Configure MegaFreezer reporter through Safe';to=DEX_DAO;data=callData('execTransaction(address,uint256,bytes,uint8,uint256,uint256,uint256,address,address,bytes)',[...DEX_SAFE_FIELDS.slice(0,9).map(x=>j.typed.message[x]),j.claimSignature]);}
  else{
   if(!j.gasPrice){j.gasPrice=BigInt(await jobRPC(env,'eth_gasPrice',[])).toString();j.gasLimit='500000';j.fee=(BigInt(j.gasLimit)*BigInt(j.gasPrice)).toString();}
   const bal=BigInt(await fzRead(env,'arbitrum',FZ_CYD,'balanceOf(address)',[from]));
   if(bal<BigInt(j.fee)){if(k===6)j.gasPrice=null;j.phase='awaiting-funds';j.status='Contracts configured. Arbitrum wallet needs '+j.fee+' CYD base units for retryable gas; balance '+bal+'. Fund wallet and resume publication.';return save();}
   if(k===6){id='Approve exact native retryable CYD fee';to=FZ_CYD;data=callData('approve(address,uint256)',[a[names[1]],j.fee]);}
   else{id='Publish first aggregate snapshot';to=a[names[1]];data=callData('publish(uint256,uint256)',[j.gasLimit,j.gasPrice]);}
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
  j.receipts[t.id+' reverted '+j.attempt]={hash:t.hash};j.pending=null;j.attempt++;j.phase='recover';j.status=t.id+' reverted. Retry after repairing the reported cause.';if(k===5){j.claimSignature=null;j.typed=null;}return save({retry:true});
 }
 const receipt={hash:t.hash,nonce:t.nonce,block:rc.blockNumber};
 if(t.artifact){
  demand(lower(rc.contractAddress)===lower(t.expected),'Unexpected freezer deployment address');
  const code=await jobRPC(env,'eth_getCode',[t.expected,'latest'],t.chain);
  demand((code.length-2)/2===t.artifact.runtimeBytes&&await sha256Text(marketNormalize(code,t.artifact.refs))===t.artifact.normalizedSha256,'Deployed freezer runtime mismatch');a[t.id]=receipt.address=t.expected;
  if(k<0){const key=k===-2?'parentVault':'childVault';j.config[key]=t.expected;await freezerVault(env,t.chain,t.expected,k===-2?FZ_CYD:DEX_WCYD);demand(abiDecode(['string'],await fzRead(env,t.chain,t.expected,'symbol()'))[0]==='CYDx','CYDx symbol mismatch');}
 }
 if(k===4)demand(abiDecode(['address'],await fzRead(env,'arbitrum',a[names[1]],'childReceiver()'))[0]===a[names[2]],'Child receiver configuration did not take effect');
 if(k===5)demand(rc.logs.some(l=>lower(l.address)===a[names[3]]&&lower(l.topics[0])===fzEvent('MessagingContractConfigured(address)')&&lower(l.topics[1])==='0x'+word(BigInt(a[names[2]]))),'MegaFreezer configuration event missing');
 if(modern&&k===9)demand(abiDecode(['address'],await fzRead(env,'arbitrum',j.config.parentVault,'feeRecipient()'))[0]===a[names[0]],'Arbitrum CYDx fee recipient differs');
 if(modern&&k===5)demand(abiDecode(['address'],await dexRead(env,j.config.childVault,'feeRecipient()'))[0]===a[names[3]],'CurveYield CYDx fee recipient differs');
 if(rewards&&k===10)demand(BigInt(await fzRead(env,'arbitrum',j.config.parentVault,'rewardUnlockTime()'))===BigInt(j.config.rewardUnlockTime),'Arbitrum reward unlock duration differs');
 if(rewards&&k===5)demand(BigInt(await dexRead(env,j.config.childVault,'rewardUnlockTime()'))===BigInt(j.config.rewardUnlockTime),'CurveYield reward unlock duration differs');
 if(k===6)demand(BigInt(await fzRead(env,'arbitrum',FZ_CYD,'allowance(address,address)',[from,a[names[1]]]))===BigInt(j.fee),'Retryable gas allowance mismatch');
 if(k===7){
  const l=rc.logs.find(l=>lower(l.address)===a[names[1]]&&lower(l.topics[0])===fzEvent('SnapshotPublished(uint256,uint256,uint256,uint256,uint256)'));
  demand(!!l,'Snapshot publication event missing');
  j.snapshot={nonce:BigInt(l.topics[1]).toString(),ticket:BigInt(l.topics[2]).toString(),values:abiDecode(['uint256','uint256','uint256'],l.data),block:rc.blockNumber};receipt.snapshot=j.snapshot;
 }
 j.receipts[t.id]=receipt;j.pending=null;j.cursor++;j.attempt=0;
 j.phase=k===5?'configured':'running';j.status=k===5?(modern?'All six contracts deployed or reused and linked; preparing initial snapshot.':'All four contracts deployed and linked; preparing initial snapshot.'):t.id+' verified.';
 return save({cursorChanged:true});
}
