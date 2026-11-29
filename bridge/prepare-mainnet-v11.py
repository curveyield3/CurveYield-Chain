#!/usr/bin/env python3
"""Prepare unsigned CurveYield mainnet transactions; never signs or broadcasts.

Requires eth-abi and eth-utils (already dependencies of eth-account used by
the existing node workflow). Uses the immutable accepted package ZIP.
Run from repository root. Outputs a dependency-aware JSON plan, not a batch
to submit blindly. Supply only addresses obtained from actual receipts.
"""
import argparse, hashlib, json, re, zipfile
from contextlib import contextmanager, ExitStack
from pathlib import Path
from eth_abi import encode, decode
from eth_utils import keccak, to_checksum_address

ZERO = "0x" + "00"*20
FACTORY_CONFIG_TYPE = "(uint64,address,uint256,bytes32,address,address,uint256,string,uint256,uint64,uint256[],(uint256,uint256,uint256,uint256),uint256,uint256,uint256,((bytes32[2],uint64[2]),uint8,bytes32),uint256,address,uint8,uint64,(uint64,uint64,uint64),uint256)"
FACTORY_TYPE = "(" + FACTORY_CONFIG_TYPE + ",address[],uint256,address,bool,uint256,address[],address,address,address)"
FACTORY_EVENT = "RollupCreated(address,address,address,address,address,address,address,address,address,address,address)"
ARBO = "0x0000000000000000000000000000000000000070"

def address(s):
    if not isinstance(s,str) or not re.fullmatch(r"0x[0-9a-fA-F]{40}",s) or int(s,16)==0:
        raise ValueError("Expected nonzero EVM address")
    return to_checksum_address(s)

def data(signature, types, args):
    return "0x"+(keccak(text=signature)[:4]+encode(types,args)).hex()

def artifact(z, contract, expected_source):
    hits=[]
    for n in z.namelist():
        if n.split("/")[-1] != contract+".json": continue
        raw=z.read(n)
        a=json.loads(raw)
        b=a.get("bytecode")
        if isinstance(b,dict): b=b.get("object")
        if not isinstance(b,str): continue
        if not b.startswith("0x"): b="0x"+b
        if not re.fullmatch(r"0x[0-9a-fA-F]+",b): continue
        if contract=="OwnerAdjustableExchangeRatePricer":
            if hashlib.sha256(raw).hexdigest()!="6d16e478cced9d8f1735379f58604272582825160fe932949229590c3ffc3cda": continue
        elif expected_source not in n and not str(a.get("sourceName","")).endswith(expected_source): continue
        hits.append((n,a,b))
    if not hits: raise ValueError("Missing deployable artifact: "+contract)
    # Identical copies are harmless; conflicting builds must be explicitly resolved.
    if len({h[2].lower() for h in hits})!=1:
        raise ValueError("Conflicting creation bytecode for "+contract)
    return hits[0]

def creation(z, name, source, args, expected_types):
    n,a,b=artifact(z,name,source)
    constructors=[i for i in a.get("abi",[]) if i.get("type")=="constructor"]
    types=[i["type"] for i in constructors[0]["inputs"]] if constructors else []
    if types!=expected_types: raise ValueError("Constructor ABI mismatch: "+name)
    return b+encode(types,args).hex(), n

def tx(id, chain, sender, calldata, to=None, **extra):
    return {"id":id,"chainId":chain,"from":sender,"to":to,"value":"0",
            "data":calldata,**extra}

def read_receipt(path, factory, token, owner):
    r=json.loads(Path(path).read_text())
    n=lambda x:int(x,16) if isinstance(x,str) and x.startswith("0x") else int(x)
    if n(r["status"])!=1 or address(r["to"])!=factory or address(r["from"])!=owner:
        raise ValueError("Not a successful receipt from the configured deployer to factory")
    event="0x"+keccak(text=FACTORY_EVENT).hex()
    logs=[l for l in r["logs"] if address(l["address"])==factory and l.get("topics") and l["topics"][0].lower()==event]
    if len(logs)!=1: raise ValueError("Expected one factory RollupCreated event")
    l=logs[0]
    if len(l["topics"])!=3: raise ValueError("Unexpected event topic count")
    rollup=address("0x"+l["topics"][1][-40:])
    native=address("0x"+l["topics"][2][-40:])
    if native!=token: raise ValueError("Native token mismatch")
    names=["inbox","outbox","rollupEventInbox","challengeManager","adminProxy","sequencerInbox","bridge","upgradeExecutor","validatorWalletCreator"]
    vals=decode(["address"]*len(names),bytes.fromhex(l["data"][2:]))
    return {"rollup":rollup,"nativeToken":native,"deployedAt":n(r["blockNumber"]),
            "transactionHash":r["transactionHash"],**dict(zip(names,map(address,vals)))}

class CombinedArchives:
    def __init__(self, archives):
        self.archives=archives
    def namelist(self):
        return [str(i)+"/"+n for i,z in enumerate(self.archives) for n in z.namelist()]
    def read(self, name):
        i,n=name.split("/",1)
        return self.archives[int(i)].read(n)

@contextmanager
def open_artifacts(a):
    with ExitStack() as stack:
        paths=[a.package] if a.package else [a.tokens_archive,a.pricer_archive]
        archives=[stack.enter_context(zipfile.ZipFile(p)) for p in paths]
        yield CombinedArchives(archives)

def review_fees(c, ledger):
    """Fail closed on a complete primary parent sequence fee envelope.
    Inputs are verified receipt facts and fresh prepared/estimated intents;
    this offline reviewer does not establish their RPC authenticity.
    Use the returned exact transaction with Hub prepare/approval/execute.
    """
    d=c["mainnet"]["deploymentPreparation"]
    policy=d["currentFunding"]["deploymentFeePolicy"]
    sender=address(d["roles"]["deploymentSender"])
    if ledger.get("chainId")!=42161 or address(ledger["sender"])!=sender:
        raise ValueError("Wrong fee ledger chain or signer")
    ids=policy["primarySequenceIds"]
    done=ledger["completed"]
    remaining=ledger["remaining"]
    if [x["id"] for x in done+remaining]!=ids:
        raise ValueError("Missing, duplicated or out-of-order primary deployment operations")
    # Only confirmed receipts advance a completed deployment operation.
    # Record mined failures separately; they still consume the budget.
    seen=set()
    spent=0
    for receipt in done+ledger.get("failedReceipts",[]):
        if receipt.get("chainId")!=42161 or address(receipt["from"])!=sender:
            raise ValueError("Wrong receipt chain or sender")
        h=receipt["transactionHash"].lower()
        if not re.fullmatch(r"0x[0-9a-f]{64}",h) or h in seen:
            raise ValueError("Invalid or duplicate receipt hash")
        seen.add(h)
        if int(receipt["status"])!=(1 if receipt in done else 0):
            raise ValueError("Incorrect receipt status")
        used=int(receipt["gasUsed"]); paid=int(receipt["effectiveGasPrice"])
        if used<=0 or paid<0: raise ValueError("Invalid receipt fee")
        if int(receipt.get("valueWei","0"))!=0: raise ValueError("Unexpected receipt ETH value")
        spent+=used*paid
    if ledger.get("pendingNonce")!=ledger.get("latestNonce"):
        raise ValueError("Unresolved pending nonce; halt")
    budget=int(policy["activeCeilingWei"])
    balance=int(ledger["liveBalanceWei"])
    if balance<0 or spent<0 or spent>budget:
        raise ValueError("Invalid balance or consumed budget")
    usable=min(balance,budget-spent)
    # Reserve all remaining gas, not just the next transaction. Prices are in wei.
    total_limit=sum(int(q["transaction"]["gasLimit"]) for q in remaining)
    if remaining and (total_limit<=0 or usable<=0):
        raise ValueError("No remaining deployment gas budget")
    common_cap=min(int(policy["referenceMaximumFeePerGasWei"]),usable//total_limit) if remaining else 0
    if remaining and common_cap<=0:
        raise ValueError("Complete sequence cannot be funded")
    required=0
    next_tx=None
    capped_transactions=[]
    for i,q in enumerate(remaining):
        t=q["transaction"]
        if address(t["from"])!=sender or int(t.get("valueWei",t.get("value","0")))!=0:
            raise ValueError("Unexpected primary sender or ETH value")
        if int(t["nonce"])!=int(ledger["latestNonce"])+i:
            raise ValueError("Noncontiguous primary sequence nonces")
        if not re.fullmatch(r"0x(?:[0-9a-fA-F]{2})+",t["data"]):
            raise ValueError("Missing exact calldata")
        limit=int(t["gasLimit"]); estimated=int(q["estimatedAllInGas"])
        legacy="gasPriceWei" in t
        eip="maxFeePerGasWei" in t
        if legacy==eip or (legacy and "maxPriorityFeePerGasWei" in t): raise ValueError("Specify exactly one fee model")
        cap=int(t["gasPriceWei"] if legacy else t["maxFeePerGasWei"])
        if eip and not 0<=int(t["maxPriorityFeePerGasWei"])<=cap:
            raise ValueError("Invalid priority fee")
        if q.get("includesParentDataGas") is not True or limit<estimated or estimated<=0 or cap<=0:
            raise ValueError("Missing all-in estimate or insufficient gas limit")
        if cap>common_cap or cap>int(q["approvedMaxFeePerGasWei"]) or cap<int(q["liveRequiredFeePerGasWei"]):
            raise ValueError("Fee increased or capped fee is below required fee; halt")
        required+=limit*cap
        capped_transactions.append({"id":q["id"],"gasLimit":str(limit),"maxPermittedFeePerGasWei":str(common_cap),"maxLiabilityWei":str(limit*cap),"transaction":t})
        if i==0:
            if q.get("estimateScope")!="live exact next transaction":
                raise ValueError("Next transaction must have an exact live estimate")
            next_tx=t
    if required>usable:
        raise ValueError("Complete remaining sequence exceeds available approved ETH; halt before broadcast")
    return {"status":"fee envelope fits provided ledger; not authorization or broadcast",
            "spentWei":str(spent),"remainingCeilingWei":str(usable),
            "reservedMaxFeeWei":str(required),"totalRemainingGasLimit":str(total_limit),
            "commonMaxFeePerGasWei":str(common_cap),"cappedTransactions":capped_transactions,"nextTransaction":next_tx,
            "requireFreshLiveReadbackAndExactHubIntent":True}

def main():
    ap=argparse.ArgumentParser()
    ap.add_argument("--config",default="bridge/config-v88.json")
    ap.add_argument("--package",type=Path)
    ap.add_argument("--tokens-archive",type=Path)
    ap.add_argument("--pricer-archive",type=Path)
    ap.add_argument("--activation-rate-wei",type=int)
    ap.add_argument("--cyd")
    ap.add_argument("--pricer")
    ap.add_argument("--validator")
    ap.add_argument("--rollup-receipt",help="Actual Arbitrum One JSON-RPC receipt; independently verify against live parent before startup")
    ap.add_argument("--child-deposit-cyd-wei",type=int)
    ap.add_argument("--fee-review",type=Path,help="Review an unsigned primary-sequence fee ledger; does not sign or broadcast")
    ap.add_argument("--output",required=True,type=Path)
    a=ap.parse_args()
    c=json.loads(Path(a.config).read_text())
    m=c["mainnet"]; d=m["deploymentPreparation"]; p=d["rollupParameters"]; roles=d["roles"]
    if (m["parentChainId"],m["childChainId"])!=(42161,7333): raise ValueError("Wrong chain configuration")
    if a.fee_review:
        result=review_fees(c,json.loads(a.fee_review.read_text()))
        a.output.write_text(json.dumps(result,indent=2)+"\n")
        print("Fee review written:",a.output)
        return
    if a.package and (a.tokens_archive or a.pricer_archive): raise ValueError("Use the combined package OR both retained source archives")
    if not a.package and not (a.tokens_archive and a.pricer_archive): raise ValueError("Provide accepted package or both source archives")
    if a.package and hashlib.sha256(a.package.read_bytes()).hexdigest()!=c["contractPackage"]["sha256"]: raise ValueError("Accepted package hash mismatch")
    if not a.package:
        for path,entry in ((a.tokens_archive,d["acceptedSourceArchives"]["tokens"]),(a.pricer_archive,d["acceptedSourceArchives"]["pricer"])):
            if hashlib.sha256(path.read_bytes()).hexdigest()!=entry["sha256"]: raise ValueError("Retained source archive hash mismatch")
    deployer=address(roles["deploymentSender"]); owner=address(roles["parentGovernanceOwner"]); mint_owner=address(roles["tokenMintAuthority"]); mint_recipient=address(roles["initialMintRecipient"]); child_owner=address(roles["childInitialChainOwner"]); pricer_owner=address(roles["pricerOwner"]); poster=address(roles["batchPoster"])
    factory=address(p["factory"]); token=address(a.cyd) if a.cyd else None
    pricer=address(a.pricer) if a.pricer else None
    configured=roles.get("privateValidator")
    validator=address(a.validator or configured) if a.validator or configured else None
    if validator and (validator==poster or (configured and validator!=address(configured))): raise ValueError("Validator must be distinct and match designated role")
    rate=a.activation_rate_wei
    if rate is not None and rate<=0: raise ValueError("Positive activation rate required")
    plan={"chainId":42161,"childChainId":7333,"packageSha256":c["contractPackage"]["sha256"] if a.package else None,
          "sourceArchives":None if a.package else d["acceptedSourceArchives"],
          "status":"unsigned; halt if fees exceed approved limits; no automatic fee increase or funding buffer",
          "feePolicy":d["currentFunding"]["deploymentFeePolicy"],
          "transactions":[],"unresolved":[]}
    T=plan["transactions"]; U=plan["unresolved"]
    with open_artifacts(a) as z:
        b,n=creation(z,"CurveYield","CurveYield.sol",[mint_owner],["address"])
        T.append(tx("cyd",42161,deployer,b,artifact=n,verify="owner equals configured token mint authority"))
        if token:
            T.append(tx("mint",42161,mint_owner,data("mint(address,uint256)",["address","uint256"],[mint_recipient,int(d["initialMint"]["amountWei"])]),token,dependsOn=["cyd"]))
        else: U.append("CYD receipt address for mint and rollup")
        if rate:
            b,n=creation(z,"OwnerAdjustableExchangeRatePricer","OwnerAdjustableExchangeRatePricer.sol",[rate],["uint256"])
            T.append(tx("pricer",42161,deployer,b,artifact=n,verify="initial owner equals deployment sender"))
        else: U.append("Refresh and supply activation CYD/ETH rate before pricer creation")
        if not pricer: U.append("Pricer receipt address for rollup")
        elif deployer!=pricer_owner:
            T.append(tx("pricer-ownership-transfer",42161,deployer,data("transferOwnership(address)",["address"],[pricer_owner]),pricer,dependsOn=["pricer"],verify="owner() equals configured permanent pricer owner; skip if already transferred"))
        if not validator: U.append("Separate designated validator address")
        cc=d["unsignedDeploymentPlan"]["steps"][3]["config"]["chainConfig"]
        # Match SDK v0.26.0 prepareChainConfigSortKeys, rather than arbitrary key sorting.
        keys=["chainId","homesteadBlock","daoForkBlock","daoForkSupport","eip150Block","eip150Hash","eip155Block","eip158Block","byzantiumBlock","constantinopleBlock","petersburgBlock","istanbulBlock","muirGlacierBlock","berlinBlock","londonBlock","clique","arbitrum"]
        arbkeys=["EnableArbOS","AllowDebugPrecompiles","DataAvailabilityCommittee","InitialArbOSVersion","InitialChainOwner","GenesisBlockNum","MaxCodeSize","MaxInitCodeSize"]
        cc={k:cc[k] for k in keys}; cc["arbitrum"]={k:cc["arbitrum"][k] for k in arbkeys}
        mt=p["sequencerInboxMaxTimeVariation"]; g=p["genesisAssertionState"]; bf=p["bufferConfig"]
        # Bootstrap factories using the SDK's initial 0.1 gwei retryable bid.
        # ERC20Inbox submission fee is zero. DeployHelper funds four fixed signed
        # legacy transactions at 100 gwei; wait for factory deployment before
        # activating the approved 3000 gwei execution floor.
        retry=int(d["factoryBootstrap"]["retryableMaxFeePerGasWei"])
        allowance=int(d["factoryBootstrap"]["requiredAllowanceWei"])
        plan["bootstrap"]={"maxFeePerGasForRetryablesWei":str(retry),"nativeAllowanceWei":str(allowance),"verifyLiveHelperQuoteBeforeApproval":True,"activateProductionFloorAfterFactoryAndBridgeBootstrap":True}
        if token and pricer and validator:
            cfg=(int(p["confirmPeriodBlocks"]),token,int(p["baseStake"]),bytes.fromhex(p["wasmModuleRoot"][2:]),owner,address(p["loserStakeEscrow"]),7333,json.dumps(cc,separators=(",",":")),int(p["minimumAssertionPeriod"]),int(p["validatorAfkBlocks"]),list(map(int,p["miniStakeValues"])),tuple(int(mt[k]) for k in ("delayBlocks","futureBlocks","delaySeconds","futureSeconds")),int(p["layerZeroBlockEdgeHeight"]),int(p["layerZeroBigStepEdgeHeight"]),int(p["layerZeroSmallStepEdgeHeight"]),([bytes.fromhex(v[2:]) for v in g["globalState"]["bytes32Vals"]],list(map(int,g["globalState"]["u64Vals"]))),int(p["genesisInboxCount"]))
            # AssertionState is a nested tuple: globalState, machineStatus, endHistoryRoot.
            cfg=cfg[:15]+((cfg[15],int(g["machineStatus"]),bytes.fromhex(g["endHistoryRoot"][2:])),cfg[16],p["anyTrustFastConfirmer"],int(p["numBigStepLevel"]),int(p["challengeGracePeriodBlocks"]),tuple(int(bf[k]) for k in ("threshold","max","replenishRateInBasis")),int(p["dataCostEstimate"]))
            outer=(cfg,[validator],int(p["maxDataSize"]),token,True,retry,[poster],ZERO,pricer,ZERO)
            if deployer!=mint_recipient:
                T.append(tx("factory-cyd-funding",42161,mint_recipient,data("transfer(address,uint256)",["address","uint256"],[deployer,allowance]),token,dependsOn=["mint"],verify="Only fund actual shortfall after live allowance quote; do not duplicate an existing balance"))
            T.append(tx("factory-approval",42161,deployer,data("approve(address,uint256)",["address","uint256"],[factory,allowance]),token,dependsOn=["factory-cyd-funding"] if deployer!=mint_recipient else ["mint"],verify="Live DeployHelper cost and allowance"))
            T.append(tx("createRollup",42161,deployer,data("createRollup("+FACTORY_TYPE+")",[FACTORY_TYPE],[outer]),factory,dependsOn=["factory-approval","pricer-ownership-transfer"] if deployer!=pricer_owner else ["factory-approval","pricer"],verify="Live estimate and successful RollupCreated receipt"))
        b,n=creation(z,"WETH9","WETH9.sol",[],[])
        T.append(tx("wrapped-native",7333,deployer,b,artifact=n,dependsOn=["verified-mainnet-runtime","child-deployer-funded"]))
        T.append(tx("child-fee",7333,child_owner,data("setMinimumL2BaseFee(uint256)",["uint256"],[int(c["gasToken"]["executionFee"]["initialMinimumWeiPerGas"])]),ARBO,dependsOn=["factory-and-bridge-bootstrap-verified"]))
        if a.rollup_receipt:
            if not token or not validator or not pricer: raise ValueError("Receipt recovery requires actual token, pricer, validator")
            receipt=read_receipt(a.rollup_receipt,factory,token,deployer)
            plan["receiptDerived"]=receipt
            plan["chainInfo"]=[{"chain-id":7333,"parent-chain-id":42161,"parent-chain-is-arbitrum":True,"chain-name":"CurveYield","chain-config":cc,"rollup":{"bridge":receipt["bridge"],"inbox":receipt["inbox"],"sequencer-inbox":receipt["sequencerInbox"],"rollup":receipt["rollup"],"validator-wallet-creator":receipt["validatorWalletCreator"],"stake-token":token,"deployed-at":receipt["deployedAt"]}}]
            T.append(tx("validator-cyd-funding",42161,mint_recipient,data("transfer(address,uint256)",["address","uint256"],[validator,int(p["baseStake"])+sum(map(int,p["miniStakeValues"]))]),token,dependsOn=["createRollup"],note="80,000 CYD covers base stake plus three challenge levels; verify actual balance and stake requirements before execution"))
            if a.child_deposit_cyd_wei is not None:
                amount=a.child_deposit_cyd_wei
                if amount<=0: raise ValueError("Positive child funding amount required")
                inbox=receipt["inbox"]
                # ERC20Inbox credits msg.sender (aliased for contracts). Fund the
                # EOA deployment sender on parent, then deposit from that EOA.
                # A direct Safe deposit would credit its alias, not the deployer.
                if deployer!=mint_recipient:
                    T.append(tx("child-deposit-funding",42161,mint_recipient,data("transfer(address,uint256)",["address","uint256"],[deployer,amount]),token,dependsOn=["createRollup"],verify="Fund only actual shortfall; Safe approval and execution required"))
                T.append(tx("child-deposit-approval",42161,deployer,data("approve(address,uint256)",["address","uint256"],[inbox,amount]),token,dependsOn=["child-deposit-funding"] if deployer!=mint_recipient else ["createRollup"]))
                T.append(tx("child-deposit",42161,deployer,data("depositERC20(uint256)",["uint256"],[amount]),inbox,dependsOn=["child-deposit-approval"],verify="Exact native CYD credit to deployment EOA on child; fund existing child owner for administration separately as needed"))
            else: U.append("Select actual child operating funding amount after quotes")
        else: U.append("Actual RollupCreated receipt for chain info, inbox and operating funding")
    U.extend(["Exact all-in live parent fee estimates and approved no-buffer spending ceiling for signer 1; Safe-approved parent mint and CYD funding; separate child owner signs child administration","Fund signer 1 on child before wrapper/bridge deployment; amount depends on live quotes","Direct bridge deployment v5 with actual receipt-derived inputs and live quotes","wCYDx actual nonzero freezer recipient and request terms; not core launch prerequisite"])
    # Unsigned templates carry the outer maximum; the complete ledger must
    # calculate the actual (possibly lower) cap before preparing any transaction.
    for t in T:
        if t["chainId"]==42161 and t["from"]==deployer:
            t["maxPermittedFeePerGasWei"]=plan["feePolicy"]["referenceMaximumFeePerGasWei"]
    a.output.write_text(json.dumps(plan,indent=2)+"\n")
    print("Wrote unsigned plan:",a.output,"transactions:",len(T),"unresolved:",len(U))

if __name__=="__main__": main()
