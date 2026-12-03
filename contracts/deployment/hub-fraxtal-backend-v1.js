
// Fraxtal extension configuration revision 3: port of the qualified unsigned deployment planner, using the existing Hub transaction coordinator.
const FX_KEY='fraxtal-cydx-deployment-v1', FX_MANIFEST={"version":3,"existing":{"arbitrumCYD":"0xcd01ee483a91177dfd70e4feea4f9dfe150f3078","arbitrumCYDx":"0xf8cc3a8dbc3d100a79d2eff4492c7b809837ec0b","arbitrumBurner":"0x1deb3b12b8e6dd2180bacb843ac5e78cc8f16763","arbitrumReporter":"0x6375ac2fe22a5514d782c17008cbb72ee8b1e3a4","arbitrumOwner":"0x47623c62f281807d615eeb4a2ceee9d97f9d3c49","reporterAdmin":"0x9f2b20a772246960810045905b7daccf960ee288","canonicalVault":"0xb63c69d13f3a3eeb44ae1a2aa4e2e0cb37c32ac4","arbitrumFreezer":"0x19ea806bd62cdb7d94fae372cc618381947e4c13"},"chains":{"arbitrum":{"chainId":42161,"eid":30110,"remoteEid":30255,"endpoint":"0x1a44076050125825900e736c501f859c50fe728c","send":"0x975bcd720be66659e3eb3c0e4f1866a3020e493a","receive":"0x7b9e184e07a6ee1ac23eae0fe8d6be2f663f05e6","externalDVNs":["0x2f55c492897526677c5b68fb199ea31e2c126416","0xeae839784e5f6c79bbaf34b6023a2f62e134ab39","0xa7b5189bca84cd304d8553977c7c614329750d99"]},"fraxtal":{"chainId":252,"eid":30255,"remoteEid":30110,"endpoint":"0x1a44076050125825900e736c501f859c50fe728c","send":"0x377530cda84dfb2673bf4d145dcf0c4d7fdcb5b6","receive":"0x8bc1e36f015b9902b54b1387a4d733cebc2f5a4e","externalDVNs":["0xcce466a522984415bc91338c232d98869193d46e","0xc8b7744afd77c3eecf310383837a07584766a51a","0xa7b5189bca84cd304d8553977c7c614329750d99"]}},"requiredDVNs":4,"reportRequiredDVNs":1,"optionalDVNs":0,"requestDelay":120,"requestDuration":180,"freezerBundleSha256":"78cc3f3a9543ec96904706aeec61612af09412532d9cb9e8b4422bd5bc99ed0e","dependency":"9c741e7f9790639537b1710a203bcdfd73b0b9ac","bridgeFees":{"ethWei":"100000000000000","cydWei":"3000000000000000000","cydxShares":"3000000000000000000","bps":10,"safe":"0x47623c62f281807d615eeb4a2ceee9d97f9d3c49","fraxtalWeth":"0xa8a59d73388d0c4344a7b0ba287ddb654227c38a"}};
const FX_BUNDLE_URL='https://raw.githubusercontent.com/curveyield3/CurveYield-Chain/1529b05d4121c8de550b0acf1db08a39fece8a24/contracts/deployment/fraxtal-hub-artifacts-v2.b64';
const FX_BUNDLE_HASH='0xc1df339ba21134dbd2e9810fe88e54c131e8fb41e5925e719bf0f4191b91eeb4';
const fxPeer=a=>'0x'+word(BigInt(a)),fxZero='0x'+word(0),fxHex=n=>'0x'+word(n);
const fxE=FX_MANIFEST.existing,fxC=FX_MANIFEST.chains;
let fxArtifactCache;
async function fxArtifacts(){
 if(!fxArtifactCache)fxArtifactCache=(async()=>{
  const r=await fetch(FX_BUNDLE_URL);demand(r.ok,'Qualified Fraxtal artifacts unavailable');
  const bytes=Uint8Array.from(atob((await r.text()).trim()),x=>x.charCodeAt(0));
  const content=await new Response(new Blob([bytes]).stream().pipeThrough(new DecompressionStream('gzip'))).text();
  demand(await sha256Text(content)===FX_BUNDLE_HASH,'Qualified Fraxtal artifact checksum mismatch');
  const artifacts=JSON.parse(content);
  demand(artifacts.FraxtalCYDAdapterV1&&artifacts.FraxtalCYDOFTV1,'Fee-enabled Fraxtal artifact bundle is missing expected contracts');
  return artifacts;
 })().catch(e=>{fxArtifactCache=null;throw e});
 return fxArtifactCache;
}
function fxNum(v,bits,positive=false){
 demand(typeof v==='string'&&/^\d+$/.test(v),'Enter explicit decimal integer settings');
 const n=BigInt(v);demand(n>=(positive?1n:0n)&&n<(1n<<BigInt(bits)),'Fraxtal setting out of range');return n.toString();
}
function fxAddress(a){a=ensureAddress(a);demand(a!==SAFE_ZERO,'Zero address is not allowed');return a}
function fxSettings(p){
 const cfg={chains:{},bridgeFees:{...FX_MANIFEST.bridgeFees},requestDelay:fxNum(p.requestDelay,64),requestDuration:fxNum(p.requestDuration,64,true),requestFeeWei:fxNum(p.requestFeeWei,256)};
 for(const n of ['arbitrum','fraxtal']){
  const x=p.chains?.[n]||{};
  cfg.chains[n]={owner:n==='arbitrum'?fxE.arbitrumOwner:fxAddress(x.owner),verifier:fxAddress(x.verifier),confirmations:fxNum(x.confirmations,64,true),dvnFeeWei:fxNum(x.dvnFeeWei,256),executorFeeWei:fxNum(x.executorFeeWei,256),maxMessageSize:fxNum(x.maxMessageSize,32,true)};
  demand(BigInt(cfg.chains[n].confirmations)!==((1n<<64n)-1n),'NIL confirmation count is not a source finality policy');
 }
 return cfg;
}
function fxView(j,more={}){
 if(!j)return {version:FX_MANIFEST.version,phase:'ready',cursor:0,status:'Ready to deploy the qualified Fraxtal CYD/CYDx extension.',...more};
 const {id,phase,cursor,status,config,addresses,receipts,report}=j;
 return {version:FX_MANIFEST.version,id,phase,cursor,status,config,addresses,receipts,report:report||null,pending:j.pending?{id:j.pending.id,chain:j.pending.chain,hash:j.pending.hash||null,nonce:j.pending.nonce||null}:null,...more};
}
const fxRead=(env,n,a,s,args=[])=>fzRead(env,n,a,s,args);
const fxAddrRead=async(env,n,a,s,args=[])=>abiDecode(['address'],await fxRead(env,n,a,s,args))[0];
async function fxEqual(env,n,a,s,args,expected){
 return lower(await fxRead(env,n,a,s,args))===lower(expected);
}
async function fxRuntime(env,n,a,artifact){
 const code=await jobRPC(env,'eth_getCode',[a,'latest'],n);
 demand((code.length-2)/2===artifact.runtimeBytes&&await sha256Text(marketNormalize(code,artifact.refs))===artifact.normalizedSha256,'Qualified runtime mismatch: '+a);
}
async function fxPreflight(env){
 for(const [n,c] of Object.entries(fxC)){
  demand(BigInt(await jobRPC(env,'eth_chainId',[],n))===BigInt(c.chainId),'Incorrect chain: '+n);
  demand(await fxEqual(env,n,c.endpoint,'eid()',[],fxHex(c.eid)),'Endpoint EID mismatch: '+n);
  for(const lib of [c.send,c.receive])demand(await fxEqual(env,n,c.endpoint,'isRegisteredLibrary(address)',[lib],fxHex(1)),'Unregistered library: '+lib);
  for(const dvn of c.externalDVNs)demand(await jobRPC(env,'eth_getCode',[dvn,'latest'],n)!=='0x','Missing required DVN: '+dvn);
 }
 demand(await fxAddrRead(env,'arbitrum',fxE.arbitrumCYDx,'owner()')===fxE.arbitrumOwner,'Existing CYDx governance differs');
 demand(await fxAddrRead(env,'arbitrum',fxE.arbitrumBurner,'cydx()')===fxE.arbitrumCYDx,'Existing Burner differs');
 demand(await fxAddrRead(env,'arbitrum',fxC.arbitrum.endpoint,'delegates(address)',[fxE.arbitrumReporter])===fxE.reporterAdmin,'Existing reporter delegate differs');
 demand(await fxEqual(env,'arbitrum',fxE.arbitrumReporter,'peers(uint32)',[30255],fxZero),'Existing Fraxtal reporter peer is already registered; preserve it');
}
function fxDeploymentSpecs(j){
 const a=j.addresses,s=j.config,steps=[];
 for(const n of ['arbitrum','fraxtal']){
  const c=fxC[n],v=s.chains[n],e=c.remoteEid;
  const add=(key,artifact,types,args)=>steps.push({id:n+'_'+key,chain:n,artifact,types,args});
  add('dvn','CurveYieldDVNV1',['address','address','address','uint32','address','uint256'],[v.owner,c.send,c.receive,e,v.verifier,v.dvnFeeWei]);
  add('executor','CurveYieldExecutorV1',['address','address','uint32','uint256'],[v.owner,c.send,e,v.executorFeeWei]);
  if(n==='arbitrum')add('cydApp','FraxtalCYDAdapterV1',['address','address','address'],[fxE.arbitrumCYD,c.endpoint,v.owner]);
  else add('cydApp','FraxtalCYDOFTV1',['string','string','address','address'],['CurveYield','CYD',c.endpoint,v.owner]);
  add('cydxApp','CurveYieldCYDxFraxtalGatewayV1',['address','address','address','address','uint64','uint64'],[c.endpoint,v.owner,fxE.arbitrumCYDx,fxE.arbitrumBurner,s.requestDelay,s.requestDuration]);
 }
 const c=fxC.fraxtal,v=s.chains.fraxtal;
 steps.push({id:'fraxtal_freezer',chain:'fraxtal',artifact:'SidechainFreezerV4',types:['address','address'],args:[a.fraxtal_cydApp,a.fraxtal_cydx]},
 {id:'fraxtal_burner',chain:'fraxtal',artifact:'FraxtalBurnerV1',types:['address'],args:[a.fraxtal_cydxApp]},
 {id:'fraxtal_reporter',chain:'fraxtal',artifact:'FraxtalFreezerReportSenderV1',types:['address','address','address','address'],args:[c.endpoint,v.owner,a.fraxtal_freezer,fxE.arbitrumReporter]});
 return steps;
}
// Identical Solidity ABI to abi.encode(UlnConfig) and EndpointV2.setConfig(..., SetConfigParam[]).
function fxUln(conf,dvns,opt){
 const count=dvns.length;
 return '0x'+[32,conf,count,opt,0,192,192+32*(1+count),count,...dvns.map(BigInt),0].map(word).join('');
}
function fxSetConfig(app,lib,eid,entries){
 const tuples=entries.map(([type,bytes])=>word(eid)+word(type)+word(96)+word((bytes.length-2)/2)+bytes.slice(2).padEnd(Math.ceil((bytes.length-2)/64)*64,'0'));
 let offset=32*tuples.length;const offsets=tuples.map(t=>{const v=word(offset);offset+=t.length/2;return v});
 return selector('setConfig(address,address,(uint32,uint32,bytes)[])')+word(BigInt(app))+word(BigInt(lib))+word(96)+word(tuples.length)+offsets.join('')+tuples.join('');
}
function fxRouteSpecs(j){
 const a=j.addresses,s=j.config,config=[],activate=[],checks=[];
 function check(n,id,to,sig,args,expected){return {chain:n,id,to,sig,args,expected}}
 function route(n,app,actor,otherApp,send,receive,peer,reportOnly=false){
  const c=fxC[n],v=s.chains[n],other=n==='arbitrum'?'fraxtal':'arbitrum',e=c.remoteEid;
  const dvns=(reportOnly?[a[n+'_dvn']]:[a[n+'_dvn'],...c.externalDVNs]).map(lower).sort();
  const expected=reportOnly?FX_MANIFEST.reportRequiredDVNs:FX_MANIFEST.requiredDVNs;
  demand(dvns.length===expected&&new Set(dvns).size===expected,'Incorrect required DVN set');
  checks.push(check(n,n+' '+app+' delegate',c.endpoint,'delegates(address)',[app],fxPeer(actor)));
  if(app!==fxE.arbitrumReporter&&app!==a.fraxtal_reporter)checks.push(check(n,n+' '+app+' owner',app,'owner()',[],fxPeer(actor)));
  const ex=abiEncode(['uint32','address'],[v.maxMessageSize,a[n+'_executor']]);
  for(const side of ['send','receive']){
   if(side==='send'&&!send||side==='receive'&&!receive)continue;
   const lib=c[side],conf=side==='send'?v.confirmations:s.chains[other].confirmations;
   const label=n+' '+app+' '+side;
   const libChecks=side==='send'?[check(n,label+' library',c.endpoint,'getSendLibrary(address,uint32)',[app,e],fxPeer(lib)),check(n,label+' explicit',c.endpoint,'isDefaultSendLibrary(address,uint32)',[app,e],fxZero)]:[check(n,label+' library',c.endpoint,'getReceiveLibrary(address,uint32)',[app,e],fxPeer(lib)+'0'.repeat(64))];
   const libData=side==='send'?callData('setSendLibrary(address,uint32,address)',[app,e,lib]):callData('setReceiveLibrary(address,uint32,address,uint256)',[app,e,lib,0]);
   config.push({id:label+' library',chain:n,actor,to:c.endpoint,data:libData,checks:libChecks});
   if(side==='receive')checks.push(check(n,label+' no prior grace',c.endpoint,'receiveLibraryTimeout(address,uint32)',[app,e],'0x'+'0'.repeat(128)));
   const explicit=fxUln(conf,dvns,255),effective=fxUln(conf,dvns,0);
   const cfgChecks=[check(n,label+' stored ULN',lib,'getAppUlnConfig(address,uint32)',[app,e],explicit),check(n,label+' effective ULN',lib,'getUlnConfig(address,uint32)',[app,e],effective)];
   if(side==='send')cfgChecks.push(check(n,label+' executor',lib,'getExecutorConfig(address,uint32)',[app,e],ex));
   config.push({id:label+' '+(reportOnly?'1-of-1':'4-of-4')+' ULN',chain:n,actor,to:c.endpoint,data:fxSetConfig(app,lib,e,side==='send'?[[2,explicit],[1,ex]]:[[2,explicit]]),checks:cfgChecks});
  }
  if(peer)activate.push({id:n+' '+app+' peer',chain:n,actor,to:app,data:callData('setPeer(uint32,bytes32)',[e,fxPeer(otherApp)]),checks:[check(n,n+' '+app+' peer',app,'peers(uint32)',[e],fxPeer(otherApp))],protectPeer:true});
 }
 for(const n of ['arbitrum','fraxtal']){
  const c=fxC[n],v=s.chains[n],other=n==='arbitrum'?'fraxtal':'arbitrum';
  for(const key of ['cydApp','cydxApp'])route(n,a[n+'_'+key],v.owner,a[other+'_'+key],true,true,true);
  for(const key of ['dvn','executor']){
   const w=a[n+'_'+key];
   for(const [sig,expected] of [['owner()',fxPeer(v.owner)],['remoteEid()',fxHex(c.remoteEid)],['sendLibrary()',fxPeer(c.send)],['fee()',fxHex(v[key+'FeeWei'])]])checks.push(check(n,n+' '+key+' '+sig,w,sig,[],expected));
  }
  checks.push(check(n,n+' DVN receive library',a[n+'_dvn'],'receiveLibrary()',[],fxPeer(c.receive)),check(n,n+' DVN verifier',a[n+'_dvn'],'verifier()',[],fxPeer(v.verifier)));
 }
 route('fraxtal',a.fraxtal_reporter,s.chains.fraxtal.owner,fxE.arbitrumReporter,true,false,false,true);
 route('arbitrum',fxE.arbitrumReporter,fxE.reporterAdmin,a.fraxtal_reporter,false,true,true,true);
 const n='fraxtal',t=a.fraxtal_cydx,actor=s.chains.fraxtal.owner;
 config.push({id:'Fraxtal CYDx tax recipients',chain:n,actor,to:t,tax:true,checks:[check(n,'Freezer recipient',t,'taxRecipient1()',[],fxPeer(a.fraxtal_freezer)),check(n,'Burner recipient',t,'taxRecipient2()',[],fxPeer(a.fraxtal_burner))]},
 {id:'Fraxtal CYDx exemption terms',chain:n,actor,to:t,data:callData('setRequestTerms(uint256,uint64,uint64)',[s.requestFeeWei,s.requestDelay,s.requestDuration]),checks:[check(n,'request fee',t,'requestFee()',[],fxHex(s.requestFeeWei)),check(n,'request delay',t,'requestDelay()',[],fxHex(s.requestDelay)),check(n,'request duration',t,'requestDuration()',[],fxHex(s.requestDuration))]});
 const fees=s.bridgeFees||FX_MANIFEST.bridgeFees;
 for(const n of ['arbitrum','fraxtal']){
  const actor=s.chains[n].owner,freezer=n==='arbitrum'?fxE.arbitrumFreezer:a.fraxtal_freezer,burner=n==='arbitrum'?fxE.arbitrumBurner:a.fraxtal_burner;
  const token=n==='arbitrum'?fxE.arbitrumCYDx:a.fraxtal_cydx;
  config.push({id:n+' public exemption fee recipient',chain:n,actor,to:token,data:callData('setGasFeeRecipient(address)',[fees.safe]),checks:[check(n,'gas fee recipient',token,'gasFeeRecipient()',[],fxPeer(fees.safe))]});
  for(const [key,flat] of [['cydApp',fees.cydWei],['cydxApp',fees.cydxShares]]){
   const app=a[n+'_'+key],label=n+' '+key;
   config.push({id:label+' bridge fee recipients',chain:n,actor,to:app,data:callData('setBridgeFeeRecipients(address,address)',[freezer,burner]),checks:[check(n,label+' freezer',app,'feeFreezer()',[],fxPeer(freezer)),check(n,label+' burner',app,'feeBurner()',[],fxPeer(burner))]});
   for(const exempt of [fees.safe,burner])config.push({id:label+' fee exemption '+exempt,chain:n,actor,to:app,data:callData('setBridgeFeeExempt(address,bool)',[exempt,true]),checks:[check(n,label+' fee exemption '+exempt,app,'feeExempt(address)',[exempt],fxHex(1))]});
   config.push({id:label+' bridge fee rates',chain:n,actor,to:app,data:callData('setBridgeFees(uint256,uint256,uint16)',[fees.ethWei,flat,fees.bps]),checks:[check(n,label+' ETH fee',app,'bridgeEthFee()',[],fxHex(fees.ethWei)),check(n,label+' flat fee',app,'bridgeFlatTokenFee()',[],fxHex(flat)),check(n,label+' bps',app,'bridgeFeeBps()',[],fxHex(fees.bps))]});
  }
 }
 return {config,activate,checks:[...checks,...config.flatMap(x=>x.checks)]};
}
async function fxChecks(env,checks){
 for(const c of checks)if(!await fxEqual(env,c.chain,c.to,c.sig,c.args,c.expected))return c.id;
 return null;
}
function fxReceiptMatch(tx,t){
 return tx&&lower(tx.from)===t.from&&(tx.to?lower(tx.to):null)===(t.to||null)&&lower(tx.input)===lower(t.data)&&BigInt(tx.value)===BigInt(t.valueWei)&&BigInt(tx.nonce)===BigInt(t.nonce);
}
async function fxSafeTyped(env,n,safe,to,data,valueWei){
 const owners=abiDecode(['address[]'],await fxRead(env,n,safe,'getOwners()'))[0];
 demand(owners.length===1&&BigInt(await fxRead(env,n,safe,'getThreshold()'))===1n,'This Hub panel supports a single-owner Safe; other owner configurations can use the existing unsigned planner.');
 const nonce=BigInt(await fxRead(env,n,safe,'nonce()')).toString();
 const message={to,value:valueWei,data,operation:0,safeTxGas:'0',baseGas:'0',gasPrice:'0',gasToken:SAFE_ZERO,refundReceiver:SAFE_ZERO,nonce};
 const typed={types:{EIP712Domain:[{name:'chainId',type:'uint256'},{name:'verifyingContract',type:'address'}],SafeTx:DEX_SAFE_FIELDS.map((name,i)=>({name,type:DEX_SAFE_TYPES[i]}))},primaryType:'SafeTx',domain:{chainId:fxC[n].chainId,verifyingContract:safe},message};
 const digest=lower(await fxRead(env,n,safe,'getTransactionHash(address,uint256,bytes,uint8,uint256,uint256,uint256,address,address,uint256)',DEX_SAFE_FIELDS.map(k=>message[k])));
 return {typed,digest,owner:lower(owners[0])};
}
async function fxHubStep(storage,p,env,job,safe,dex,market){
 let j=await storage.get(FX_KEY);
 if(p.command==='fraxtal-status')return json(fxView(j));
 const input=p.config||{},mode=input.mode||'deploy';
 const save=async(more={})=>{await storage.put(FX_KEY,j);return json(fxView(j,more))};
 if(!j){
  demand(mode==='deploy','Begin with deployment');const config=fxSettings(input);
  config.bridgeFees.cydxShares=BigInt(await fxRead(env,'curveyield',fxE.canonicalVault,'convertToShares(uint256)',[config.bridgeFees.cydWei])).toString();
  await fxPreflight(env);await fxArtifacts();
  j={id:toHex(crypto.getRandomValues(new Uint8Array(12))).slice(2),phase:'deploy',cursor:0,status:'Deploying qualified artifacts through Hub signer 1.',config,addresses:{},receipts:{},signer:signerIdentity(env,1).address,attempt:0};
  await storage.put(FX_KEY,j);
 }
 if(j.phase==='configured'){
  if(mode!=='activate')return json(fxView(j));
  j.phase='verify-config';j.cursor=0;j.status='Rechecking all library settings before peer activation.';return save({advanced:true});
 }
 if(j.phase==='peers-configured'){
  if(mode!=='report')return json(fxView(j));
  const payer=fxAddress(input.reportPayer),options=ensureData(input.reportOptions);
  demand(options.startsWith('0x0003'),'Use LayerZero Type-3 options');
  j.report={payer,options};j.phase='report';j.cursor=0;return save({advanced:true});
 }
 if(j.phase==='report-sent'){
  const r=j.report, end=BigInt(await jobRPC(env,'eth_blockNumber',[],'arbitrum'));
  const start=BigInt(r.nextBlock);
  if(start<=end){
   const to=end-start>10000n?start+10000n:end;
   const logs=await jobRPC(env,'eth_getLogs',[{address:fxE.arbitrumReporter,fromBlock:hexQty(start),toBlock:hexQty(to),topics:[fzEvent('SnapshotAccepted(uint32,bytes32,uint64,uint256,uint256)'),fxHex(30255),fxPeer(j.addresses.fraxtal_reporter)]}],'arbitrum');
   const event=logs.find(x=>!x.removed&&BigInt('0x'+x.data.slice(2,66))===BigInt(r.nonce));
   if(event){r.acceptedHash=event.transactionHash;j.phase='complete';j.status='Fraxtal snapshot accepted on Arbitrum. Existing reporter publish() must deliver the aggregate to CurveYield.';return save();}
   r.nextBlock=(to+1n).toString();
  }
  j.status='Initial Fraxtal report submitted; awaiting CurveYield-only DVN LayerZero delivery.';return save();
 }
 if(j.phase==='complete')return json(fxView(j));
 let spec,artifact=null,plan=null;
 if(j.phase==='deploy'){
  const specs=fxDeploymentSpecs(j);
  if(j.cursor>=specs.length){j.phase='configure';j.cursor=0;return save({advanced:true})}
  spec=specs[j.cursor];artifact=(await fxArtifacts())[spec.artifact];
  if(!j.pending){
   demand(![job,safe,dex,market].some(x=>x?.phase==='running'),'Another existing deployment is using Hub signer 1; finish its active sequence first.');
   demand(j.signer===signerIdentity(env,1).address,'Hub signer 1 changed');
   const nonce=BigInt(await jobRPC(env,'eth_getTransactionCount',[j.signer,'pending'],spec.chain));
   demand(nonce===BigInt(await jobRPC(env,'eth_getTransactionCount',[j.signer,'latest'],spec.chain)),'Wait for existing Hub signer transaction');
   j.pending={id:spec.id,chain:spec.chain,from:j.signer,to:null,data:artifact.creation+abiEncode(spec.types,spec.args).slice(2),valueWei:'0',nonce:nonce.toString(),expected:dexAddr(j.signer,nonce),kind:'hub'};
   await storage.put(FX_KEY,j);
  }
 }else if(['configure','verify-config','activate'].includes(j.phase)){
  plan=fxRouteSpecs(j);
  if(j.phase==='verify-config'){
   if(j.cursor>=plan.checks.length){j.phase='activate';j.cursor=0;return save({advanced:true})}
   const c=plan.checks[j.cursor];const bad=await fxChecks(env,[c]);
   if(bad){j.phase='configure';j.cursor=0;j.status='Configuration changed: '+bad+'; resume configuration.';return save()}
   j.cursor++;j.status='Readback verified: '+c.id;return save({advanced:true});
  }
  const list=j.phase==='configure'?plan.config:plan.activate;
  if(j.cursor>=list.length){
   j.phase=j.phase==='configure'?'configured':'peers-configured';j.cursor=0;
   j.status=j.phase==='configured'?'Deployment and configuration verified. Activate peers when the DVN and executor can deliver the initial report.':'Reciprocal token peers and reporter peer configured; submit the initial report. Live delivery is not yet verified.';
   return save();
  }
  spec=list[j.cursor];
  if(!j.pending){
   const bad=await fxChecks(env,spec.checks);
   if(!bad){j.cursor++;j.status=spec.id+' already verified.';return save({advanced:true})}
   if(spec.protectPeer)demand(await fxEqual(env,spec.chain,spec.to,'peers(uint32)',[fxC[spec.chain].remoteEid],fxZero),'Unexpected existing peer; preserve it');
   if(spec.tax){
    const r1=BigInt(await fxRead(env,spec.chain,spec.to,'transferTaxRate1()')).toString(),r2=BigInt(await fxRead(env,spec.chain,spec.to,'transferTaxRate2()')).toString();
    spec.data=callData('setTransferTaxes(address,uint16,address,uint16)',[j.addresses.fraxtal_freezer,r1,j.addresses.fraxtal_burner,r2]);
   }
   j.pending={id:spec.id,chain:spec.chain,actor:spec.actor,to:spec.to,data:spec.data,valueWei:'0',kind:'wallet'};
   await storage.put(FX_KEY,j);
  }
 }else if(j.phase==='report'){
  if(!j.pending){
   const t=j.addresses.fraxtal_reporter,r=j.report;
   const quote=abiDecode(['uint256','uint256'],await fxRead(env,'fraxtal',t,'quoteReport(bytes)',[r.options]));
   r.nextBlock=BigInt(await jobRPC(env,'eth_blockNumber',[],'arbitrum')).toString();
   j.pending={id:'Submit initial Fraxtal freezer report',chain:'fraxtal',actor:r.payer,to:t,data:callData('sendReport(bytes)',[r.options]),valueWei:quote[0],kind:'wallet'};
   await storage.put(FX_KEY,j);
  }
 }else throw Error('Unexpected Fraxtal deployment phase: '+j.phase);
 let t=j.pending;j.status=t.id;
 if(t.kind==='hub'){
  if(!t.prepared){
   const nonce=BigInt(await jobRPC(env,'eth_getTransactionCount',[j.signer,'pending'],t.chain));
   demand(nonce===BigInt(await jobRPC(env,'eth_getTransactionCount',[j.signer,'latest'],t.chain)),'Wait for pending Hub transaction');
   if(nonce!==BigInt(t.nonce)){t.nonce=nonce.toString();t.expected=dexAddr(j.signer,nonce)}
   const ready=await handleRoute('/api/v1/tx/prepare','POST',{chain:t.chain,signerIndex:1,transaction:{from:t.from,to:null,data:t.data,valueWei:'0',nonce:t.nonce}},env,'read');
   demand(await sha256Text(marketNormalize(ready.data.simulation.returnData,artifact.refs))===artifact.normalizedSha256,'Simulated qualified runtime differs');
   t.prepared={chain:t.chain,signerIndex:1,transaction:ready.data.intent,intentSha256:ready.data.intentSha256,operationId:'fraxtal-cydx-v1-'+j.id+'-'+j.cursor+'-'+j.attempt};
   await storage.put(FX_KEY,j);
  }
  if(!t.hash){
   const found=await callCoordinator(env,pickChain(env,t.chain),j.signer,{action:'status',chain:t.chain,operationId:t.prepared.operationId,signerAddress:j.signer});
   if(found.data?.txHash)t.hash=found.data.txHash;
   else{const sent=await handleRoute('/api/v1/tx/agent-execute','POST',t.prepared,env,'write');demand(sent.data?.state!=='prebroadcast_failed',sent.data?.lastError?.message||'Hub signing preparation failed');t.hash=sent.data?.txHash;}
   await storage.put(FX_KEY,j);
  }
 }else{
  if(!t.from){
   const code=await jobRPC(env,'eth_getCode',[t.actor,'latest'],t.chain);
   if(code!=='0x'){
    if(!t.safe)t.safe=await fxSafeTyped(env,t.chain,t.actor,t.to,t.data,t.valueWei);
    if(!input.signature)return save({typed:t.safe.typed,typedOwner:t.safe.owner});
    const sig=input.signature;demand(/^0x[0-9a-f]{130}$/i.test(sig),'Expected 65-byte Safe signature');
    let v=parseInt(sig.slice(-2),16);if(v<2)v+=27;demand(v===27||v===28,'Invalid Safe recovery byte');
    const recovered=await jobRPC(env,'eth_call',[{to:SAFE_SENTINEL,data:t.safe.digest+word(v)+sig.slice(2,130)},'latest'],t.chain);
    demand(lower('0x'+recovered.slice(-40))===t.safe.owner,'Safe signature owner mismatch');
    if(BigInt(await fxRead(env,t.chain,t.actor,'nonce()')).toString()!==t.safe.typed.message.nonce){t.safe=null;return save({advanced:true})}
    t.data=callData('execTransaction(address,uint256,bytes,uint8,uint256,uint256,uint256,address,address,bytes)',[...DEX_SAFE_FIELDS.slice(0,9).map(k=>t.safe.typed.message[k]),lower(sig.slice(0,-2)+v.toString(16))]);
    t.to=t.actor;t.from=t.safe.owner;t.valueWei='0';
   }else t.from=t.actor;
   t.nonce=BigInt(await jobRPC(env,'eth_getTransactionCount',[t.from,'pending'],t.chain)).toString();
   await storage.put(FX_KEY,j);
  }
  if(input.hash&&lower(input.hash)!==t.hash){
   demand(/^0x[0-9a-f]{64}$/i.test(input.hash),'Invalid recovery hash');
   const r=await txStatus(env,t.chain,input.hash);
   if(r.transaction)demand(fxReceiptMatch(r.transaction,t),'Recovery hash does not match the exact prepared operation');
   if(t.hash){const old=await txStatus(env,t.chain,t.hash);demand(!old.receipt&&r.transaction,'Prior receipt already mined or replacement not visible')}
   t.hash=lower(input.hash);await storage.put(FX_KEY,j);
  }
  if(!t.hash){
   if(BigInt(await jobRPC(env,'eth_getTransactionCount',[t.from,'pending'],t.chain))!==BigInt(t.nonce)){j.status='Wallet nonce changed; provide the existing transaction hash for '+t.id;return save({recover:true})}
   if(t.safe&&BigInt(await fxRead(env,t.chain,t.actor,'nonce()')).toString()!==t.safe.typed.message.nonce){j.pending=null;return save({advanced:true})}
   const sim=await jobRPC(env,'eth_call',[{from:t.from,to:t.to,data:t.data,value:hexQty(t.valueWei)},'latest'],t.chain);
   if(t.safe)demand(BigInt(sim)===1n,'Safe configuration simulation failed');
   return save({walletTx:{chainId:fxC[t.chain].chainId,from:t.from,to:t.to,data:t.data,value:hexQty(t.valueWei),nonce:hexQty(t.nonce)}});
  }
 }
 if(!t.hash)return save();
 const rec=await txStatus(env,t.chain,t.hash);
 if(!['included','confirmed_by_depth','reverted'].includes(rec.state)){
  j.status=t.id+' · '+rec.state+' · '+t.hash;return save();
 }
 const tx=rec.transaction,rc=rec.receipt;
 demand(fxReceiptMatch(tx,t)&&rc&&lower(tx.blockHash)===lower(rec.canonicalBlockHash),'Canonical receipt does not match exact prepared operation');
 if(rec.state==='reverted'){
  j.receipts[t.id+' reverted '+j.attempt]={hash:t.hash,block:rc.blockNumber};j.pending=null;j.attempt++;j.status=t.id+' reverted; inspect receipt before retrying.';return save({retry:true});
 }
 if(t.kind==='hub'){
  demand(lower(rc.contractAddress)===t.expected,'Unexpected creation address');
  await fxRuntime(env,t.chain,t.expected,artifact);
  j.addresses[spec.id]=t.expected;
  if(spec.id==='fraxtal_cydxApp'){
   const nested=await fxAddrRead(env,'fraxtal',t.expected,'token()');await fxRuntime(env,'fraxtal',nested,(await fxArtifacts()).CurveYieldXTokenExternal);
   demand(await fxAddrRead(env,'fraxtal',nested,'gateway()')===t.expected&&await fxAddrRead(env,'fraxtal',nested,'l1Address()')===fxE.arbitrumCYDx,'Nested CYDx gateway or parent mismatch');
   j.addresses.fraxtal_cydx=nested;
  }
 }else if(spec){
  const bad=await fxChecks(env,spec.checks);demand(!bad,'Post-receipt configuration mismatch: '+bad);
 }
 j.receipts[t.id]={hash:t.hash,nonce:t.nonce,block:rc.blockNumber,...(t.expected?{address:t.expected}:{})};
 if(j.phase==='report'){
  const event=rc.logs.find(l=>lower(l.address)===fxC.fraxtal.endpoint&&lower(l.topics[0])===fzEvent('PacketSent(bytes,bytes,address)'));
  demand(!!event,'Missing LayerZero PacketSent event');
  const packet=abiDecode(['bytes'],event.data)[0].slice(2);
  demand(packet.length>=226&&'0x'+packet.slice(26,90)===fxPeer(j.addresses.fraxtal_reporter)&&'0x'+packet.slice(98,162)===fxPeer(fxE.arbitrumReporter),'Report packet peers differ');
  j.report.nonce=BigInt('0x'+packet.slice(2,18)).toString();j.report.guid='0x'+packet.slice(162,226);j.report.hash=t.hash;j.phase='report-sent';j.status='Initial report sent; awaiting authenticated LayerZero delivery.';
 }else{j.cursor++;j.status=t.id+' verified.'}
 j.pending=null;return save({advanced:true});
}
