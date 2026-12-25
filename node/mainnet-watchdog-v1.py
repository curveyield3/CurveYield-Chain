"""Deterministic watchdog budget/policy; no RPC, GitHub or signer access."""
import math,re
def group(label):
    return re.sub(r"^(Recover durable journal|Reconcile durable journal receipts and writes) \d+/\d+$",r"\1",label)
def measured_multiplier(seconds,multiplier):
    # Operator-approved: short historical operations have proportionate jitter.
    return max(4,multiplier) if seconds<60 else multiplier

def measured_budget(seconds,multiplier,basis):
    factor=measured_multiplier(seconds,multiplier)
    raw=seconds*factor
    return max(1.0,raw),("operator-approved 1-second minimum for subsecond measured stage" if raw<1.0 else basis+(" (4x short historical completion)" if seconds<60 else ""))

def budget(policy,phase,label,serving=False,stage_key=None):
    seconds,basis=_base_budget(policy,phase,label,serving,stage_key)
    # Operator approved: extend every existing sub-minute stage deadline 4x.
    # This affects watchdog limits only; scheduled polling sleeps are unchanged.
    if seconds < 60:
        return seconds*4, basis+"; operator-approved 4x sub-minute limit"
    return seconds,basis

def _base_budget(policy,phase,label,serving=False,stage_key=None):
    name=group(label)
    if policy["mode"] not in ("testing","production"): raise ValueError("invalid watchdog mode")
    multiplier=policy[policy["mode"]+"_multiplier"]
    if name in ("Scheduled node serving interval","Scheduled successor polling interval"):
        return 10*multiplier,"2x/4x configured 10-second service interval"
    if name=="Graceful canonical cycle shutdown":
        # Live DB flushing is bounded by the existing stop/inspect/remove
        # subprocess timeouts (75+8+8); startup observer timing is not comparable.
        return policy["legacy_bounds_seconds"][name],"bounded clean live Nitro shutdown"
    if name=="Incumbent job terminated":
        # This is a scheduled service/terminal-state wait, not processing latency.
        # A successor may be dispatched at minute 315 before the incumbent's
        # existing minute-350 job deadline. Do not reuse an earlier quick exit.
        return 35*60,"bounded incumbent remaining job window (350-315 minutes)"
    if stage_key and stage_key in policy["stage_seconds"]:
        return measured_budget(policy["stage_seconds"][stage_key],multiplier,"measured phase/occurrence hard stage upper bound")
    if name in policy["stage_seconds"]:
        return measured_budget(policy["stage_seconds"][name],multiplier,"existing measured stage upper bound")
    if name=="Reconcile durable journal receipts and writes":
        return min(68,math.ceil(policy["phase_seconds"][phase]*measured_multiplier(policy["phase_seconds"][phase],multiplier))),"existing bounded journal write fallback pending a successful measurement"
    if name=="Serving local health check":
        return measured_budget(3,multiplier,"operator observed 3-second check; pending new measured duration")
    if name in policy["legacy_bounds_seconds"]:
        return policy["legacy_bounds_seconds"][name],"existing bounded fallback pending new successful stage measurement"
    if phase=="activate" and serving: phase="finish"
    return math.ceil(policy["phase_seconds"][phase]*measured_multiplier(policy["phase_seconds"][phase],multiplier)),"measured enclosing phase upper bound"
def hard_stage_started(observed):
    """Progress cannot reset a finite stage deadline; journal group is contiguous."""
    return observed["group_since"] if group(observed["stage"]) in ("Recover durable journal","Reconcile durable journal receipts and writes") else observed["stage_since"]

def termination_disposition(phase,label,serving=False):
    name=group(label)
    if serving or phase=="finish": return "canonical_release_required"
    if "publication" in name.lower() or "publish" in name.lower() and phase=="activate":
        return "publication_outcome_requires_reconciliation"
    if phase=="init" or name in ("activate","Recover durable journal","Reconcile durable journal receipts and writes","Start active Nitro","Active authorized Nitro and BoLD readiness","Restored unpublished child checkpoint"):
        return "pre_serving_restart_eligible_after_old_job_terminated_and_existing_snapshot_nonce_checks"
    return "review_required"

def calibrated(policy,profile):
    """Use only measured successful live-profile durations, not arbitrary timeout edits."""
    if not isinstance(profile,dict) or profile.get("chainId")!=7333 or profile.get("publicVerified") is not True:
        raise ValueError("unverified timing profile")
    run=profile.get("run")
    if not isinstance(run,str) or not run.isdecimal(): raise ValueError("invalid timing run")
    out={**policy,"stage_seconds":dict(policy["stage_seconds"]),"phase_seconds":dict(policy["phase_seconds"])}
    measured={}
    occurrence={}
    previous={}
    for rec in profile.get("events",[]):
        name=group(rec["from"])
        phase=rec.get("phase")
        seconds=rec["elapsed_seconds"]
        if not isinstance(seconds,(int,float)) or not math.isfinite(seconds) or seconds<0 or len(name)>150: raise ValueError("invalid measured interval")
        if phase not in ("init","activate","finish"): continue
        prefix=phase+"::"+name
        key=rec.get("from_key")
        if not isinstance(key,str) or not key.startswith(prefix+"#") or not key[len(prefix)+1:].isdecimal():
            if previous.get(phase)!=name:
                occurrence[prefix]=occurrence.get(prefix,0)+1
            key=prefix+"#"+str(occurrence.get(prefix,1))
        else:
            occurrence[prefix]=int(key[len(prefix)+1:])
        previous[phase]=name
        if name not in ("startup","init","activate","Scheduled node serving interval"):
            measured[key]=measured.get(key,0)+seconds
    out["stage_seconds"].update({key:seconds for key,seconds in measured.items() if seconds>0})
    for k,v in profile.get("phase_seconds",{}).items():
        if k not in ("init","activate","finish") or not isinstance(v,(int,float)) or not math.isfinite(v) or v<=0: raise ValueError("invalid measured phase")
        out["phase_seconds"][k]=max(1,math.ceil(v))
    out["baseline_evidence"]={**policy["baseline_evidence"],"latest_verified_live_run":run}
    return out
