
const FZ_KEY='freezer-deployment-orbit-v7',FZ_KEY_V5='freezer-deployment-orbit-v8',FZ_CYD='0xcd01ee483a91177dfd70e4feea4f9dfe150f3078',FZ_ENDPOINT='0x1a44076050125825900e736c501f859c50fe728c';
const FZ_PARENT_ROUTER='0x6a523739d9d3e794690587c0e643d221b5aeefb0',FZ_CHILD_ROUTER='0x32675fd3705a4f9f57721cebeee0dbf755b28f91',FZ_INBOX='0xde4d823525352007e64b9388d4b88bc1cfbba8bc',FZ_EXEC='0xb610162fadcf2378eed64f83ab991f8eb5266752',FZ_DEAD='0x000000000000000000000000000000000000dead';
async function freezerArtifacts(version=1){
 const r=await fetch('https://raw.githubusercontent.com/curveyield3/CurveYield-Chain/'+(version===7?'5f6ab02b547f17eea4a9fe417f4c4a2a26fdd0e2/contracts/deployment/freezer-artifacts-v7.b64':version===6?'0aa84a24add1c94fd33ff2d6bd6808217883209c/contracts/deployment/freezer-artifacts-v6.b64':version===5?'399bd102fbac1c8da509c25285131c7df59a2b43/contracts/deployment/freezer-artifacts-v5.b64':version===4?'0a4e5307b743dbe1f7b0e2705ec1668c860ebc01/contracts/deployment/freezer-artifacts-v4.b64':version===3?'70563771532c3a7c89989a6c38fb8d60a03e059f/contracts/deployment/freezer-artifacts-v3.b64':version===2?'0a3014766d4be998d4307442f184d450ef49a094/contracts/deployment/freezer-artifacts-v2.b64':'5e667caaa0c62431afd04cdcbd35ba3306f3de65/contracts/deployment/freezer-artifacts-v1.b64'));
 demand(r.ok,'Freezer artifact bundle unavailable');
 const gz=Uint8Array.from(atob(await r.text()),x=>x.charCodeAt(0));
 const contents=await new Response(new Blob([gz]).stream().pipeThrough(new DecompressionStream('gzip'))).text();
 demand(await sha256Text(contents)===(version===7?'0x78cc3f3a9543ec96904706aeec61612af09412532d9cb9e8b4422bd5bc99ed0e':version===6?'0xf75eb026ee0b8a80ec31aa3bbc871be58b02c85a956fae1de6404ba401b38785':version===5?'0xea823fc4a725f158268441ab3bb786e732eacb7681a58e6dd9b4684da36568d2':version===4?'0x39da860a5e09e41c872c6e950d4a8db5123083a106e9a6c9641648bac7b35150':version===3?'0x6aca27fb85445b17cd35f62946b051e0926a0ad734e7c40be6370610ed56a8aa':version===2?'0xdd43a40809a937d2eeff30a8ec3a6640d73bf33baf55ee3629dc5559b27aa698':'0x42e3a007774ffaafdfd71cc0d339397f6d70f84b82ad3669ca69f1b9a80050a2'),'Freezer artifact checksum mismatch');
 return JSON.parse(contents);
}
const fzRead=(env,chain,to,sig,args=[],block='latest')=>jobRPC(env,'eth_call',[{to,data:callData(sig,args)},block],chain);
const fzEvent=s=>toHex(keccak(enc.encode(s)));
// One-token array arguments for the existing native gateway/router ABI.
const fzRegisterData=(sig,token,target,gas,price,fee)=>selector(sig)+word(192)+word(256)+word(gas)+word(price)+word(0)+word(fee)+word(1)+word(BigInt(token))+word(1)+word(BigInt(target));
async function fzParentSafeCheck(env,gateway){
 const read=(to,sig,args=[])=>fzRead(env,'arbitrum',to,sig,args);
 const [owners,threshold,nonce,role,routerOwner,gatewayOwner]=await Promise.all([
  read(DEX_OLD_DAO,'getOwners()'),read(DEX_OLD_DAO,'getThreshold()'),read(DEX_OLD_DAO,'nonce()'),
  read(FZ_EXEC,'hasRole(bytes32,address)',[fzEvent('EXECUTOR_ROLE'),DEX_OLD_DAO]),
  read(FZ_PARENT_ROUTER,'owner()'),read(gateway,'owner()')]);
 const o=abiDecode(['address[]'],owners)[0];
 demand(BigInt(threshold)===1n&&o.length===1&&lower(o[0])===lower(CONSOLE_OWNER),'Arbitrum governance Safe owner configuration changed');
 demand(BigInt(role)===1n&&abiDecode(['address'],routerOwner)[0]===FZ_EXEC&&abiDecode(['address'],gatewayOwner)[0]===FZ_EXEC,'Arbitrum gateway/router governance authority differs');
 return BigInt(nonce).toString();
}
function fzReplanGateway(j){
 const id='CurveYieldL1ReverseGateway',a=j.addresses[id];
 // No token or registration has been created at this step. Retain the actual orphan receipt.
 j.receipts['Superseded unregistered gateway '+a]=j.receipts[id];
 delete j.receipts[id];delete j.addresses[id];j.predictedChildGateway=null;j.pending=null;j.cursor=1;j.phase='running';
 j.status='Child signer nonce changed before gateway deployment. Replanning the unregistered gateway pair.';j.attempt++;
}
function freezerView(j,extra={}){
 return j?{id:j.id,version:j.version||1,phase:j.phase,cursor:j.cursor,status:j.status,config:j.config,addresses:j.addresses,receipts:j.receipts,registration:j.registration||null,pending:j.pending?{id:j.pending.id,chain:j.pending.chain,hash:j.pending.hash||null,nonce:j.pending.nonce}:null,...extra}:{version:7,phase:'ready',cursor:0,status:'Deploy canonical CYDx, reverse gateways, Arbitrum CYDx, Burner and Freezers.',...extra};
}
async function freezerVault(env,chain,vault,asset){
 demand(vault!==SAFE_ZERO&&await jobRPC(env,'eth_getCode',[vault,'latest'],chain)!=='0x','Missing '+chain+' CYDx vault');
 demand(abiDecode(['address'],await fzRead(env,chain,vault,'asset()'))[0]===asset,'Wrong '+chain+' vault underlying');
 demand(BigInt(await fzRead(env,chain,vault,'decimals()'))===18n,'Wrong vault decimals');
 demand(BigInt(await fzRead(env,chain,vault,'convertToAssets(uint256)',['0']))===0n,'Vault conversion unavailable');
}
const fzMatch=(tx,t)=>tx&&lower(tx.from)===lower(t.from)&&lower(tx.to)===lower(t.to)&&lower(tx.input)===lower(t.data)&&BigInt(tx.value)===0n&&BigInt(tx.nonce)===BigInt(t.nonce);
async function freezerStep(storage,p,env,job,safe,dex,market){
 let stateKey=FZ_KEY_V5,j=await storage.get(stateKey);
 if(!j){const old=await storage.get(FZ_KEY);if(old&&old.phase!=='complete'){j=old;stateKey=FZ_KEY;}}
 if(p.command==='freezer-status')return json(freezerView(j));
 const save=async(extra={})=>{await storage.put(stateKey,j);return json(freezerView(j,extra));};
 if(!j){
  const parentVault=p.config.parentVault?ensureAddress(p.config.parentVault):null,childVault=p.config.childVault?ensureAddress(p.config.childVault):null;
  demand(!parentVault,'New reverse-bridge jobs deploy a fresh Arbitrum counterpart token; leave the legacy parent field blank.');
  const requestDelay=qty(p.config.requestDelay??'120').toString(),requestDuration=qty(p.config.requestDuration??'180').toString();
  demand(BigInt(requestDuration)>0n&&BigInt(requestDuration)<(1n<<64n)&&BigInt(requestDelay)<(1n<<64n),'Invalid CYDx exemption time terms (seconds)');
  demand(BigInt(await jobRPC(env,'eth_chainId',[],'arbitrum'))===42161n&&BigInt(await jobRPC(env,'eth_chainId',[]))===7333n,'Wrong deployment networks');
  demand(BigInt(await fzRead(env,'arbitrum',FZ_ENDPOINT,'eid()'))===30110n,'Arbitrum Endpoint identity differs');
  demand(await jobRPC(env,'eth_getCode',[DEX_WCYD,'latest'])!=='0x','CurveYield wCYD missing');
  const rewardUnlockTime=p.config.rewardUnlockTime==null||p.config.rewardUnlockTime===''?null:qty(p.config.rewardUnlockTime).toString();
  demand(rewardUnlockTime===null||BigInt(rewardUnlockTime)<(1n<<64n),'Reward unlock duration exceeds uint64 seconds');
  await dexSafeCheck(env);await freezerArtifacts(7);
  j={id:toHex(crypto.getRandomValues(new Uint8Array(12))).slice(2),version:7,phase:'running',cursor:0,status:'Ready to deploy canonical CurveYield CYDx.',config:{parentVault,childVault,requestDelay,requestDuration,rewardUnlockTime},addresses:{},receipts:{},signer:signerIdentity(env,1).address,attempt:0};
  await storage.put(stateKey,j);
 }
 if(j.phase==='complete')return json(freezerView(j));
 const feeEnabled=j.version>=6,reverse=j.version>=5,modern=j.version>=2,rewards=j.version>=3&&j.config.rewardUnlockTime!=null,names=reverse?['SidechainFreezerV4','ArbitrumFreezerReporterV9','CurveYieldFreezerReporterV9','MegaFreezerV8']:modern?['SidechainFreezerV3','ArbitrumFreezerReporterV8','CurveYieldFreezerReporterV8','MegaFreezerV8']:['SidechainFreezerV2','ArbitrumFreezerReporterV7','CurveYieldFreezerReporterV7','MegaFreezerV7'];
 const a=j.addresses,k=reverse?[-1,11,12,-2,13,0,1,2,3,4,5,14,15,6,7,8][j.cursor]:modern?[-2,-1,0,1,2,3,4,9,...(rewards?[10]:[]),5,6,7,8][j.cursor]:j.cursor,chain=[-2,0,1,4,6,7,9,10,11,13,14].includes(k)?'arbitrum':'curveyield';
 const repairRegistration=reverse&&!!j.registration?.repair;
 const safePublication=reverse&&(k===6||k===7)&&(!j.pending||j.pending.id==='Publish first aggregate snapshot through Arbitrum Safe');
 if(reverse&&k===15){
  const parent=j.config.parentVault,child=j.config.childVault,pg=a.CurveYieldL1ReverseGateway,cg=a.CurveYieldL2ReverseGateway;
  const [pToken,pRoute,cToken,cRoute,canonicalGateway,canonicalCounterpart]=await Promise.all([
   fzRead(env,'arbitrum',pg,'calculateL2TokenAddress(address)',[parent]),fzRead(env,'arbitrum',FZ_PARENT_ROUTER,'getGateway(address)',[parent]),
   dexRead(env,cg,'calculateL2TokenAddress(address)',[parent]),dexRead(env,FZ_CHILD_ROUTER,'getGateway(address)',[parent]),
   dexRead(env,child,'bridgeGateway()'),dexRead(env,child,'l1Address()')]);
  const addr=v=>abiDecode(['address'],v)[0];
  demand(addr(pToken)===child&&addr(pRoute)===pg&&addr(canonicalGateway)===cg&&addr(canonicalCounterpart)===parent,'Canonical or parent bridge registration differs');
  if(addr(cToken)!==child||addr(cRoute)!==cg){
   // Ticket 21 executed before journal replay restored the destination gateway.
   if(!repairRegistration&&addr(cToken)===SAFE_ZERO&&addr(cRoute)===cg&&parent==='0xf8cc3a8dbc3d100a79d2eff4492c7b809837ec0b'&&child==='0xb63c69d13f3a3eeb44ae1a2aa4e2e0cb37c32ac4'&&cg==='0xeb5e92c354d9099c39a75ca988e18bb788ccae74'&&j.registration.tickets.join(',')==='21,22'){
    const hash='0x96be6a7f2142aa4ccaa2699b6e71a1058b50bed6124cca9f5498f3f6d2f1b1b6';
    const receipt=await jobRPC(env,'eth_getTransactionReceipt',[hash]);
    if(receipt&&BigInt(receipt.status)===1n&&lower(receipt.to)===cg&&await jobRPC(env,'eth_getCode',[cg,receipt.blockNumber])==='0x'&&await jobRPC(env,'eth_getCode',[cg,'latest'])!=='0x'){
     j.registration.repair={originalTicket:'21',originalRedemption:hash,ticket:null};j.parentTyped=null;j.parentSignature=null;j.cursor--;j.phase='running';j.status='Ticket 21 redeemed before gateway restoration. Authorize replacement token mapping only.';return save({cursorChanged:true});
    }
   }
   j.phase='awaiting-redemption';j.status=repairRegistration?'Replacement CYDx token mapping ticket '+(j.registration.repair.ticket||'pending')+' awaiting child registration. Resume verification after redemption.':'Reverse bridge registration tickets '+j.registration.tickets.join(', ')+' awaiting native redemption. Resume verification after redemption.';return save();
  }
  j.registration.verified=true;j.receipts['Reverse bridge registration readback']={parentToken:parent,childToken:child,parentGateway:pg,childGateway:cg,tickets:[...j.registration.tickets,...(j.registration.repair?.ticket?[j.registration.repair.ticket]:[])]};j.cursor++;j.phase='configured';j.status='Both reverse gateways and token-specific routes verified; preparing initial snapshot.';return save({cursorChanged:true});
 }
 if(k===8){
  const block=reverse?await jobRPC(env,'eth_blockNumber',[]):'latest';
  const childRead=(to,sig,args=[])=>fzRead(env,'curveyield',to,sig,args,block);
  const n=BigInt(await childRead(a[names[2]],'lastNonce()'));
  if(n<BigInt(j.snapshot.nonce)){j.phase='awaiting-redemption';j.status='Contracts configured. Native ticket '+j.snapshot.ticket+' awaiting redemption; click Publish / verify again.';return save();}
  const vals=abiDecode(['uint256','uint256'],await childRead(a[names[2]],reverse?'frozenShares()':'frozenBalances()'));
  vals.push(BigInt(await childRead(a[names[2]],'totalSupply()')).toString());
  if(n===BigInt(j.snapshot.nonce))demand(vals.every((x,i)=>x===j.snapshot.values[i]),'Child snapshot differs from published aggregate');
  else{
   const logs=await jobRPC(env,'eth_getLogs',[{address:a[names[1]],fromBlock:j.snapshot.block,toBlock:'latest',topics:[fzEvent('SnapshotPublished(uint256,uint256,uint256,uint256,uint256)'), '0x'+word(n)]}],'arbitrum');
   demand(logs.length===1&&abiDecode(['uint256','uint256','uint256'],logs[0].data).every((x,i)=>x===vals[i]),'Newer child snapshot has no matching parent event');
  }
  const remoteAssets=reverse?BigInt(await childRead(j.config.childVault,'convertToAssets(uint256)',[vals[1]])):BigInt(vals[1]);
  const st=abiDecode(Array(15).fill('uint256'),await childRead(a[names[3]],'getStats()')).map(BigInt);
  demand(st[4]===st[0]+(modern?BigInt(vals[0]):0n)&&st[5]===st[1]+(modern?0n:BigInt(vals[0]))&&st[6]===st[3]+remoteAssets&&st[7]===BigInt(vals[2])&&st[9]===st[4]+st[5]+st[6]&&st[10]===st[7]-st[9],'MegaFreezer aggregate readback differs');
  j.phase='complete';j.status=reverse?'Canonical CYDx, reverse bridge, Burner and Freezers deployed/configured; native snapshot and MegaFreezer reads verified.':'Freezers deployed and configured; native snapshot and MegaFreezer reads verified.';j.snapshot.verifiedNonce=n.toString();j.snapshot.verifiedValues=vals;j.receipts['Snapshot readback']=j.snapshot;return save();
 }
 if(chain==='curveyield'||reverse&&k===11){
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
     if(feeEnabled)calls.push([j.config.childVault,callData('setGasFeeRecipient(address)',[a[names[3]]])]);
     if(rewards)calls.push([j.config.childVault,callData('setRewardUnlockTime(uint64)',[j.config.rewardUnlockTime])]);
     if(reverse)calls.push([j.config.childVault,callData('setBridgeGateway(address)',[a.CurveYieldL2ReverseGateway])],[j.config.childVault,callData('setBridgeCounterpart(address)',[j.config.parentVault])]);
     const packed='0x'+calls.map(([to,data])=>'00'+to.slice(2)+word(0)+word((data.length-2)/2)+data.slice(2)).join('');
     message.to=multi.address;message.data=callData('multiSend(bytes)',[packed]);message.operation=1;
    }
    j.typed={types:{EIP712Domain:[{name:'chainId',type:'uint256'},{name:'verifyingContract',type:'address'}],SafeTx:DEX_SAFE_FIELDS.map((name,i)=>({name,type:DEX_SAFE_TYPES[i]}))},primaryType:'SafeTx',domain:{chainId:7333,verifyingContract:DEX_DAO},message};
    j.claimHash=lower(await dexRead(env,DEX_DAO,'getTransactionHash(address,uint256,bytes,uint8,uint256,uint256,uint256,address,address,uint256)',DEX_SAFE_FIELDS.map(x=>message[x])));
   }
   j.phase='claim-authorize';j.status=modern?'Authorize MegaFreezer reporter and CYDx configuration; Hub signer pays gas.':'Authorize MegaFreezer configuration; Hub signer pays gas.';
   if(!p.config.signature)return save({typed:j.typed});
   await dexAuthorize(env,j,p.config.signature);j.status='Safe configuration authorized.';await storage.put(stateKey,j);
  }else if(await dexSafeCheck(env)!==j.typed.message.nonce){j.claimSignature=null;j.typed=null;j.phase='running';j.status='Safe nonce changed; refresh signature.';return save();}
 }
 if(reverse&&k===14&&!j.pending){
  const nonce=await fzParentSafeCheck(env,a.CurveYieldL1ReverseGateway);
  if(!j.parentTyped||j.parentTyped.message.nonce!==nonce){j.parentSignature=null;
   const gas='500000',price=BigInt(await jobRPC(env,'eth_gasPrice',[])).toString(),fee=(BigInt(gas)*BigInt(price)).toString();
   const bal=BigInt(await fzRead(env,'arbitrum',FZ_CYD,'balanceOf(address)',[DEX_OLD_DAO]));
   const requiredFee=(repairRegistration?1n:2n)*BigInt(fee);
   if(bal<requiredFee){j.phase='awaiting-funds';j.status='Arbitrum governance Safe needs '+requiredFee+' CYD base units for registration retryable gas.';return save();}
   const multi=SAFE_DEPLOY_V1.find(c=>c.name==='MultiSendCallOnly');
   demand(safeHash(await jobRPC(env,'eth_getCode',[multi.canonical,'latest'],'arbitrum'))===multi.runtimeHash,'Arbitrum Safe MultiSendCallOnly runtime mismatch');
   const funding=callData('transfer(address,uint256)',[FZ_INBOX,fee]);
   const reg=fzRegisterData('forceRegisterTokenToL2(address[],address[],uint256,uint256,uint256,uint256)',j.config.parentVault,j.config.childVault,gas,price,fee);
   const route=fzRegisterData('setGateways(address[],address[],uint256,uint256,uint256,uint256)',j.config.parentVault,a.CurveYieldL1ReverseGateway,gas,price,fee);
   const calls=[[FZ_CYD,funding],[FZ_EXEC,callData('executeCall(address,bytes)',[a.CurveYieldL1ReverseGateway,reg])]];
   if(!repairRegistration)calls.push([FZ_CYD,funding],[FZ_EXEC,callData('executeCall(address,bytes)',[FZ_PARENT_ROUTER,route])]);
   if(feeEnabled&&!repairRegistration)calls.push([j.config.parentVault,callData('setTransferTaxes(address,uint16,address,uint16)',[a[names[0]],'0',a.Burner,'0'])]);
   const packed='0x'+calls.map(([to,data])=>'00'+to.slice(2)+word(0)+word((data.length-2)/2)+data.slice(2)).join('');
   const message={to:multi.canonical,value:'0',data:callData('multiSend(bytes)',[packed]),operation:1,safeTxGas:'0',baseGas:'0',gasPrice:'0',gasToken:SAFE_ZERO,refundReceiver:SAFE_ZERO,nonce};
   j.parentTyped={types:{EIP712Domain:[{name:'chainId',type:'uint256'},{name:'verifyingContract',type:'address'}],SafeTx:DEX_SAFE_FIELDS.map((name,i)=>({name,type:DEX_SAFE_TYPES[i]}))},primaryType:'SafeTx',domain:{chainId:42161,verifyingContract:DEX_OLD_DAO},message};
   j.parentClaimHash=lower(await fzRead(env,'arbitrum',DEX_OLD_DAO,'getTransactionHash(address,uint256,bytes,uint8,uint256,uint256,uint256,address,address,uint256)',DEX_SAFE_FIELDS.map(x=>message[x])));
   if(repairRegistration)Object.assign(j.registration.repair,{gasLimit:gas,gasPrice:price,fee});
   else j.registration={gasLimit:gas,gasPrice:price,fee,tickets:[]};
  }
  if(!j.parentSignature){
   j.phase='claim-authorize';j.status=repairRegistration?'Authorize Arbitrum Safe replacement CYDx token mapping only.':'Authorize Arbitrum Safe CYDx-only reverse gateway and token registration.';
   if(!p.config.signature)return save({typed:j.parentTyped});
   const sig=p.config.signature;demand(/^0x[0-9a-f]{130}$/i.test(sig),'Expected 65-byte Safe signature');
   let v=parseInt(sig.slice(-2),16);if(v<2)v+=27;demand(v===27||v===28,'Invalid Safe signature recovery byte');
   const recovered=await jobRPC(env,'eth_call',[{to:SAFE_SENTINEL,data:j.parentClaimHash+word(v)+sig.slice(2,130)},'latest'],'arbitrum');
   demand(/^0x[0-9a-f]{64}$/i.test(recovered)&&lower('0x'+recovered.slice(-40))===lower(CONSOLE_OWNER),'Arbitrum Safe signature did not recover the owner');
   j.parentSignature=lower(sig.slice(0,-2)+v.toString(16));j.phase='running';await storage.put(stateKey,j);
  }
 }
 if(safePublication&&!j.pending){
  const nonce=BigInt(await fzRead(env,'arbitrum',DEX_OLD_DAO,'nonce()')).toString();
  if(!j.publicationAuth||j.publicationAuth.typed.message.nonce!==nonce){
   const [owners,threshold]=await Promise.all([fzRead(env,'arbitrum',DEX_OLD_DAO,'getOwners()'),fzRead(env,'arbitrum',DEX_OLD_DAO,'getThreshold()')]);
   const o=abiDecode(['address[]'],owners)[0];
   demand(BigInt(threshold)===1n&&o.length===1&&lower(o[0])===lower(CONSOLE_OWNER),'Arbitrum governance Safe owner configuration changed');
   j.gasLimit='500000';j.gasPrice=BigInt(await jobRPC(env,'eth_gasPrice',[])).toString();j.fee=(BigInt(j.gasLimit)*BigInt(j.gasPrice)).toString();
   const bal=BigInt(await fzRead(env,'arbitrum',FZ_CYD,'balanceOf(address)',[DEX_OLD_DAO]));
   if(bal<BigInt(j.fee)){j.phase='awaiting-funds';j.status='Arbitrum governance Safe needs '+j.fee+' CYD base units for publication; balance '+bal;return save();}
   const multi=SAFE_DEPLOY_V1.find(c=>c.name==='MultiSendCallOnly');
   demand(safeHash(await jobRPC(env,'eth_getCode',[multi.canonical,'latest'],'arbitrum'))===multi.runtimeHash,'Arbitrum Safe MultiSendCallOnly runtime mismatch');
   const calls=[[FZ_CYD,callData('approve(address,uint256)',[a[names[1]],j.fee])],[a[names[1]],callData('publish(uint256,uint256)',[j.gasLimit,j.gasPrice])]];
   const packed='0x'+calls.map(([to,data])=>'00'+to.slice(2)+word(0)+word((data.length-2)/2)+data.slice(2)).join('');
   const message={to:multi.canonical,value:'0',data:callData('multiSend(bytes)',[packed]),operation:1,safeTxGas:'0',baseGas:'0',gasPrice:'0',gasToken:SAFE_ZERO,refundReceiver:SAFE_ZERO,nonce};
   const typed={types:{EIP712Domain:[{name:'chainId',type:'uint256'},{name:'verifyingContract',type:'address'}],SafeTx:DEX_SAFE_FIELDS.map((name,i)=>({name,type:DEX_SAFE_TYPES[i]}))},primaryType:'SafeTx',domain:{chainId:42161,verifyingContract:DEX_OLD_DAO},message};
   const hash=lower(await fzRead(env,'arbitrum',DEX_OLD_DAO,'getTransactionHash(address,uint256,bytes,uint8,uint256,uint256,uint256,address,address,uint256)',DEX_SAFE_FIELDS.map(x=>message[x])));
   j.publicationAuth={typed,hash,signature:null};
  }
  if(!j.publicationAuth.signature){
   j.phase='claim-authorize';j.status='Authorize Arbitrum Safe snapshot publication using '+j.fee+' CYD base units from the Safe.';
   if(!p.config.signature)return save({typed:j.publicationAuth.typed});
   const sig=p.config.signature;demand(/^0x[0-9a-f]{130}$/i.test(sig),'Expected 65-byte Safe signature');
   let v=parseInt(sig.slice(-2),16);if(v<2)v+=27;demand(v===27||v===28,'Invalid Safe signature recovery byte');
   const recovered=await jobRPC(env,'eth_call',[{to:SAFE_SENTINEL,data:j.publicationAuth.hash+word(v)+sig.slice(2,130)},'latest'],'arbitrum');
   demand(/^0x[0-9a-f]{64}$/i.test(recovered)&&lower('0x'+recovered.slice(-40))===lower(CONSOLE_OWNER),'Arbitrum Safe publication signature did not recover the owner');
   j.publicationAuth.signature=lower(sig.slice(0,-2)+v.toString(16));j.phase='running';await storage.put(stateKey,j);
  }
 }
 if(!j.pending){
  const nonce=BigInt(await jobRPC(env,'eth_getTransactionCount',[from,'pending'],chain));
  if(chain==='curveyield')demand(nonce===BigInt(await jobRPC(env,'eth_getTransactionCount',[from,'latest'],chain)),'Wait for existing Hub signer transaction to settle');
  let id,to=null,data,artifact=null;
  if(reverse&&k===11){
   const childNonce=BigInt(await jobRPC(env,'eth_getTransactionCount',[j.signer,'pending']));
   demand(childNonce===BigInt(await jobRPC(env,'eth_getTransactionCount',[j.signer,'latest'])),'Wait for pending child signer transaction before pairing gateways');
   j.predictedChildGateway=dexAddr(j.signer,childNonce);
   id='CurveYieldL1ReverseGateway';artifact=(await freezerArtifacts(j.version))[id];
   data=artifact.creation+abiEncode(Array(4).fill('address'),[j.predictedChildGateway,FZ_PARENT_ROUTER,FZ_INBOX,FZ_EXEC]).slice(2);
  }else if(reverse&&k===12){
   if(dexAddr(from,nonce)!==j.predictedChildGateway){fzReplanGateway(j);return save({cursorChanged:true});}
   id='CurveYieldL2ReverseGateway';artifact=(await freezerArtifacts(j.version))[id];
   data=artifact.creation+abiEncode(['address','address'],[a.CurveYieldL1ReverseGateway,FZ_CHILD_ROUTER]).slice(2);
  }else if(reverse&&k===-2){
   id='Arbitrum CYDx';artifact=(await freezerArtifacts(j.version)).CurveYieldXTokenExternal;
   data=artifact.creation+(feeEnabled?abiEncode(['address','address','address','uint64','uint64'],[a.CurveYieldL1ReverseGateway,j.config.childVault,DEX_OLD_DAO,j.config.requestDelay,j.config.requestDuration]):abiEncode(['address','address'],[a.CurveYieldL1ReverseGateway,j.config.childVault])).slice(2);
  }else if(reverse&&k===13){
   id='Burner';artifact=(await freezerArtifacts(j.version))[id];
   data=artifact.creation+abiEncode(['address'],[j.config.parentVault]).slice(2);
  }else if(reverse&&k===14){
   id=repairRegistration?'Repair CYDx token mapping through Arbitrum Safe':'Register CYDx reverse bridge through Arbitrum Safe';to=DEX_OLD_DAO;
   data=callData('execTransaction(address,uint256,bytes,uint8,uint256,uint256,uint256,address,address,bytes)',[...DEX_SAFE_FIELDS.slice(0,9).map(x=>j.parentTyped.message[x]),j.parentSignature]);
  }else if(k<0){
   const parent=k===-2,key=parent?'parentVault':'childVault',asset=parent?FZ_CYD:DEX_WCYD,owner=parent?lower(CONSOLE_OWNER):DEX_DAO;
   id=parent?'Arbitrum CYDx':'CurveYield CYDx';artifact=(await freezerArtifacts(j.version)).CurveYieldXToken;
   const existing=j.config[key];
   if(existing){
    await freezerVault(env,chain,existing,asset);
    if(reverse)demand(abiDecode(['address'],await fzRead(env,chain,existing,'bridgeGateway()'))[0]===SAFE_ZERO&&abiDecode(['address'],await fzRead(env,chain,existing,'l1Address()'))[0]===SAFE_ZERO,'Existing canonical vault is already paired; new gateway deployment cannot replace its live backing.');
    const code=await jobRPC(env,'eth_getCode',[existing,'latest'],chain);
    demand(await sha256Text(marketNormalize(code,artifact.refs))===artifact.normalizedSha256,'Existing CYDx runtime differs from accepted build');
    demand(abiDecode(['string'],await fzRead(env,chain,existing,'symbol()'))[0]==='CYDx'&&abiDecode(['address'],await fzRead(env,chain,existing,'owner()'))[0]===owner,'Existing vault symbol or owner differs');
    a[id]=existing;j.receipts[id]={address:existing,reused:true};j.cursor++;j.status=id+' verified and reused.';return save({cursorChanged:true});
   }
   data=artifact.creation+abiEncode(['address','string','string','address','address','uint256','uint64','uint64'],[asset,'CurveYield Vault','CYDx',owner,owner,feeEnabled?'3000000000000000000':'0',j.config.requestDelay,j.config.requestDuration]).slice(2);
  }else if(k<4){
   id=names[k];artifact=(await freezerArtifacts(j.version||1))[id];
   const args=[[FZ_CYD,j.config.parentVault],[FZ_ENDPOINT,lower(CONSOLE_OWNER),a[names[0]]],reverse?[a[names[1]],j.config.childVault]:[a[names[1]]],[DEX_WCYD,j.config.childVault,DEX_DAO]][k];
   data=artifact.creation+abiEncode(args.map(()=> 'address'),args).slice(2);
  }else if(k===9){id='Set Arbitrum CYDx fee recipient';to=j.config.parentVault;data=callData('setFeeRecipient(address)',[a[names[0]]]);}
  else if(k===10){id='Configure Arbitrum CYDx reward unlock time';to=j.config.parentVault;data=callData('setRewardUnlockTime(uint64)',[j.config.rewardUnlockTime]);}
  else if(k===4){id='Configure Arbitrum child receiver';to=a[names[1]];data=callData('setChildReceiver(address)',[a[names[2]]]);}
  else if(k===5){id='Configure MegaFreezer reporter through Safe';to=DEX_DAO;data=callData('execTransaction(address,uint256,bytes,uint8,uint256,uint256,uint256,address,address,bytes)',[...DEX_SAFE_FIELDS.slice(0,9).map(x=>j.typed.message[x]),j.claimSignature]);}
  else if(safePublication){
   id='Publish first aggregate snapshot through Arbitrum Safe';to=DEX_OLD_DAO;
   data=callData('execTransaction(address,uint256,bytes,uint8,uint256,uint256,uint256,address,address,bytes)',[...DEX_SAFE_FIELDS.slice(0,9).map(x=>j.publicationAuth.typed.message[x]),j.publicationAuth.signature]);
  }else{
   if(!j.gasPrice){j.gasPrice=BigInt(await jobRPC(env,'eth_gasPrice',[])).toString();j.gasLimit='500000';j.fee=(BigInt(j.gasLimit)*BigInt(j.gasPrice)).toString();}
   const bal=BigInt(await fzRead(env,'arbitrum',FZ_CYD,'balanceOf(address)',[from]));
   if(bal<BigInt(j.fee)){if(k===6)j.gasPrice=null;j.phase='awaiting-funds';j.status='Contracts configured. Arbitrum wallet needs '+j.fee+' CYD base units for retryable gas; balance '+bal+'. Fund wallet and resume publication.';return save();}
   if(k===6){id='Approve exact native retryable CYD fee';to=FZ_CYD;data=callData('approve(address,uint256)',[a[names[1]],j.fee]);}
   else{id='Publish first aggregate snapshot';to=a[names[1]];data=callData('publish(uint256,uint256)',[j.gasLimit,j.gasPrice]);}
  }
  j.pending={id,chain,from,to,data,nonce:nonce.toString(),expected:artifact?dexAddr(from,nonce):null,artifact:artifact?{runtimeBytes:artifact.runtimeBytes,refs:artifact.refs,normalizedSha256:artifact.normalizedSha256}:null};
  j.phase='running';j.status=id;await storage.put(stateKey,j);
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
   t.hash=lower(hash);await storage.put(stateKey,j);
  }
  if(!t.hash){
   if(BigInt(await jobRPC(env,'eth_getTransactionCount',[from,'pending'],chain))!==BigInt(t.nonce)){j.phase='recover';j.status='Arbitrum nonce moved. Enter the existing transaction hash for '+t.id+'; do not duplicate it.';return save();}
   if(reverse&&k===14){
    if(await fzParentSafeCheck(env,a.CurveYieldL1ReverseGateway)!==j.parentTyped.message.nonce){j.pending=null;j.parentTyped=null;j.parentSignature=null;j.phase='running';j.status='Arbitrum Safe nonce changed; refresh authorization.';return save();}
    const sim=await jobRPC(env,'eth_call',[{from:t.from,to:t.to,data:t.data},'latest'],'arbitrum');demand(BigInt(sim)===1n,'Arbitrum Safe registration simulation failed');
   }
   if(safePublication){
    if(BigInt(await fzRead(env,'arbitrum',DEX_OLD_DAO,'nonce()')).toString()!==j.publicationAuth.typed.message.nonce){j.pending=null;j.publicationAuth=null;j.phase='running';j.status='Arbitrum Safe nonce changed; refresh publication authorization.';return save();}
    const sim=await jobRPC(env,'eth_call',[{from:t.from,to:t.to,data:t.data},'latest'],'arbitrum');demand(BigInt(sim)===1n,'Arbitrum Safe snapshot publication simulation failed');
   }
   j.phase='running';return save({walletTx:{to:t.to,data:t.data,nonce:hexQty(t.nonce)}});
  }
 }else{
  if(!t.prepared){
   const nonce=BigInt(await jobRPC(env,'eth_getTransactionCount',[from,'pending']));
   demand(nonce===BigInt(await jobRPC(env,'eth_getTransactionCount',[from,'latest'])),'Wait for pending Hub transactions');
   if(nonce!==BigInt(t.nonce)){if(reverse&&k===12){fzReplanGateway(j);return save({cursorChanged:true});}t.nonce=nonce.toString();if(t.expected)t.expected=dexAddr(from,nonce);}
   const price=BigInt(await jobRPC(env,'eth_gasPrice',[]));
   const ready=await handleRoute('/api/v1/tx/prepare','POST',{chain:'curveyield',signerIndex:1,transaction:{from:t.from,to:t.to,data:t.data,valueWei:'0',nonce:t.nonce,type:'2',maxFeePerGasWei:price.toString(),maxPriorityFeePerGasWei:'0'}},env,'read');
   if(t.artifact)demand(await sha256Text(marketNormalize(ready.data.simulation.returnData,t.artifact.refs))===t.artifact.normalizedSha256,'Simulated freezer runtime differs');
   if(k===5)demand(BigInt(ready.data.simulation.returnData)===1n,'Safe configuration simulation failed');
   t.prepared={chain:'curveyield',signerIndex:1,transaction:ready.data.intent,intentSha256:ready.data.intentSha256,operationId:'freezer-orbit-v7-'+j.id+'-'+k+'-'+j.attempt};await storage.put(stateKey,j);
  }
  if(!t.hash){
   const found=await callCoordinator(env,pickChain(env,'curveyield'),j.signer,{action:'status',chain:'curveyield',operationId:t.prepared.operationId,signerAddress:j.signer});
   if(found.data?.txHash)t.hash=found.data.txHash;
   else{const sent=await handleRoute('/api/v1/tx/agent-execute','POST',t.prepared,env,'write');demand(sent.data?.state!=='prebroadcast_failed',sent.data?.lastError?.message||'Hub signing preparation failed');t.hash=sent.data?.txHash;}
   await storage.put(stateKey,j);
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
  j.receipts[t.id+' reverted '+j.attempt]={hash:t.hash};j.pending=null;j.attempt++;j.phase='recover';j.status=t.id+' reverted. Retry after repairing the reported cause.';if(k===5){j.claimSignature=null;j.typed=null;}if(reverse&&k===14){j.parentSignature=null;j.parentTyped=null;}if(safePublication)j.publicationAuth=null;return save({retry:true});
 }
 const receipt={hash:t.hash,nonce:t.nonce,block:rc.blockNumber};
 if(t.artifact){
  demand(lower(rc.contractAddress)===lower(t.expected),'Unexpected freezer deployment address');
  const code=await jobRPC(env,'eth_getCode',[t.expected,'latest'],t.chain);
  demand((code.length-2)/2===t.artifact.runtimeBytes&&await sha256Text(marketNormalize(code,t.artifact.refs))===t.artifact.normalizedSha256,'Deployed freezer runtime mismatch');a[t.id]=receipt.address=t.expected;
  if(reverse&&k===-2){
   j.config.parentVault=t.expected;
   demand(abiDecode(['address'],await fzRead(env,t.chain,t.expected,'gateway()'))[0]===a.CurveYieldL1ReverseGateway&&abiDecode(['address'],await fzRead(env,t.chain,t.expected,'l1Address()'))[0]===j.config.childVault&&BigInt(await fzRead(env,t.chain,t.expected,'totalSupply()'))===0n&&BigInt(await fzRead(env,t.chain,t.expected,'decimals()'))===18n&&abiDecode(['string'],await fzRead(env,t.chain,t.expected,'symbol()'))[0]==='CYDx','External CYDx initialization differs');
   if(feeEnabled)demand(abiDecode(['address'],await fzRead(env,t.chain,t.expected,'owner()'))[0]===DEX_OLD_DAO&&abiDecode(['address'],await fzRead(env,t.chain,t.expected,'gasFeeRecipient()'))[0]===DEX_OLD_DAO&&BigInt(await fzRead(env,t.chain,t.expected,'requestFee()'))===20000000000000n&&BigInt(await fzRead(env,t.chain,t.expected,'requestDelay()'))===BigInt(j.config.requestDelay)&&BigInt(await fzRead(env,t.chain,t.expected,'requestDuration()'))===BigInt(j.config.requestDuration),'External exemption configuration differs');
  }else if(reverse&&k===11){
   demand(abiDecode(['address'],await fzRead(env,t.chain,t.expected,'counterpartGateway()'))[0]===j.predictedChildGateway&&abiDecode(['address'],await fzRead(env,t.chain,t.expected,'router()'))[0]===FZ_PARENT_ROUTER&&abiDecode(['address'],await fzRead(env,t.chain,t.expected,'inbox()'))[0]===FZ_INBOX&&abiDecode(['address'],await fzRead(env,t.chain,t.expected,'owner()'))[0]===FZ_EXEC,'Arbitrum reverse gateway initialization differs');
  }else if(reverse&&k===12){
   demand(t.expected===j.predictedChildGateway&&abiDecode(['address'],await dexRead(env,t.expected,'counterpartGateway()'))[0]===a.CurveYieldL1ReverseGateway&&abiDecode(['address'],await dexRead(env,t.expected,'router()'))[0]===FZ_CHILD_ROUTER,'CurveYield reverse gateway initialization differs');
  }else if(reverse&&k===13){
   demand(abiDecode(['address'],await fzRead(env,t.chain,t.expected,'cydx()'))[0]===j.config.parentVault&&abiDecode(['address'],await fzRead(env,t.chain,t.expected,'BURN_DESTINATION()'))[0]===FZ_DEAD,'Burner configuration differs');
  }else if(k<0){const key=k===-2?'parentVault':'childVault';j.config[key]=t.expected;await freezerVault(env,t.chain,t.expected,k===-2?FZ_CYD:DEX_WCYD);demand(abiDecode(['string'],await fzRead(env,t.chain,t.expected,'symbol()'))[0]==='CYDx','CYDx symbol mismatch');if(feeEnabled)demand(BigInt(await fzRead(env,t.chain,t.expected,'requestFee()'))===3000000000000000000n,'Canonical exemption fee differs');}
 }
 if(k===4)demand(abiDecode(['address'],await fzRead(env,'arbitrum',a[names[1]],'childReceiver()'))[0]===a[names[2]],'Child receiver configuration did not take effect');
 if(k===5)demand(rc.logs.some(l=>lower(l.address)===a[names[3]]&&lower(l.topics[0])===fzEvent('MessagingContractConfigured(address)')&&lower(l.topics[1])==='0x'+word(BigInt(a[names[2]]))),'MegaFreezer configuration event missing');
 if(modern&&k===9)demand(abiDecode(['address'],await fzRead(env,'arbitrum',j.config.parentVault,'feeRecipient()'))[0]===a[names[0]],'Arbitrum CYDx fee recipient differs');
 if(modern&&k===5)demand(abiDecode(['address'],await dexRead(env,j.config.childVault,'feeRecipient()'))[0]===a[names[3]],'CurveYield CYDx fee recipient differs');
 if(feeEnabled&&k===5)demand(abiDecode(['address'],await dexRead(env,j.config.childVault,'gasFeeRecipient()'))[0]===a[names[3]],'Canonical gas-fee recipient differs');
 if(rewards&&k===10)demand(BigInt(await fzRead(env,'arbitrum',j.config.parentVault,'rewardUnlockTime()'))===BigInt(j.config.rewardUnlockTime),'Arbitrum reward unlock duration differs');
 if(rewards&&k===5)demand(BigInt(await dexRead(env,j.config.childVault,'rewardUnlockTime()'))===BigInt(j.config.rewardUnlockTime),'CurveYield reward unlock duration differs');
 if(reverse&&k===5)demand(abiDecode(['address'],await dexRead(env,j.config.childVault,'bridgeGateway()'))[0]===a.CurveYieldL2ReverseGateway&&abiDecode(['address'],await dexRead(env,j.config.childVault,'l1Address()'))[0]===j.config.parentVault,'Canonical reverse bridge settings differ');
 if(reverse&&k===14){
  demand(rc.logs.some(l=>lower(l.address)===DEX_OLD_DAO&&lower(l.topics[0])===fzEvent('ExecutionSuccess(bytes32,uint256)')),'Arbitrum Safe execution did not succeed');
  if(feeEnabled)demand(abiDecode(['address'],await fzRead(env,'arbitrum',j.config.parentVault,'taxRecipient1()'))[0]===a[names[0]]&&abiDecode(['address'],await fzRead(env,'arbitrum',j.config.parentVault,'taxRecipient2()'))[0]===a.Burner&&BigInt(await fzRead(env,'arbitrum',j.config.parentVault,'transferTaxRate1()'))===0n&&BigInt(await fzRead(env,'arbitrum',j.config.parentVault,'transferTaxRate2()'))===0n,'Arbitrum transfer-tax configuration differs');
  const tickets=rc.logs.filter(l=>lower(l.address)===FZ_INBOX&&lower(l.topics[0])===fzEvent('InboxMessageDelivered(uint256,bytes)')).map(l=>BigInt(l.topics[1]).toString());
  demand(tickets.length===(repairRegistration?1:2),'Unexpected native registration ticket count');
  if(repairRegistration)j.registration.repair.ticket=tickets[0];else j.registration.tickets=tickets;
  receipt.tickets=tickets;
  demand(abiDecode(['address'],await fzRead(env,'arbitrum',a.CurveYieldL1ReverseGateway,'calculateL2TokenAddress(address)',[j.config.parentVault]))[0]===j.config.childVault&&abiDecode(['address'],await fzRead(env,'arbitrum',FZ_PARENT_ROUTER,'getGateway(address)',[j.config.parentVault]))[0]===a.CurveYieldL1ReverseGateway,'Arbitrum token-specific registration differs');
 }
 if(k===6&&!safePublication)demand(BigInt(await fzRead(env,'arbitrum',FZ_CYD,'allowance(address,address)',[from,a[names[1]]]))===BigInt(j.fee),'Retryable gas allowance mismatch');
 if(k===7||safePublication){
  if(safePublication)demand(rc.logs.some(l=>lower(l.address)===DEX_OLD_DAO&&lower(l.topics[0])===fzEvent('ExecutionSuccess(bytes32,uint256)')),'Arbitrum Safe publication execution did not succeed');
  const l=rc.logs.find(l=>lower(l.address)===a[names[1]]&&lower(l.topics[0])===fzEvent('SnapshotPublished(uint256,uint256,uint256,uint256,uint256)'));
  demand(!!l,'Snapshot publication event missing');
  j.snapshot={nonce:BigInt(l.topics[1]).toString(),ticket:BigInt(l.topics[2]).toString(),values:abiDecode(['uint256','uint256','uint256'],l.data),block:rc.blockNumber};receipt.snapshot=j.snapshot;
 }
 j.receipts[t.id]=receipt;j.pending=null;j.cursor+=safePublication&&k===6?2:1;j.attempt=0;
 j.phase=k===5&&!reverse?'configured':'running';j.status=k===5?(reverse?'Canonical vault and MegaFreezer configured; authorize Arbitrum reverse bridge registration next.':modern?'All six contracts deployed or reused and linked; preparing initial snapshot.':'All four contracts deployed and linked; preparing initial snapshot.'):t.id+' verified.';
 return save({cursorChanged:true});
}
