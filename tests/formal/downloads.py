"""Safety of the inline example under arbitrary worker completion order.

The main thread alone dispatches tasks and commits successful insertions.
The channel supplies FIFO updates per worker. This model assumes successful
submissions and does not assert scheduling fairness or OS thread liveness.
"""
from z3 import And, Bool, If, Implies, Int, Or, Sum
from common import prove

WORKERS, JOBS = 4, 10
slots = [Int(f"slot{i}") for i in range(WORKERS)]
completed = [Bool(f"done{i}") for i in range(JOBS)]
next_job, finished = Int("next_job"), Int("finished")


def total(flags):
    return Sum([If(flag, 1, 0) for flag in flags])


def partition(active, done, queued, count):
    # Each ID occurs exactly once, including the undispatched queue.
    return And(queued >= WORKERS, queued <= JOBS, count == total(done),
               *[And(slot >= -1, slot < JOBS) for slot in active],
               *[total([slot == job for slot in active] +
                       [done[job], job >= queued]) == 1 for job in range(JOBS)],
               Implies(queued < JOBS, And(*[slot >= 0 for slot in active])))


prove("initial dispatch partitions the ten downloads",
      [], partition(list(range(WORKERS)), [False]*JOBS, WORKERS, 0))
valid = partition(slots, completed, next_job, finished)
busy = total([slot >= 0 for slot in slots])
prove("cancellation reports exactly the busy workers",
      [valid], And(busy == next_job-finished, busy >= 0, busy <= WORKERS))
prove("all jobs finished exactly when no worker or queue has work",
      [valid], (finished == JOBS) == And(busy == 0, next_job == JOBS))

worker, job = Int("worker"), Int("job")
accepted = Or(*[And(worker == i, slots[i] == job, job >= 0) for i in range(WORKERS)])
pending = next_job < JOBS
after = [If(worker == i, If(pending, next_job, -1), slot) for i,slot in enumerate(slots)]
marked = [Or(flag, job == i) for i,flag in enumerate(completed)]
prove("completion and reassignment preserve unique ownership",
      [valid, accepted], partition(after, marked, If(pending, next_job+1, next_job), finished+1))
prove("a repeated or stale completion cannot match a new assignment",
      [valid, accepted], And(*[slot != job for slot in after]))

size, received = Int("size"), Int("received")
advanced = If(received+10 > size, size, received+10)
prove("a progress update has a positive denominator and reaches the cap safely",
      [received >= 0, received < size, size < 1000],
      And(size > 0, advanced > received, advanced <= size,
          (size-advanced+9)/10 == (size-received+9)/10-1))
