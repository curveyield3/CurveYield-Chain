// Production deployment v1 — transaction order and checks from successful Nitro v37.
// This is a receipt-driven deployment runner. It emits the next unsigned intent;
// execution remains with the existing Hub/Safe approval route, never a local key.
// Requires Node/ethers 5.7.2, Python/eth-abi/eth-utils and exact accepted archives.
// See launch-handoff-v19.md. No simulation, compilation or broadcast.
'use strict';
const fs=require('fs'), path=require('path'), os=require('os'), assert=require('assert').strict;
const {execFileSync}=require('child_process');
const {ethers}=require('ethers');
const {BigNumber:BN,utils,Contract}=ethers;
const root=path.resolve(__dirname,'..');
const read=p=>JSON.parse(fs.readFileSync(p,'utf8'));
const write=(p,v)=>{const tmp=p+'.tmp';fs.writeFileSync(tmp,JSON.stringify(v,null,2)+'\n',{mode:0o600});fs.renameSync(tmp,p);};
const same=(a,b,label)=>assert.equal(String(a).toLowerCase(),String(b).toLowerCase(),label);
const eq=(a,b)=>BN.from(a).eq(b);
const min=(a,b)=>BN.from(a).lt(b)?BN.from(a):BN.from(b);
const args={};
for(let i=2;i<process.argv.length;i+=2){assert(process.argv[i].startsWith('--')&&process.argv[i+1]!==undefined,'Expected --name value');args[process.argv[i].slice(2)]=process.argv[i+1];}
const cfgPath=path.resolve(args.config||path.join(root,'bridge/config-v93.json'));
const cfg=read(cfgPath), d=cfg.mainnet.deploymentPreparation, roles=d.roles;
const primary=roles.deploymentSender, safe=roles.parentGovernanceOwner, owner=roles.childInitialChainOwner;
const cap=d.currentFunding.deploymentFeePolicy.fixedMaxFeePerGasWei;
const budget=BN.from(d.currentFunding.deploymentFeePolicy.activeCeilingWei);
const weth=cfg.bridge.weth.parentAssetAddress;
const stateFile=path.resolve(args.state||'mainnet-deployment-receipts.json');
const state=fs.existsSync(stateFile)?read(stateFile):{version:1,chainId:7333,receipts:{},observations:{}};
const save=()=>write(stateFile,state);
const parent=new ethers.providers.JsonRpcProvider(process.env.CY_PARENT_RPC||'https://arb1.arbitrum.io/rpc');
const child=process.env.CY_CHILD_RPC?new ethers.providers.JsonRpcProvider(process.env.CY_CHILD_RPC):null;
const provider=id=>id===42161?parent:child;
const wait=ms=>new Promise(r=>setTimeout(r,ms));
const note=(message,extra={})=>{console.log(JSON.stringify({status:'awaiting',message,...extra},null,2));return null;};
const pending=Symbol('pending');
const halt=(message,extra={})=>{note(message,extra);throw pending;};
const erc=['function balanceOf(address) view returns(uint256)','function allowance(address,address) view returns(uint256)','function name() view returns(string)','function symbol() view returns(string)','function decimals() view returns(uint8)','function totalSupply() view returns(uint256)','function cap() view returns(uint256)','function owner() view returns(address)'];
const call=async(p,to,sig,params=[])=>{const i=new utils.Interface([sig]);const fn=Object.keys(i.functions)[0];return i.decodeFunctionResult(fn,await p.call({to,data:i.encodeFunctionData(fn,params)}))[0];};
const check=async(p,to,sig,expected,params=[])=>same(await call(p,to,sig,params),expected,sig);
const make=(id,chainId,from,to,sig,params=[],value='0')=>({id,chainId,from,to,value:String(value),data:new utils.Interface([sig]).encodeFunctionData(sig.split('(')[0].replace(/^function /,''),params)});
const fees=t=>t.chainId===42161?{...t,type:'2',maxFeePerGasWei:cap,maxPriorityFeePerGasWei:'0'}:t;
const rawReceipt=(p,h)=>p.send('eth_getTransactionReceipt',[h]);
const rawTx=(p,h)=>p.send('eth_getTransactionByHash',[h]);
const receiptNumber=r=>BN.from(r.blockNumber).toNumber();
const receiptHash=r=>r.transactionHash;
const zero=ethers.constants.AddressZero;
const safeABI=new utils.Interface(['function execTransaction(address to,uint256 value,bytes data,uint8 operation,uint256 safeTxGas,uint256 baseGas,uint256 gasPrice,address gasToken,address refundReceiver,bytes signatures) returns(bool)','event ExecutionSuccess(bytes32 txHash,uint256 payment)']);
function primaryPaid(){
  return Object.values(state.receipts).filter(x=>x.intent.chainId===42161&&x.intent.from.toLowerCase()===primary.toLowerCase()&&!x.intent.id.startsWith('smoke:')).reduce((s,x)=>s.add(BN.from(x.receipt.gasUsed).mul(x.receipt.effectiveGasPrice)).add(x.intent.value||'0'),BN.from(0));
}
async function verifyReceipt(t,hash){
  assert(/^0x[0-9a-f]{64}$/i.test(hash),'Transaction hash required');
  const p=provider(t.chainId);assert(p,'Required private child RPC not connected');
  same((await p.getNetwork()).chainId,t.chainId,'receipt network');
  const r=await rawReceipt(p,hash), tx=await rawTx(p,hash);
  assert(r&&tx,'Transaction is not mined; retain pending intent');
  same(r.transactionHash,hash,'receipt hash');same(r.blockHash,tx.blockHash,'receipt block');
  same((await p.getBlock(receiptNumber(r))).hash,r.blockHash,'canonical receipt block');
  assert(eq(r.status,1),'Transaction reverted; diagnose actual failure; do not replay automatically');
  if(t.chainId===42161){assert(eq(tx.type,2)&&eq(tx.maxFeePerGas,cap)&&eq(tx.maxPriorityFeePerGas,0),'Native parent fee fields mismatch');}
  if(t.from.toLowerCase()===safe.toLowerCase()&&t.chainId===42161){
    same(tx.to,safe,'Safe execution target');
    const x=safeABI.decodeFunctionData('execTransaction',tx.input);
    assert(eq(x.operation,0),'Use ordinary Safe CALL execution for this single intent');
    same(x.to,t.to,'Safe inner recipient');same(x.data,t.data,'Safe inner calldata');assert(eq(x.value,t.value||0),'Safe inner value');
    assert(r.logs.some(l=>l.address.toLowerCase()===safe.toLowerCase()&&l.topics[0]===safeABI.getEventTopic('ExecutionSuccess')),'Safe inner execution not successful');
  } else {
    same(tx.from,t.from,'sender');same(tx.to||zero,t.to||zero,'recipient');same(tx.input,t.data,'calldata');
    assert(eq(tx.value,t.value||0),'value mismatch');
    if(t.nonce!==undefined)assert(eq(tx.nonce,t.nonce),'nonce mismatch');
  }
  if(!t.to){assert(r.contractAddress,'Missing created contract');if(t.expected)same(r.contractAddress,t.expected,t.id);assert.notEqual(await p.getCode(r.contractAddress),'0x','missing runtime bytecode');}
  return r;
}
async function action(t){
  t=fees(t);
  const old=state.receipts[t.id];
  if(old){same(old.intent.data,t.data,t.id+' calldata');same(old.intent.from,t.from,t.id+' sender');same(old.intent.to||zero,t.to||zero,t.id+' target');assert(eq(old.intent.value||0,t.value||0),'recorded value mismatch');if(t.nonce!==undefined)assert(eq(old.intent.nonce,t.nonce),'recorded nonce mismatch');return old.receipt;}
  if(state.pending){same(state.pending.id,t.id,'pending intent; record its actual receipt before proceeding');same(state.pending.data,t.data,'pending calldata');same(state.pending.from,t.from,'pending sender');same(state.pending.to||zero,t.to||zero,'pending recipient');assert(eq(state.pending.value||0,t.value||0),'pending value');t=state.pending;}
  else {
    if(t.from.toLowerCase()!==safe.toLowerCase()||t.chainId!==42161){
      const p=provider(t.chainId);assert(p,'Required RPC missing');
      const nonce=await p.getTransactionCount(t.from,'pending');
      if(t.nonce!==undefined)assert.equal(t.nonce,nonce,'Reserved bridge address nonce changed; diagnose before sending');
      else t.nonce=nonce;
    }
    state.pending=t;save();
  }
  const route=t.chainId===42161&&t.from.toLowerCase()===safe.toLowerCase()?'Safe single CALL':t.from.toLowerCase()===primary.toLowerCase()?'Hub signerIndex 1':'designated owner/authorized signer';
  const extra={route,intent:t};
  if(t.chainId===42161&&t.from.toLowerCase()===primary.toLowerCase()&&!t.id.startsWith('smoke:')){
    assert(primaryPaid().lte(budget),'Primary cumulative limit exceeded');
    extra.remainingPrimaryWei=min(budget.sub(primaryPaid()),await parent.getBalance(primary)).toString();
  }
  halt('Prepare the current transaction normally, obtain its existing approval, execute it once and record the mined hash. Do not resubmit an unresolved transaction.',extra);
}
function corePlan(tmp,token,pricer,rollupReceipt){
  const out=path.join(tmp,'core-plan.json');
  const a=[path.join(root,'bridge/prepare-mainnet-v13.py'),'--config',cfgPath,'--output',out];
  if(args.package)a.push('--package',path.resolve(args.package));
  else {assert(args['tokens-archive']&&args['pricer-archive'],'Provide retained token/pricer ZIPs or accepted package');a.push('--tokens-archive',path.resolve(args['tokens-archive']),'--pricer-archive',path.resolve(args['pricer-archive']));}
  if(state.rate)a.push('--activation-rate-wei',state.rate);
  if(token)a.push('--cyd',token);
  if(pricer)a.push('--pricer',pricer);
  if(rollupReceipt){const f=path.join(tmp,'rollup-receipt.json');write(f,rollupReceipt);a.push('--rollup-receipt',f,'--child-deposit-cyd-wei',utils.parseEther('10000').toString());}
  execFileSync(process.env.PYTHON||'python3',a,{stdio:['ignore','ignore','inherit']});
  return read(out);
}
const pick=(p,id)=>{const t=p.transactions.find(t=>t.id===id);assert(t,'Missing core action '+id);return t;};
async function bridgePlan(tmp,input){
  assert(args['evidence-archive'],'Provide exact v37 integrated evidence ZIP');
  const archive=path.resolve(args['evidence-archive']);
  // Stage the exact archived compiler artifacts, not another build. The external
  // UpgradeExecutor creation data is retained in the successful v37 unsigned example.
  const py=[
    'import hashlib,json,pathlib,sys,zipfile',
    'a,p,digest=sys.argv[1:]; p=pathlib.Path(p)',
    'assert hashlib.sha256(pathlib.Path(a).read_bytes()).hexdigest()==digest,"v37 evidence SHA256 mismatch"',
    'with zipfile.ZipFile(a) as z:',
    ' q=json.loads(z.read("evidence/direct-ybb-unsigned-example.json"))',
    ' for n in z.namelist():',
    '  pre="bridge/upstream/build/contracts/"',
    '  if n.startswith(pre) and n.endswith(".json") and not n.endswith(".dbg.json"):',
    '   f=p/"build/contracts"/n[len(pre):]; f.parent.mkdir(parents=True,exist_ok=True); f.write_bytes(z.read(n))',
    ' a=json.loads(z.read("bridge/upstream/build/contracts/@offchainlabs/upgrade-executor/src/UpgradeExecutor.sol/UpgradeExecutor.json"))',
    ' a["bytecode"]=next(t["data"] for t in q["child"] if t["id"]=="executorLogic")',
    ' f=p/"node_modules/@offchainlabs/upgrade-executor/build/contracts/src/UpgradeExecutor.sol/UpgradeExecutor.json"; f.parent.mkdir(parents=True,exist_ok=True); f.write_text(json.dumps(a))',
    ' (p/"accepted-plan.json").write_text(json.dumps(q))'
  ].join('\n');
  execFileSync(process.env.PYTHON||'python3',['-c',py,archive,tmp,d.integratedDirectRollout.artifactSha256],{stdio:'inherit'});
  fs.copyFileSync(path.join(root,'bridge/deploy-direct-ybb-v6.js'),path.join(tmp,'deploy-direct-ybb-v6.js'));
  // Resolve ethers from the same installed dependency as this driver.
  const ethersDir=path.dirname(require.resolve('ethers/package.json'));
  fs.symlinkSync(ethersDir,path.join(tmp,'node_modules/ethers'),'dir');
  const cwd=process.cwd();try{
    process.chdir(tmp);
    const {plan}=require(path.join(tmp,'deploy-direct-ybb-v6.js'));
    const original=read(path.join(tmp,'accepted-plan.json'));
    const q0=await plan(original.input);
    // Artifact/calldata identity readback, not execution or a new simulation.
    for(const side of ['parent','child']){
      same(q0[side].length,original[side].length,'accepted '+side+' length');
      for(let i=0;i<q0[side].length;i++){same(q0[side][i].id,original[side][i].id,'accepted operation order');same(q0[side][i].data,original[side][i].data,'accepted creation/calldata '+q0[side][i].id);}
    }
    same(q0.cloneHash,original.cloneHash,'accepted clone hash');
    return await plan(input);
  }finally{process.chdir(cwd);}
}
async function main(){
  assert.equal(cfg.mainnet.parentChainId,42161);assert.equal(cfg.mainnet.childChainId,7333);assert.equal(state.chainId,7333);
  same((await parent.getNetwork()).chainId,42161,'parent network');
  if(child)same((await child.getNetwork()).chainId,7333,'child network');
  // Validate newly supplied receipts against their durable pending intent before continuing.
  if(args.record){
    assert(state.pending&&state.pending.id===args.record&&args.hash,'Supply a hash for the recorded pending action');
    const t=state.pending, r=await verifyReceipt(t,args.hash);
    assert(!Object.values(state.receipts).some(x=>x.receipt.transactionHash.toLowerCase()===r.transactionHash.toLowerCase()),'Receipt already recorded for another action');
    state.receipts[t.id]={intent:t,receipt:r};delete state.pending;save();
    delete args.record;delete args.hash;
  }
  const tmp=fs.mkdtempSync(path.join(os.tmpdir(),'cy-mainnet-v1-'));
  try{
    let p=corePlan(tmp);
    const cr=await action(pick(p,'cyd')), token=cr.contractAddress;
    const cyd=new Contract(token,erc,parent);
    same(await cyd.name(),'CurveYield','token name');same(await cyd.symbol(),'CYD','token symbol');same(await cyd.decimals(),18,'token decimals');same(await cyd.cap(),utils.parseEther('1000000000'),'token cap');same(await cyd.owner(),safe,'token owner');
    if(!state.receipts.mint)same(await cyd.totalSupply(),0,'zero constructor issuance');
    if(!state.rate){
      if(!args['activation-rate-wei'])halt('Supply the actual activation CYD/ETH rate before preparing pricer creation.');
      assert(BN.from(args['activation-rate-wei']).gt(0),'Positive rate required');state.rate=args['activation-rate-wei'];save();
    }
    p=corePlan(tmp,token);
    const pr=await action(pick(p,'pricer')), pricer=pr.contractAddress;
    await check(parent,pricer,'function owner() view returns(address)',state.receipts['pricer-ownership-transfer']?safe:primary);
    await check(parent,pricer,'function getExchangeRate() view returns(uint256)',state.rate);
    p=corePlan(tmp,token,pricer);
    await action(pick(p,'mint'));same(await cyd.totalSupply(),d.initialMint.amountWei,'initial issuance');
    await action(pick(p,'pricer-ownership-transfer'));await check(parent,pricer,'function owner() view returns(address)',safe);
    // Preserve existing live DeployHelper quote requirement; no full-sequence gas review.
    if(!state.receipts['factory-approval']){
      if(!state.observations.bootstrapAllowance){
        if(!args['bootstrap-allowance-wei'])halt('Confirm the actual pinned DeployHelper bootstrap quote and supply --bootstrap-allowance-wei.',{reference:p.bootstrap.nativeAllowanceWei});
        same(args['bootstrap-allowance-wei'],p.bootstrap.nativeAllowanceWei,'live helper quote versus accepted configuration');
        state.observations.bootstrapAllowance=args['bootstrap-allowance-wei'];save();
      }
      if(!state.receipts['factory-cyd-funding']&&!state.pending){
        state.observations.factoryShortfall=BN.from(p.bootstrap.nativeAllowanceWei).gt(await cyd.balanceOf(primary))?BN.from(p.bootstrap.nativeAllowanceWei).sub(await cyd.balanceOf(primary)).toString():'0';save();
      }
      if(BN.from(state.observations.factoryShortfall||0).gt(0))await action(make('factory-cyd-funding',42161,safe,token,'function transfer(address,uint256)',[primary,state.observations.factoryShortfall]));
      assert((await cyd.balanceOf(primary)).gte(p.bootstrap.nativeAllowanceWei),'Insufficient factory CYD funding');
    }
    await action(pick(p,'factory-approval'));
    if(!state.receipts.createRollup)same(await cyd.allowance(primary,d.rollupParameters.factory),p.bootstrap.nativeAllowanceWei,'factory allowance');
    const rr=await action(pick(p,'createRollup'));
    p=corePlan(tmp,token,pricer,rr);const g=p.receiptDerived;
    await check(parent,g.rollup,'function chainId() view returns(uint64)',7333);
    await check(parent,g.bridge,'function nativeToken() view returns(address)',token);
    await check(parent,g.rollup,'function stakeToken() view returns(address)',token);
    await check(parent,g.sequencerInbox,'function feeTokenPricer() view returns(address)',pricer);
    const manifest=path.resolve(args.manifest||'mainnet-launch-v1.json');
    write(manifest,p);
    // v37 transferred 60,000 CYD to the batch poster. Real private validation
    // additionally needs the configured validator funding; never duplicate balances.
    for(const [id,who,target] of [['batch-poster-cyd-funding',roles.batchPoster,utils.parseEther('60000')],['validator-cyd-funding',roles.privateValidator,BN.from(d.rollupParameters.baseStake).add(d.rollupParameters.miniStakeValues.reduce((a,b)=>a.add(b),BN.from(0)))]]) {
      if(state.observations[id]===undefined){const b=await cyd.balanceOf(who);state.observations[id]=target.gt(b)?target.sub(b).toString():'0';save();}
      if(BN.from(state.observations[id]).gt(0))await action(make(id,42161,safe,token,'function transfer(address,uint256)',[who,state.observations[id]]));
    }
    if(!child)halt('Use the receipt-derived manifest with the existing mainnet-startup profile and config v93; fund operator ETH as required; connect authenticated CY_CHILD_RPC before continuing.',{manifest});
    const amount=utils.parseEther('10000');
    if(state.observations.childFunding===undefined){const b=await cyd.balanceOf(primary);state.observations.childFunding=amount.gt(b)?amount.sub(b).toString():'0';save();}
    if(BN.from(state.observations.childFunding).gt(0))await action(make('child-deposit-funding',42161,safe,token,'function transfer(address,uint256)',[primary,state.observations.childFunding]));
    await action(pick(p,'child-deposit-approval'));
    if(!state.observations.nativeBefore){state.observations.nativeBefore={parent:(await cyd.balanceOf(primary)).toString(),bridge:(await cyd.balanceOf(g.bridge)).toString(),child:(await child.getBalance(primary)).toString()};save();}
    const dep=await action(pick(p,'child-deposit'));
    const pre=state.observations.nativeBefore;
    if(!state.observations.nativeCredit){
      const blockTag=receiptNumber(dep);
      same(BN.from(pre.parent).sub(await cyd.balanceOf(primary,{blockTag})),amount,'parent native deposit debit');
      same((await cyd.balanceOf(g.bridge,{blockTag})).sub(pre.bridge),amount,'bridge native deposit credit');
      let after=await child.getBalance(primary);for(let i=0;i<60&&!after.sub(pre.child).eq(amount);i++){await wait(2000);after=await child.getBalance(primary);}
      same(after.sub(pre.child),amount,'native CYD credit');state.observations.nativeCredit=amount.toString();save();
    }
    const ib=new Contract(g.inbox,['function bridge() view returns(address)','function getProxyAdmin() view returns(address)'],parent);
    const parentProxyAdmin=await ib.getProxyAdmin(),parentExecutor=await call(parent,g.rollup,'function owner() view returns(address)');
    await check(parent,parentProxyAdmin,'function owner() view returns(address)',parentExecutor);same(await ib.bridge(),g.bridge,'actual receipt-derived bridge');
    if(!state.bridgeInput){state.bridgeInput={parentSender:primary,childSender:primary,parentNonce:await parent.getTransactionCount(primary,'pending'),childNonce:await child.getTransactionCount(primary,'pending'),inbox:g.inbox,parentProxyAdmin,parentExecutor,childOwner:owner};save();}
    const q=await bridgePlan(tmp,state.bridgeInput);
    for(const side of ['parent','child'])for(const t of q[side])await action({...t,id:'bridge:'+side+':'+t.id,chainId:side==='parent'?42161:7333});
    const P=q.addresses.parent,C=q.addresses.child,inbox=g.inbox;
    // Original v37 deployAndVerify readbacks, unchanged.
    for(const [gateway,counterpart] of [[P.standard,C.standard],[P.custom,C.custom]]){
      await check(parent,gateway,'function counterpartGateway() view returns(address)',counterpart);
      await check(parent,gateway,'function router() view returns(address)',P.router);
      await check(parent,gateway,'function inbox() view returns(address)',inbox);
      await check(parent,gateway,'function masterVaultFactory() view returns(address)',P.vaultFactory);
      await check(parent,gateway,'function owner() view returns(address)',parentExecutor);
    }
    await check(parent,P.router,'function owner() view returns(address)',parentExecutor);
    await check(parent,P.router,'function defaultGateway() view returns(address)',P.standard);
    await check(parent,P.router,'function counterpartGateway() view returns(address)',C.router);
    await check(parent,P.vaultFactory,'function gatewayRouter() view returns(address)',P.router);
    await check(child,C.router,'function counterpartGateway() view returns(address)',P.router);
    await check(child,C.router,'function defaultGateway() view returns(address)',C.standard);
    await check(child,C.standard,'function counterpartGateway() view returns(address)',P.standard);
    await check(child,C.custom,'function counterpartGateway() view returns(address)',P.custom);
    await check(child,C.standard,'function beaconProxyFactory() view returns(address)',C.beaconFactory);
    await check(child,C.beaconFactory,'function cloneableProxyHash() view returns(bytes32)',q.cloneHash);
    await check(child,C.beacon,'function owner() view returns(address)',C.executor);
    await check(child,C.proxyAdmin,'function owner() view returns(address)',C.executor);
    const predicted=await call(parent,P.standard,'function calculateL2TokenAddress(address) view returns(address)',[weth]);
    await check(child,C.standard,'function calculateL2TokenAddress(address) view returns(address)',predicted,[weth]);
    const wr=await action(pick(p,'wrapped-native'));
    await check(child,wr.contractAddress,'function symbol() view returns(string)','wCYD');
    if(!state.receipts['child-fee']){
      if(state.observations.ownerFunding===undefined){
        const b=await child.getBalance(owner);
        if(!args['child-owner-funding-wei']&&b.isZero())halt('Designated child owner needs native CYD for the fee-setting transaction; supply the actual required funding via --child-owner-funding-wei.');
        state.observations.ownerFunding=BN.from(args['child-owner-funding-wei']||0).toString();assert(BN.from(state.observations.ownerFunding).gte(0),'Nonnegative owner funding required');save();
      }
      if(BN.from(state.observations.ownerFunding).gt(0))await action({id:'child-owner-funding',chainId:7333,from:primary,to:owner,data:'0x',value:state.observations.ownerFunding});
    }
    const fee=await action(pick(p,'child-fee')), floor=BN.from(cfg.gasToken.executionFee.initialMinimumWeiPerGas);
    for(let i=0;i<30&&!(await child.getGasPrice()).gte(floor);i++)await wait(2000);
    assert((await child.getGasPrice()).gte(floor),'Native fee floor not reflected in RPC gas quote; diagnose actual chain, do not repeat deployment');
    state.deployment={rollup:g,bridge:q.addresses,wrappedNative:wr.contractAddress,feeConfigHash:receiptHash(fee)};save();
    // Exact v37 positive WETH exercise. Its 0.12 ETH principal and operational
    // fees are outside the primary deployment gas allocation. Use an explicitly
    // approved funded account, never spend the designated deployment gas reserve.
    if(!state.smokeSender){
      if(!args['smoke-sender'])halt('Deployment/configuration receipts verified. To execute the original 0.12 WETH smoke, designate the existing separately funded authorized smoke account with --smoke-sender.',{deployment:state.deployment,primaryPaidWei:primaryPaid().toString()});
      state.smokeSender=utils.getAddress(args['smoke-sender']);assert.notEqual(state.smokeSender.toLowerCase(),primary.toLowerCase(),'Do not spend the primary deployment gas reserve on the WETH principal');save();
    }
    const user=state.smokeSender, amt=utils.parseEther('0.12');
    const asset=new Contract(weth,erc,parent);
    const ct=new Contract(predicted,erc,child);
    const vault=await call(parent,P.vaultFactory,'function calculateVaultAddress(address) view returns(address)',[weth]);
    if(!state.observations.smokeBefore){
      state.observations.smokeBefore={received:(await child.getCode(predicted)==='0x'?'0':(await ct.balanceOf(user)).toString()),assets:(await asset.balanceOf(vault)).toString(),shares:(await parent.getCode(vault)==='0x'?'0':(await new Contract(vault,erc,parent).balanceOf(P.standard)).toString())};save();
    }
    await action(make('smoke:wrap',42161,user,weth,'function deposit()',[],amt));
    await action(make('smoke:weth-approve',42161,user,weth,'function approve(address,uint256)',[P.standard,amt]));
    if(!state.observations.smokePrice){state.observations.smokePrice=(await child.getGasPrice()).mul(2).toString();save();}
    const limit=BN.from(3000000),price=BN.from(state.observations.smokePrice),totalFee=limit.mul(price).mul(2);
    await action(make('smoke:fee-approve',42161,user,token,'function approve(address,uint256)',[P.standard,totalFee]));
    await check(parent,P.router,'function getGateway(address) view returns(address)',P.standard,[weth]);
    await check(child,C.router,'function getGateway(address) view returns(address)',C.standard,[weth]);
    const data=utils.defaultAbiCoder.encode(['uint256','bytes','uint256'],[0,'0x',totalFee]);
    const sr=await action(make('smoke:deposit',42161,user,P.router,'function outboundTransferCustomRefund(address,address,address,uint256,uint256,uint256,bytes)',[weth,user,user,amt,limit,price,data]));
    const before=state.observations.smokeBefore;let received=BN.from(0);
    for(let i=0;i<90;i++){if(await child.getCode(predicted)!=='0x'){received=(await ct.balanceOf(user)).sub(before.received);if(received.eq(amt))break;}await wait(2000);}
    same(received,amt,'actual child bridge mint');await check(parent,vault,'function asset() view returns(address)',weth);await check(parent,vault,'function targetAllocationWad() view returns(uint256)',0);
    same((await asset.balanceOf(vault)).sub(before.assets),amt,'parent vault asset credit');
    same((await new Contract(vault,erc,parent).balanceOf(P.standard)).sub(before.shares),amt,'gateway share credit');
    state.smoke={hash:receiptHash(sr),amount:amt.toString(),received:received.toString(),vault,childToken:predicted};save();
    console.log(JSON.stringify({status:'verified-v37-deployment-and-smoke',deployment:state.deployment,smoke:state.smoke,primaryPaidWei:primaryPaid().toString(),note:'Private active validator confirmation and real handoff remain separately verified by existing production startup workflow.'},null,2));
  }finally{fs.rmSync(tmp,{recursive:true,force:true});}
}
main().catch(e=>{if(e!==pending){console.error(e.message);process.exitCode=1;}});
