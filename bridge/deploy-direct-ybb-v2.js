// Direct YBB deployment v2. Unchanged upstream contracts; no bridge creator.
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
  cc('lockExecutorLogic',C.executorLogic,'UpgradeExecutor','initialize',[dead,[]]);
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
  const receipts={parent:[],child:[]};
  const execute=async (list,signer,provider,side)=>{
    for(const t of list) {
      const tx=await signer.sendTransaction({to:t.to,data:t.data,nonce:t.nonce,value:t.value});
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
  const weth='0x82aF49447D8a07e3bd95BD0d56f35241523fBab1';
  const predicted=await read(parent,P.standard,'function calculateL2TokenAddress(address) view returns(address)',[weth]);
  await check(child,C.standard,'function calculateL2TokenAddress(address) view returns(address)',predicted,[weth]);
  const sum=side=>receipts[side].reduce((n,r)=>n.add(r.gasUsed),BN.from(0));
  const report={scope:'Arbitrum One live-state Anvil fork parent deployments; separate local EVM child deployment only; no cross-chain messaging, no production writes, no new rollup creation',forkBlock:process.env.YBB_FORK_BLOCK,upstream:'353bdb157f5b0e0300397406b140866782dfb183',parentGas:sum('parent').toString(),childGas:sum('child').toString(),priorParentBridgeGas:'62209877',parentGasSaved:BN.from('62209877').sub(sum('parent')).toString(),quoteWei:process.env.YBB_GAS_PRICE,estimatedParentExecutionWei:sum('parent').mul(process.env.YBB_GAS_PRICE).toString(),addresses:q.addresses,receipts,checks:'all deployment, counterpart, router, ownership and token-address checks passed'};
  fs.writeFileSync(process.env.YBB_EVIDENCE+'/direct-ybb-gas.json',JSON.stringify(report,null,2));
  fs.writeFileSync(process.env.YBB_EVIDENCE+'/direct-ybb-unsigned-example.json',JSON.stringify(q,null,2));
  console.log('DIRECT_YBB_RESULT '+JSON.stringify(report));
}
module.exports={plan};
if(require.main===module)runFork().catch(e=>{console.error(e);process.exitCode=1;});
