"""Bounded startup readiness gate; never authorizes writes from cached samples."""
import time
def wait_stable(chosen, *, monotonic=time.monotonic, sleep=time.sleep, seconds=12, gap=1.0):
    deadline=monotonic()+seconds
    streak=0
    samples=[]
    while monotonic()<deadline:
        try: current=chosen() is True
        except Exception: current=False
        samples.append(current)
        streak=streak+1 if current else 0
        if streak>=3: return True,samples
        remaining=deadline-monotonic()
        if remaining<=0: break
        sleep(min(gap,remaining))
    return False,samples
