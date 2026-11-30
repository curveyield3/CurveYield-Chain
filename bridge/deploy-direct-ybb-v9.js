// Direct YBB deployment v9. Preserve v8 checks; size the local fee-activation transaction from its preceding actual receipt.
// Run from the pinned bridge/upstream directory after yarn build.
// CLI: local fork only. Exported plan() creates unsigned transactions for actual deployment.
const fs = require('fs');
const assert = require('assert').strict;
const { ethers } = require('ethers');
const path = require('path');
const { BigNumber: BN, Contract, ContractFactory, utils, constants } = ethers;
const dead = '0x000000000000000000000000000000000000dEaD';
const zero = constants.AddressZero;
const same = (a,b,label) => assert.equal(String(a).toLowerCase(),String(b).toLowerCase(),label);
const addr = (from,nonce) => utils.getContractAddress({from,nonce});
const alias = a => utils.getAddress(utils.hexZeroPad(BN.from(a).add('0x1111000000000000000000000000000000001111').mod(BN.from(2).pow(160)).toHexString(),20));
async function load() {
  const names = ['L1OrbitGatewayRouter','L1OrbitYbbERC20Gateway','L1OrbitYbbCustomGateway','MasterVaultFactory','MasterVault','TransparentUpgradeableProxy','ProxyAdmin','L2GatewayRouter','L2ERC20Gateway','L2CustomGateway','StandardArbERC20','UpgradeableBeacon','BeaconProxyFactory','ClonableBeaconProxy','ArbMulticall2'];
  const root=path.resolve('build/contracts');
  const files=[];
  function walk(dir){for(const e of fs.readdirSync(dir,{withFileTypes:true})){const p=path.join(dir,e.name);if(e.isDirectory()){if(e.name!=='build-info')walk(p);}else if(e.name.endsWith('.json')&&!e.name.endsWith('.dbg.json'))files.push(p);}}
  walk(root);
  const entries=names.map(n=>{const matches=files.filter(p=>path.basename(p)===n+'.json');assert.equal(matches.length,1,'artifact '+n);const a=JSON.parse(fs.readFileSync(matches[0],'utf8'));assert.equal(a.contractName,n);assert(/^0x[0-9a-f]+$/i.test(a.bytecode),'unlinked/empty artifact '+n);return [n,a];});
  entries.push(['UpgradeExecutor',require('@offchainlabs/upgrade-executor/build/contracts/src/UpgradeExecutor.sol/UpgradeExecutor.json')]);
  return Object.fromEntries(entries);
}
async function plan(input) {
  const a=await load();
  const {parentSender,childSender,parentNonce,childNonce,inbox,parentProxyAdmin,parentExecutor,childOwner}=input;
  for(const x of [parentSender,childSender,inbox,parentProxyAdmin,parentExecutor,childOwner]) assert(utils.isAddress(x)&&x!==zero,'nonzero address required');
  assert(Number.isSafeInteger(parentNonce)&&Number.isSafeInteger(childNonce),'explicit nonces required');
  const p=[], c=[], P={}, C={};
  const enc=(name,sig,args)=>new utils.Interface(a[name].abi).encodeFunctionData(sig,args);
  const create=(list,from,start,out,id,name,args=[])=>{
    const nonce=start+list.length;
    const data=new ContractFactory(a[name].abi,a[name].bytecode).getDeployTransaction(...args).data;
    const expected=addr(from,nonce);
    out[id]=expected;
    list.push({id,artifact:name,from,nonce,data,value:'0',expected});
  };
  const call=(list,from,start,id,to,name,sig,args)=>list.push({id,from,nonce:start+list.length,to,data:enc(name,sig,args),value:'0'});
  const pd=(id,name,args=[])=>create(p,parentSender,parentNonce,P,id,name,args);
  const cd=(id,name,args=[])=>create(c,childSender,childNonce,C,id,name,args);
  const cc=(id,to,name,sig,args)=>call(c,childSender,childNonce,id,to,name,sig,args);
  const pp=(id,logic,name,sig,args)=>pd(id,'TransparentUpgradeableProxy',[logic,parentProxyAdmin,enc(name,sig,args)]);
  // Parent code is deployed exactly once. No placeholder child code on parent.
  pd('routerLogic','L1OrbitGatewayRouter');
  pd('standardLogic','L1OrbitYbbERC20Gateway');
  pd('customLogic','L1OrbitYbbCustomGateway');
  pd('vaultFactoryLogic','MasterVaultFactory');
  pd('vaultLogic','MasterVault');
  // Predict the four parent proxy addresses. Constructor initialization is atomic.
  const pr=addr(parentSender,parentNonce+p.length), ps=addr(parentSender,parentNonce+p.length+1),
        pc=addr(parentSender,parentNonce+p.length+2), pv=addr(parentSender,parentNonce+p.length+3);
  // Child deployment and governance. Match upstream proxy/beacon ownership.
  cd('proxyAdmin','ProxyAdmin');
  cd('executorLogic','UpgradeExecutor');
  cd('routerLogic','L2GatewayRouter');
  cd('standardLogic','L2ERC20Gateway');
  cd('customLogic','L2CustomGateway');
  cd('tokenLogic','StandardArbERC20');
  cd('beacon','UpgradeableBeacon',[C.tokenLogic]);
  cd('beaconFactory','BeaconProxyFactory');
  cc('initBeaconFactory',C.beaconFactory,'BeaconProxyFactory','initialize',[C.beacon]);
  const ce=addr(childSender,childNonce+c.length), cr=addr(childSender,childNonce+c.length+1),
        cs=addr(childSender,childNonce+c.length+2), cx=addr(childSender,childNonce+c.length+3);
  const cp=(id,logic,name,sig,args)=>cd(id,'TransparentUpgradeableProxy',[logic,C.proxyAdmin,enc(name,sig,args)]);
  cp('executor',C.executorLogic,'UpgradeExecutor','initialize',[ce,[childOwner,alias(parentExecutor)]]);
  cp('router',C.routerLogic,'L2GatewayRouter','initialize',[pr,cs]);
  cp('standard',C.standardLogic,'L2ERC20Gateway','initialize',[ps,cr,C.beaconFactory]);
  cp('custom',C.customLogic,'L2CustomGateway','initialize',[pc,cr]);
  // Lock the same child logic instances as the upstream deployer.
  // UpgradeExecutor constructor already disables initialization.
  cc('lockRouterLogic',C.routerLogic,'L2GatewayRouter','initialize',[dead,dead]);
  cc('lockStandardLogic',C.standardLogic,'L2ERC20Gateway','initialize',[dead,dead,dead]);
  cc('lockCustomLogic',C.customLogic,'L2CustomGateway','initialize',[dead,dead]);
  cc('transferBeacon',C.beacon,'UpgradeableBeacon','transferOwnership',[ce]);
  cc('transferProxyAdmin',C.proxyAdmin,'ProxyAdmin','transferOwnership',[ce]);
  cd('multicall','ArbMulticall2');
  const cloneHash=utils.keccak256(a.ClonableBeaconProxy.bytecode);
  pp('router',P.routerLogic,'L1OrbitGatewayRouter','initialize',[parentExecutor,ps,zero,cr,inbox]);
  pp('standard',P.standardLogic,'L1OrbitYbbERC20Gateway','initialize(address,address,address,bytes32,address,address,address)',[cs,pr,inbox,cloneHash,C.beaconFactory,pv,parentExecutor]);
  pp('custom',P.customLogic,'L1OrbitYbbCustomGateway','initialize(address,address,address,address,address)',[cx,pr,inbox,parentExecutor,pv]);
  pp('vaultFactory',P.vaultFactoryLogic,'MasterVaultFactory','initialize',[P.vaultLogic,parentExecutor,pr]);
  // Upstream initializes the non-YBB router logic with dummy addresses.
  call(p,parentSender,parentNonce,'lockRouterLogic',P.routerLogic,'L1OrbitGatewayRouter','initialize',[dead,dead,dead,dead,dead]);
  same(P.router,pr,'parent router prediction');same(P.standard,ps,'parent standard prediction');
  same(P.custom,pc,'parent custom prediction');same(P.vaultFactory,pv,'parent vault prediction');
  same(C.executor,ce,'child executor prediction');same(C.router,cr,'child router prediction');
  same(C.standard,cs,'child standard prediction');same(C.custom,cx,'child custom prediction');
  for(const t of p) { t.type='2'; t.maxFeePerGasWei='22047145'; t.maxPriorityFeePerGasWei='0'; }
  return {input,parent:p,child:c,addresses:{parent:P,child:C},cloneHash};
}
async function runFork() {
  const parent=new ethers.providers.JsonRpcProvider('http://127.0.0.1:18545');
  const child=new ethers.providers.JsonRpcProvider('http://127.0.0.1:18546');
  assert.equal((await parent.getNetwork()).chainId,42161);
  assert.equal((await child.getNetwork()).chainId,7333);
  // These methods are local Anvil-only. Never use a production endpoint or key.
  await parent.send('anvil_nodeInfo',[]);await child.send('anvil_nodeInfo',[]);
  const ps=parent.getSigner(0),cs=child.getSigner(0);
  const inbox=utils.getAddress('0xda901334bccf813e4b1e13dcebd8bb58a1668448');
  const ib=new Contract(inbox,['function bridge() view returns(address)','function getProxyAdmin() view returns(address)'],parent);
  const bridge=new Contract(await ib.bridge(),['function rollup() view returns(address)','function nativeToken() view returns(address)'],parent);
  const rollup=new Contract(await bridge.rollup(),['function owner() view returns(address)'],parent);
  const parentProxyAdmin=await ib.getProxyAdmin(),parentExecutor=await rollup.owner();
  const admin=new Contract(parentProxyAdmin,['function owner() view returns(address)'],parent);
  same(await admin.owner(),parentExecutor,'existing proxy admin owner');
  assert.notEqual(await bridge.nativeToken(),zero,'custom gas rollup fixture');
  const parentSender=await ps.getAddress(), childSender=await cs.getAddress();
  const q=await plan({parentSender,childSender,parentNonce:await ps.getTransactionCount(),childNonce:await cs.getTransactionCount(),inbox,parentProxyAdmin,parentExecutor,childOwner:childSender});
  return deployAndVerify(q,ps,cs,parent,child,'0x82aF49447D8a07e3bd95BD0d56f35241523fBab1');
}
async function deployAndVerify(q,ps,cs,parent,child,weth) {
  const {inbox,parentExecutor}=q.input;
  const receipts={parent:[],child:[]};
  const execute=async (list,signer,provider,side)=>{
    for(const t of list) {
      const fees=side==='parent' && process.env.CYD_LIVE_FORK==='1' ? {type:2,maxFeePerGas:t.maxFeePerGasWei,maxPriorityFeePerGas:t.maxPriorityFeePerGasWei} : {};
      const tx=await signer.sendTransaction({to:t.to,data:t.data,nonce:t.nonce,value:t.value,...fees});
      if(Object.keys(fees).length) {same(tx.type,2,'parent type');same(tx.maxFeePerGas,fees.maxFeePerGas,'native parent fee cap');same(tx.maxPriorityFeePerGas,0,'priority fee');}
      const r=await tx.wait();
      assert.equal(r.status,1,t.id);
      if(t.expected) {same(r.contractAddress,t.expected,t.id);assert.notEqual(await provider.getCode(t.expected),'0x',t.id);}
      receipts[side].push({id:t.id,hash:r.transactionHash,gasUsed:r.gasUsed.toString(),effectiveGasPrice:r.effectiveGasPrice.toString(),address:r.contractAddress||t.to});
      console.log(side,t.id,r.gasUsed.toString());
      fs.writeFileSync(process.env.YBB_EVIDENCE+'/direct-ybb-receipts.json',JSON.stringify(receipts,null,2));
    }
  };
  await execute(q.parent,ps,parent,'parent');
  await execute(q.child,cs,child,'child');
  const P=q.addresses.parent,C=q.addresses.child;
  const read=async (provider,to,sig,args=[])=>{const i=new utils.Interface([sig]);const fn=Object.keys(i.functions)[0];return i.decodeFunctionResult(fn,await provider.call({to,data:i.encodeFunctionData(fn,args)}))[0];};
  const check=async(provider,to,sig,expected,args=[])=>same(await read(provider,to,sig,args),expected,sig);
  for(const [gateway,counterpart] of [[P.standard,C.standard],[P.custom,C.custom]]) {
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
  const predicted=await read(parent,P.standard,'function calculateL2TokenAddress(address) view returns(address)',[weth]);
  await check(child,C.standard,'function calculateL2TokenAddress(address) view returns(address)',predicted,[weth]);
  const sum=side=>receipts[side].reduce((n,r)=>n.add(r.gasUsed),BN.from(0));
  const report={scope:(await parent.getNetwork()).chainId===42161?(process.env.CYD_LIVE_FORK==='1'?'Arbitrum One live-state Anvil fork and receipt-derived Nitro child':'Arbitrum One live-state Anvil fork and separate local EVM child'):'Disposable local Nitro parent and newly created CYD Nitro child; direct deployment and configuration',forkBlock:process.env.YBB_FORK_BLOCK,upstream:'353bdb157f5b0e0300397406b140866782dfb183',parentGas:sum('parent').toString(),childGas:sum('child').toString(),priorParentBridgeGas:'62209877',parentGasSaved:BN.from('62209877').sub(sum('parent')).toString(),quoteWei:process.env.YBB_GAS_PRICE,estimatedParentExecutionWei:process.env.YBB_GAS_PRICE?sum('parent').mul(process.env.YBB_GAS_PRICE).toString():null,addresses:q.addresses,receipts,checks:'all deployment, counterpart, router, ownership and token-address checks passed'};
  fs.writeFileSync(process.env.YBB_EVIDENCE+'/direct-ybb-gas.json',JSON.stringify(report,null,2));
  fs.writeFileSync(process.env.YBB_EVIDENCE+'/direct-ybb-unsigned-example.json',JSON.stringify(q,null,2));
  console.log('DIRECT_YBB_RESULT '+JSON.stringify(report));
  return report;
}
async function runNitro() {
  const read=p=>JSON.parse(fs.readFileSync(p,'utf8'));
  const ev=process.env.CYD_EVIDENCE;
  const g=read(path.join(ev,'cyd-local-genesis.json'));
  const a=read(path.join(process.env.CYD_LOCAL_DIR,'deployment-account.private.json'));
  const fork=process.env.CYD_LIVE_FORK==='1';
  const parent=new ethers.providers.JsonRpcProvider(fork?'http://127.0.0.1:18545':'http://127.0.0.1:8547');
  const child=new ethers.providers.JsonRpcProvider('http://127.0.0.1:8649');
  assert.equal((await parent.getNetwork()).chainId,fork?42161:412346);
  assert.equal((await child.getNetwork()).chainId,fork?7333:333334);
  if(fork) await parent.send('anvil_nodeInfo',[]);
  const ps=new ethers.Wallet(a.key,parent),cs=new ethers.Wallet(a.key,child);
  const owner=fork?new ethers.Wallet(a.childOwnerKey,child):cs;
  const parentFees=fork?{type:2,maxFeePerGas:'22047145',maxPriorityFeePerGas:0}:{};
  const inbox=g.inbox;
  const ib=new Contract(inbox,['function bridge() view returns(address)','function getProxyAdmin() view returns(address)'],parent);
  const parentProxyAdmin=await ib.getProxyAdmin();
  const rollup=new Contract(g.rollup,['function owner() view returns(address)'],parent);
  const parentExecutor=await rollup.owner();
  same(await new Contract(parentProxyAdmin,['function owner() view returns(address)'],parent).owner(),parentExecutor,'proxyAdmin owner');
  same(await ib.bridge(),g.bridge,'actual receipt-derived bridge');
  const weth=process.env.PARENT_WETH_OVERRIDE;
  assert(utils.isAddress(weth),'local WETH');
  const q=await plan({parentSender:ps.address,childSender:cs.address,parentNonce:await ps.getTransactionCount('pending'),childNonce:await cs.getTransactionCount('pending'),inbox,parentProxyAdmin,parentExecutor,childOwner:owner.address});
  const report=await deployAndVerify(q,ps,cs,parent,child,weth);
  // Complete bootstrap before changing gas denomination per unit. Do not estimate a
  // creation transaction across a base-fee transition.
  const artifact=read(process.env.WCYD_ARTIFACT);
  const wrapped=await new ContractFactory(artifact.abi,artifact.bytecode.object,cs).deploy();
  const wr=await wrapped.deployTransaction.wait();assert.equal(wr.status,1);
  if(fork) {
    same(await wrapped.symbol(),'wCYD','native wrapper symbol');
    const fund=await (await cs.sendTransaction({to:owner.address,value:utils.parseEther('100')})).wait();
    assert.equal(fund.status,1,'child owner funding');
  }
  const floor=BN.from('3000000000000');
  const fee=await (await new Contract('0x0000000000000000000000000000000000000070',['function setMinimumL2BaseFee(uint256)'],owner).setMinimumL2BaseFee(floor)).wait();
  assert.equal(fee.status,1);
  if(fork) {
    // Nitro only recalculates its active base fee at block start. A quiet
    // rehearsal can stop producing blocks after the last delayed report.
    // Keep the actual setter, native pricing algorithm and original assertion.
    const gasInfo=new Contract('0x000000000000000000000000000000000000006c',['function getMinimumGasPrice() view returns(uint256)'],child);
    same(await gasInfo.getMinimumGasPrice(),floor,'configured minimum fee readback');
    const samples=[];
    for(let i=0;i<20;i++) {
      const quote=await child.getGasPrice();
      samples.push({block:await child.getBlockNumber(),quote:quote.toString(),minimum:(await gasInfo.getMinimumGasPrice()).toString()});
      fs.writeFileSync(path.join(ev,'child-fee-activation.json'),JSON.stringify(samples,null,2));
      if(quote.gte(floor))break;
      // The configured minimum already affects estimation, but admission
      // still charges parent-data gas at the previous active quote.
      // The preceding successful setter receipt supplies a conservative
      // gas allowance for this empty-data local transaction.
      const tick=await (await cs.sendTransaction({to:cs.address,value:0,type:2,maxFeePerGas:floor.mul(2),maxPriorityFeePerGas:0,gasLimit:fee.gasUsed.mul(5).div(4)})).wait();
      assert.equal(tick.status,1,'native fee activation transaction');
      samples[samples.length-1].advanceHash=tick.transactionHash;
      fs.writeFileSync(path.join(ev,'child-fee-activation.json'),JSON.stringify(samples,null,2));
    }
  }
  for(let i=0;i<30&&!(await child.getGasPrice()).gte(floor);i++)await new Promise(r=>setTimeout(r,2000));
  assert((await child.getGasPrice()).gte(floor),'new child fee floor not reflected in RPC gas quote');
  const info={parent:report.addresses.parent,child:report.addresses.child,w:{address:wrapped.address,hash:wr.transactionHash},feeConfigHash:fee.transactionHash,childDeploymentEnd:await child.getBlockNumber(),parentDeploymentEnd:await parent.getBlockNumber()};
  fs.writeFileSync(path.join(ev,'deployment-bridge.json'),JSON.stringify(info,null,2));
  // Positive bridge deposit using actual new Nitro rollup, not mocked messages.
  const amt=utils.parseEther('0.12'), P=info.parent,C=info.child;
  const done=async tx=>{const r=await (await tx).wait();assert.equal(r.status,1);return r;};
  const asset=new Contract(weth,['function deposit() payable','function approve(address,uint256) returns(bool)','function balanceOf(address) view returns(uint256)'],ps);
  await done(asset.deposit({value:amt,...parentFees}));await done(asset.approve(P.standard,amt,parentFees));
  const feeToken=new Contract(g.nativeToken,['function approve(address,uint256) returns(bool)'],ps);
  const gasLimit=BN.from(3000000);
  const price=(await child.getGasPrice()).mul(2);
  const totalFee=gasLimit.mul(price).mul(2);
  await done(feeToken.approve(P.standard,totalFee,parentFees));
  const router=new Contract(P.router,['function outboundTransferCustomRefund(address,address,address,uint256,uint256,uint256,bytes) payable returns(bytes)','function calculateL2TokenAddress(address) view returns(address)','function getGateway(address) view returns(address)'],ps);
  const childRouter=new Contract(C.router,['function getGateway(address) view returns(address)'],child);
  same(await router.getGateway(weth),P.standard,'parent WETH route');
  same(await childRouter.getGateway(weth),C.standard,'child WETH route');
  const childToken=await router.calculateL2TokenAddress(weth);
  const data=utils.defaultAbiCoder.encode(['uint256','bytes','uint256'],[0,'0x',totalFee]);
  const deposit=await done(router.outboundTransferCustomRefund(weth,ps.address,cs.address,amt,gasLimit,price,data,parentFees));
  const ct=new Contract(childToken,['function balanceOf(address) view returns(uint256)'],child);
  let received=BN.from(0);
  for(let i=0;i<90;i++){if(await child.getCode(childToken)!=='0x'){received=await ct.balanceOf(cs.address);if(received.eq(amt))break;}await new Promise(r=>setTimeout(r,2000));}
  same(received,amt,'actual child bridge mint');
  const vf=new Contract(P.vaultFactory,['function calculateVaultAddress(address) view returns(address)'],parent);
  const vault=await vf.calculateVaultAddress(weth);
  const v=new Contract(vault,['function asset() view returns(address)','function targetAllocationWad() view returns(uint256)','function balanceOf(address) view returns(uint256)'],parent);
  same(await v.asset(),weth,'vault underlying');
  same(await v.targetAllocationWad(),0,'idle collateral');
  same(await asset.balanceOf(vault),amt,'parent vault asset');
  same(await v.balanceOf(P.standard),amt,'gateway shares');
  const smoke={depositHash:deposit.transactionHash,childToken,vault,amount:amt.toString(),received:received.toString(),parentAssetBalance:(await asset.balanceOf(vault)).toString(),gatewayShares:(await v.balanceOf(P.standard)).toString(),retryableFeeBudget:totalFee.toString()};
  fs.writeFileSync(path.join(ev,'deployment-bridge-smoke.json'),JSON.stringify(smoke,null,2));
  console.log('INTEGRATED_DIRECT_YBB '+JSON.stringify({info,smoke}));
}
module.exports={plan,deployAndVerify};
if(require.main===module)(process.argv.includes('--nitro')?runNitro():runFork()).catch(e=>{console.error(e);process.exitCode=1;});
