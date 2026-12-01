// CurveYield Markets deployment and configuration v1.
// Node 20+, ethers v6. Compile in GitHub using "build"; emit unsigned transactions with "next".
// No private keys, broadcasting, automatic funding, or existing deployment changes.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import {spawnSync} from 'node:child_process';
import {fileURLToPath} from 'node:url';
import {Contract,Interface,ContractFactory,JsonRpcProvider,getAddress,getCreateAddress,keccak256,ZeroAddress} from 'ethers';

const dir=path.dirname(fileURLToPath(import.meta.url));
const pack=JSON.parse(fs.readFileSync(path.join(dir,'markets-deployment-inputs-v1.json'),'utf8'));
const mode=process.argv[2];
const configPath=process.argv[3]||path.join(dir,'markets-config-v1.json');
const c=JSON.parse(fs.readFileSync(configPath,'utf8'));
const artifactPath=path.join(path.dirname(configPath),'markets-artifacts-v1.json');
const statePath=path.join(path.dirname(configPath),'markets-receipts-v1.json');
const equal=(a,b)=>String(a).toLowerCase()===String(b).toLowerCase();
const check=(ok,m)=>{if(!ok)throw Error(m)};
const addr=(a)=>{const x=getAddress(a);check(x!==ZeroAddress,'zero address');return x};
const write=(p,x)=>{const t=p+'.tmp';fs.writeFileSync(t,JSON.stringify(x,null,2)+'\n');fs.renameSync(t,p)};
const amount=(v)=>{check(typeof v==='string'&&/^\d+$/.test(v),'amount must be a decimal integer string');return BigInt(v)};
const patch=(s,old,next)=>{check(s.split(old).length===2,'source substitution missing or ambiguous: '+old);return s.replace(old,next)};
const names={morpho:['Morpho'],nativeFactory:['VaultV2Factory'],protectedFactory:['CurveYieldProtectedVaultFactory'],omniAdapterFactory:['CurveYieldOmniAdapterDeployerV8'],defaultIrm:['CollateralYieldIRM'],standardIrm:['AdaptiveCurveIrm'],ownerSplitter:['CurveYieldMorphoOwnerV3','CurveYieldMorphoFeeSplitterV3'],legacyAdapterFactory:['CurveYieldLendingMarketAdapterFactoryV1']};

function build(){
  const artifacts={version:1,contracts:{}};
  const temp=fs.mkdtempSync(path.join(os.tmpdir(),'markets-build-'));
  try {
    for(const [key,entry] of Object.entries(pack.inputs)){
      const input=structuredClone(entry.input);
      if(key==='protectedFactory'){
        const f=input.sources['src/CurveYieldProtectedVaultFactory-v2.sol'];
        let s=f.content;
        // Preserve getter selector and all runtime vault/fee behavior. Only chain and factory wiring change.
        s=patch(s,'address public constant MORPHO_VAULT_V2_FACTORY_FRAXTAL =\n        0x711bCE12269a3a496eFaABB8B9AD5A4485E08A24;','address public immutable MORPHO_VAULT_V2_FACTORY_FRAXTAL;');
        s=patch(s,'constructor(address _operator, address _protocolTreasury, uint256 _maxVaultCreationFeeWei) {','constructor(address _operator, address _protocolTreasury, uint256 _maxVaultCreationFeeWei, address _nativeFactory) {');
        s=patch(s,'if (block.chainid != 252) revert WrongChain();','if (block.chainid != 7333) revert WrongChain();\n        if (_nativeFactory.code.length == 0) revert InvalidAddress();\n        MORPHO_VAULT_V2_FACTORY_FRAXTAL = _nativeFactory;');
        s=patch(s,'contract CurveYieldProtectedVaultFactory {\n    address public immutable protocolTreasury;','contract CurveYieldProtectedVaultFactory {\n    address public immutable nativeFactory;\n    address public immutable protocolTreasury;');
        s=patch(s,'constructor(address _protocolTreasury, uint256 _maxVaultCreationFeeWei) {','constructor(address _protocolTreasury, uint256 _maxVaultCreationFeeWei, address _nativeFactory) {\n        require(_nativeFactory.code.length != 0);\n        nativeFactory = _nativeFactory;');
        s=patch(s,'address(this), protocolTreasury, maxVaultCreationFeeWei\n        );','address(this), protocolTreasury, maxVaultCreationFeeWei, nativeFactory\n        );');
        f.content=s;
      }
      if(key==='omniAdapterFactory'){
        const f=input.sources['.omni-v8-contracts/CurveYieldOmniAdapterV8.sol'];
        let s=f.content;
        s=patch(s,'address private constant INITIAL_CURVEYIELD_SAFE = 0x47623C62f281807D615eeb4A2CEee9d97F9D3C49;','');
        s=patch(s,'constructor(address vaultFactory_, uint256 maximumCreationFeeWei_) {','constructor(address vaultFactory_, uint256 maximumCreationFeeWei_, address initialOwner_) {\n        if (initialOwner_ == address(0)) revert InvalidAddress();');
        s=patch(s,'owner = INITIAL_CURVEYIELD_SAFE;','owner = initialOwner_;');
        s=patch(s,'feeRecipient = payable(INITIAL_CURVEYIELD_SAFE);','feeRecipient = payable(initialOwner_);');
        f.content=s;
      }
      // Compiler release and all original settings are retained; only output selection is expanded.
      input.settings.outputSelection={'*':{'*':['abi','evm.bytecode.object','evm.deployedBytecode.object','evm.deployedBytecode.immutableReferences']}};
      const version=entry.compiler.match(/v(\d+\.\d+\.\d+)\+commit\./)?.[1];
      check(version,'invalid compiler pin '+entry.compiler);
      const source=path.join(temp,key+'.in.json'),output=path.join(temp,key+'.out.json');
      fs.writeFileSync(source,JSON.stringify(input));
      const i=fs.openSync(source,'r'),o=fs.openSync(output,'w');
      let result;try{result=spawnSync('npx',['--yes','--package','solc@'+version,'solcjs','--standard-json'],{stdio:[i,o,'inherit']});}finally{fs.closeSync(i);fs.closeSync(o)}
      check(result.status===0,'compiler failed '+key);
      const raw=fs.readFileSync(output,'utf8'),compiled=JSON.parse(raw.slice(raw.indexOf('{')));
      const errors=(compiled.errors||[]).filter(x=>x.severity==='error');
      check(!errors.length,errors.map(x=>x.formattedMessage).join('\n'));
      for(const name of names[key]){
        const found=Object.entries(compiled.contracts||{}).filter(([p,cs])=>cs[name]);
        check(found.length===1,'ambiguous/missing artifact '+name);
        const [sourcePath,cs]=found[0],a=cs[name];
        const creation='0x'+a.evm.bytecode.object,runtime='0x'+a.evm.deployedBytecode.object;
        check(/^0x[0-9a-f]+$/i.test(creation)&&/^0x[0-9a-f]+$/i.test(runtime),'unlinked or empty bytecode '+name);
        check((runtime.length-2)/2<=24576,'EIP-170 runtime limit '+name);
        check((creation.length-2)/2<=49152,'EIP-3860 initcode limit '+name);
        artifacts.contracts[name]={sourcePath,compiler:entry.compiler,abi:a.abi,creation,runtime,immutableReferences:a.evm.deployedBytecode.immutableReferences||{}};
      }
    }
    artifacts.contracts.CurveYieldOmniIRMFactoryV2={abi:[
      'constructor(address governance_)','function governance() view returns(address)','function morpho() view returns(address)',
      'function creationCodeStore(uint8) view returns(address)','function create(uint8,bytes) returns(address)'
    ],creation:pack.omniIrmFactory.creationBytecode,sourceTx:pack.omniIrmFactory.sourceTx};
    write(artifactPath,artifacts);console.log('Built '+artifactPath);
  }finally{fs.rmSync(temp,{recursive:true,force:true})}
}
if(mode==='build'){build();process.exit(0)}
check(['next','record','verify'].includes(mode),'usage: build | next | record <config> <txHash> | verify');
check(c.chainId===7333,'target must be CurveYield Chain 7333');
const rpc=new JsonRpcProvider(c.rpcUrl);
check((await rpc.getNetwork()).chainId===7333n,'wrong RPC chain');
const signer=addr(c.deployer),governance=addr(c.governance),treasury=addr(c.treasury);
check(c.governance&&c.treasury,'set actual target-chain recipients');
const protectedFee=amount(c.protectedCreationFeeWei),omniCap=amount(c.omniMaxCreationFeeWei),omniFee=amount(c.omniCreationFeeWei);
check(omniFee<=omniCap,'Omni fee exceeds cap');
check(Array.isArray(c.lltvWad)&&c.lltvWad.length>0,'explicit LLTV array required');
const lltvs=[...new Set(c.lltvWad.map(x=>amount(x).toString()))];
check(lltvs.every(x=>BigInt(x)>0n&&BigInt(x)<10n**18n),'invalid LLTV');
const artifacts=JSON.parse(fs.readFileSync(artifactPath,'utf8')).contracts;
const configHash=keccak256(new TextEncoder().encode(JSON.stringify(c)));
let st=fs.existsSync(statePath)?JSON.parse(fs.readFileSync(statePath,'utf8')):{version:1,chainId:7333,configHash,addresses:{},completed:{}};
check(st.chainId===7333&&st.configHash===configHash,'receipt state belongs to a different configuration');
const A=st.addresses;
const steps=[];
const deploy=(id,name,args,from=signer)=>steps.push({id,name,args,from,deploy:true});
const call=(id,role,name,fn,args,from)=>steps.push({id,role,name,fn,args,from});
deploy('morpho','Morpho',()=>[signer]);
deploy('governance','CurveYieldMorphoOwnerV3',()=>[A.morpho,governance]);
deploy('splitter','CurveYieldMorphoFeeSplitterV3',()=>[A.morpho,A.governance,governance,treasury]);
deploy('standardIrm','AdaptiveCurveIrm',()=>[A.morpho]);
deploy('irmFactory','CurveYieldOmniIRMFactoryV2',()=>[A.governance]);
deploy('nativeFactory','VaultV2Factory',()=>[]);
deploy('protectedFactory','CurveYieldProtectedVaultFactory',()=>[treasury,protectedFee,A.nativeFactory]);
deploy('omniFactory','CurveYieldOmniAdapterDeployerV8',()=>[A.nativeFactory,omniCap,governance]);
if(c.legacyAdapter){
  const curve=addr(c.legacyAdapter.curveFactory),frax=addr(c.legacyAdapter.fraxlendRegistry);
  for(const a of [curve,frax])check(await rpc.getCode(a)!=='0x','local legacy registry missing: '+a);
  deploy('legacyAdapterFactory','CurveYieldLendingMarketAdapterFactoryV1',()=>[A.nativeFactory,curve,frax]);
}
if(c.defaultIrm){
  const vault=addr(c.defaultIrm.yieldVault);
  check(await rpc.getCode(vault)!=='0x','local yield collateral missing');
  const v=new Contract(vault,['function aprReady() view returns(bool)','function getAPR() view returns(uint256)'],rpc);
  await v.aprReady();await v.getAPR(); // exact required ABI; not a substituted ERC4626 preview
  deploy('defaultIrm','CollateralYieldIRM',()=>[A.morpho,governance,vault,amount(c.defaultIrm.fallbackApr),amount(c.defaultIrm.collateralCap),amount(c.defaultIrm.borrowCap)]);
}
call('wire-splitter','governance','CurveYieldMorphoOwnerV3','configureSplitter',()=>[A.splitter],governance);
call('authorize-irm-factory','governance','CurveYieldMorphoOwnerV3','setFactory',()=>[A.irmFactory,true],governance);
call('fee-recipient','morpho','Morpho','setFeeRecipient',()=>[A.splitter],signer);
call('enable-standard-irm','morpho','Morpho','enableIrm',()=>[A.standardIrm],signer);
if(c.defaultIrm)call('enable-default-irm','morpho','Morpho','enableIrm',()=>[A.defaultIrm],signer);
for(const v of lltvs)call('enable-lltv-'+v,'morpho','Morpho','enableLltv',()=>[BigInt(v)],signer);
if(!equal(governance,treasury))call('omni-fee-recipient','omniFactory','CurveYieldOmniAdapterDeployerV8','setFeeRecipient',()=>[treasury],governance);
if(omniFee!==0n)call('omni-creation-fee','omniFactory','CurveYieldOmniAdapterDeployerV8','setCreationFee',()=>[omniFee],governance);
call('handoff-morpho','morpho','Morpho','setOwner',()=>[A.governance],signer);

const current=steps.find(s=>!st.completed[s.id]);
function contract(role,name){return new Contract(addr(A[role]),artifacts[name].abi,rpc)}
function runtimeNormalized(code,refs){
  let s=code.slice(2).toLowerCase();
  for(const list of Object.values(refs||{}))for(const {start,length} of list){
    const a=start*2,b=(start+length)*2;
    check(b<=s.length,'immutable range outside runtime');s=s.slice(0,a)+'0'.repeat(b-a)+s.slice(b);
  }
  return s;
}
async function checkRuntime(step,a){
  const code=await rpc.getCode(a);check(code!=='0x','no deployed code '+step.id);
  const art=artifacts[step.name];
  if(art.runtime)check(runtimeNormalized(code,art.immutableReferences)===runtimeNormalized(art.runtime,art.immutableReferences),'runtime mismatch '+step.id);
  else{
    // Original factory has immutable governance, Morpho and six store pointers.
    const remote=new JsonRpcProvider(c.fraxtalReferenceRpcUrl||'https://rpc.frax.com');
    const source=await remote.getCode(pack.omniIrmFactory.sourceAddress);
    const f=new Contract(a,art.abi,rpc);
    check(equal(await f.governance(),A.governance)&&equal(await f.morpho(),A.morpho),'Omni governance/core mismatch');
    const old=[pack.inputs.ownerSplitter.address,pack.inputs.morpho.address,...pack.omniIrmFactory.templateStores];
    const fresh=[A.governance,A.morpho];
    for(let i=0;i<6;i++){
      const n=addr(await f.creationCodeStore(i));fresh.push(n);
      const oldCode=await remote.getCode(old[i+2]),newCode=await rpc.getCode(n);
      check(oldCode!=='0x'&&equal(oldCode,newCode),'Omni creation-code store mismatch '+i);
    }
    const normalize=(code,addresses)=>addresses.reduce((s,v)=>s.replaceAll(v.slice(2).toLowerCase(),'0'.repeat(40)),code.toLowerCase());
    check(source!=='0x'&&normalize(source,old)===normalize(code,fresh),'Omni runtime mismatch');
  }
}
async function transaction(step){
  const art=artifacts[step.name];let data,to;
  if(step.deploy){
    const f=new ContractFactory(art.abi,art.creation);
    data=(await f.getDeployTransaction(...step.args())).data;
    check((data.length-2)/2<=49152,'constructor initcode exceeds limit');
  }else{
    to=addr(A[step.role]);data=new Interface(art.abi).encodeFunctionData(step.fn,step.args());
  }
  return {chainId:7333,from:step.from,...(to?{to}:{}),data,value:'0x0'};
}
async function verify(){
  check(!current,'unfinished step '+current?.id);
  for(const step of steps.filter(s=>s.deploy))await checkRuntime(step,A[step.id]);
  const m=contract('morpho','Morpho'),g=contract('governance','CurveYieldMorphoOwnerV3'),s=contract('splitter','CurveYieldMorphoFeeSplitterV3'),f=contract('omniFactory','CurveYieldOmniAdapterDeployerV8'),p=contract('protectedFactory','CurveYieldProtectedVaultFactory');
  check(equal(await m.owner(),A.governance)&&equal(await m.feeRecipient(),A.splitter),'Morpho ownership or fee recipient mismatch');
  check(equal(await g.safe(),governance)&&equal(await g.splitter(),A.splitter)&&equal(await g.morpho(),A.morpho)&&await g.approvedFactory(A.irmFactory),'governance wiring mismatch');
  check(equal(await s.owner(),governance)&&equal(await s.treasury(),treasury)&&equal(await s.governance(),A.governance)&&equal(await s.morpho(),A.morpho),'splitter wiring mismatch');
  const standard=contract('standardIrm','AdaptiveCurveIrm');
  check(equal(await standard.MORPHO(),A.morpho)&&await m.isIrmEnabled(A.standardIrm),'standard IRM not enabled or wrong core');
  for(const v of lltvs)check(await m.isLltvEnabled(v),'LLTV not enabled '+v);
  if(c.defaultIrm){
    const d=contract('defaultIrm','CollateralYieldIRM');
    check(equal(await d.morpho(),A.morpho)&&equal(await d.owner(),governance)&&equal(await d.yieldVault(),c.defaultIrm.yieldVault)&&await m.isIrmEnabled(A.defaultIrm),'default IRM mismatch');
  }
  check(equal(await p.protocolTreasury(),treasury)&&equal(await p.nativeFactory(),A.nativeFactory)&&await p.maxVaultCreationFeeWei()===protectedFee,'protected factory mismatch');
  check(equal(await f.vaultFactory(),A.nativeFactory)&&equal(await f.owner(),governance)&&equal(await f.feeRecipient(),treasury)&&await f.creationFee()===omniFee&&await f.maximumCreationFee()===omniCap,'Omni adapter factory mismatch');
  if(c.legacyAdapter){
    const l=contract('legacyAdapterFactory','CurveYieldLendingMarketAdapterFactoryV1');
    check(equal(await l.vaultFactory(),A.nativeFactory)&&equal(await l.curveFactory(),c.legacyAdapter.curveFactory)&&equal(await l.fraxlendRegistry(),c.legacyAdapter.fraxlendRegistry),'legacy adapter registry mismatch');
  }
  const worker={name:'CurveYield',nativeFactory:A.nativeFactory,protectedFactory:A.protectedFactory,omniFactory:A.omniFactory,legacyAdapterFactory:A.legacyAdapterFactory||null,morpho:A.morpho,creationFeeWei:String(protectedFee),creationBlock:st.completed.protectedFactory.blockNumber,nativeSymbol:'CYD',marketCore:A.morpho,marketCollateral:c.defaultIrm?.yieldVault||null,marketDefaultIrm:A.defaultIrm||A.standardIrm,marketSplitter:A.splitter,irmFactory:A.irmFactory,irmGovernance:A.governance,standardIrm:A.standardIrm,tokens:c.tokens||[]};
  const result={chainId:7333,addresses:A,worker,receipts:st.completed};
  write(path.join(path.dirname(configPath),'markets-worker-config-v1.json'),result);console.log(JSON.stringify(result,null,2));
}
if(mode==='verify'){await verify();process.exit(0)}
if(!current){await verify();process.exit(0)}
const tx=await transaction(current);
if(mode==='next'){
  console.log(JSON.stringify({step:current.id,transaction:tx,signer:equal(current.from,signer)?'deployment signer':'governance / Safe execution',expectedReceipt:'record with transaction hash before advancing'},null,2));
}else{
  const hash=process.argv[4];check(/^0x[0-9a-fA-F]{64}$/.test(hash||''),'provide actual transaction hash');
  const t=await rpc.getTransaction(hash),receipt=await rpc.getTransactionReceipt(hash);
  check(t&&receipt&&receipt.status===1,'transaction not confirmed successful');
  check(!Object.values(st.completed).some(x=>equal(x.hash,hash)),'receipt already used');
  const direct=equal(t.from,tx.from)&&equal(t.to||'',tx.to||'')&&equal(t.data,tx.data)&&t.value===0n;
  if(!direct){
    check(!current.deploy&&equal(current.from,governance)&&equal(t.to,governance),'unexpected transaction sender or destination');
    const safe=new Interface(['function execTransaction(address to,uint256 value,bytes data,uint8 operation,uint256 safeTxGas,uint256 baseGas,uint256 gasPrice,address gasToken,address refundReceiver,bytes signatures) returns(bool)','event ExecutionSuccess(bytes32 txHash,uint256 payment)']);
    const args=safe.decodeFunctionData('execTransaction',t.data);
    check(equal(args.to,tx.to)&&args.value===0n&&equal(args.data,tx.data)&&args.operation===0n,'Safe inner operation differs from expected call');
    check(receipt.logs.some(l=>equal(l.address,governance)&&l.topics[0]===safe.getEvent('ExecutionSuccess').topicHash),'Safe execution success event missing');
  }
  if(current.deploy){
    check(receipt.contractAddress&&equal(receipt.contractAddress,getCreateAddress({from:t.from,nonce:t.nonce})),'deployment address mismatch');
    await checkRuntime(current,receipt.contractAddress);
    A[current.id]=receipt.contractAddress;
  }
  st.completed[current.id]={hash,blockNumber:receipt.blockNumber};write(statePath,st);console.log('Recorded '+current.id);
}
