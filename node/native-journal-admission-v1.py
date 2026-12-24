"""Pre-serving, bounded journal selection; actual native authority required.
All operations supplied by the existing authorized runner. No external calls
or writes are performed by this helper itself.
"""
import time
class AdmissionUnavailable(RuntimeError): pass

def select_journal(wait_ready, load_fresh, authority_ok, current_head,
                   discard, stage, *, seconds=40, max_loads=3, clock=time.monotonic):
    deadline=clock()+seconds
    def remaining():
        left=deadline-clock()
        if left<=0:
            raise AdmissionUnavailable("Native journal admission deadline reached")
        return left
    for attempt in range(1,max_loads+1):
        wait_ready(remaining())  # live native election and local synchronization
        remaining()
        stage("Load canonical journal after native election")
        candidate=load_fresh(attempt)  # detached, not admitted or writable remotely
        remaining()
        if authority_ok(candidate):
            stage("Verify elected native journal head")
            head=current_head(candidate, remaining())
            remaining()
            if head==candidate.head and authority_ok(candidate):
                remaining()
                return candidate
        # Reacquire through the coordinator, never use stale materialized state.
        stage("Dispose unadmitted journal snapshot")
        discard(candidate, remaining())
    raise AdmissionUnavailable("Native journal admission attempts exhausted")
